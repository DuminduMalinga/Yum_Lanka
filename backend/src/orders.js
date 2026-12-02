// Order and payment routes. There are no accounts yet: whoever places an order gets a random
// access token, and that token is the only way to read the order back.
import { randomBytes, randomInt, timingSafeEqual } from 'node:crypto';
import express from 'express';
import { AuthError } from './auth.js';
import { findRestaurant } from './catalog.js';
import { normalizePhone } from './phone.js';
import { checkoutPage, formatAmount, isGenuineNotification, page, paymentStatusFor, CURRENCY } from './payhere.js';
import { checkDeliveryArea, OrderError, priceOrder } from './pricing.js';

// A scheduled delivery must leave the kitchen time to cook, and not be days away.
const MIN_LEAD_MS = 15 * 60 * 1000;
const MAX_LEAD_MS = 24 * 60 * 60 * 1000;
import { bearerToken, findSessionUser, sha256 } from './session.js';

const matches = (secret, hash) =>
  typeof secret === 'string' && timingSafeEqual(Buffer.from(sha256(secret)), Buffer.from(hash));

// No 0/O or 1/I, so the id is easy to read out.
const ID_LETTERS = '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
const newOrderId = () => `YL-${Array.from({ length: 8 }, () => ID_LETTERS[randomInt(ID_LETTERS.length)]).join('')}`;

function text(value, name, max, { optional = false } = {}) {
  if (optional && (value === undefined || value === null || value === '')) return '';
  if (typeof value !== 'string' || !value.trim() || value.length > max) {
    throw new OrderError(`${name} is missing or too long`);
  }
  // PayHere rejects markup and control characters.
  return value.replace(/[<>\p{Cc}]/gu, ' ').trim();
}

export function parseOrderRequest(body, now = Date.now()) {
  const { items, customer, paymentMethod } = body ?? {};
  if (!Array.isArray(items) || items.length < 1 || items.length > 50) throw new OrderError('Your cart is empty or too large');
  if (paymentMethod !== 'cash' && paymentMethod !== 'online') throw new OrderError('Choose a payment method');
  const email = text(customer?.email, 'Email', 100);
  if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) throw new OrderError('Email is not valid');
  const phone = normalizePhone(customer?.phone);
  if (!phone) throw new OrderError('Enter a Sri Lankan phone number, like 077 123 4567');

  let scheduledFor = null;
  if (body.scheduledFor !== undefined && body.scheduledFor !== null) {
    const time = typeof body.scheduledFor === 'string' ? Date.parse(body.scheduledFor) : Number.NaN;
    if (Number.isNaN(time)) throw new OrderError('The delivery time is not valid');
    if (time < now + MIN_LEAD_MS) throw new OrderError('Choose a delivery time at least 15 minutes from now');
    if (time > now + MAX_LEAD_MS) throw new OrderError('Choose a delivery time within the next 24 hours');
    scheduledFor = new Date(time).toISOString();
  }

  return {
    scheduledFor,
    restaurantId: text(body.restaurantId, 'Restaurant', 100),
    paymentMethod,
    promoCode: typeof body.promoCode === 'string' ? body.promoCode : null,
    expectedTotal: body.expectedTotal,
    customer: {
      name: text(customer?.name, 'Name', 100),
      email,
      phone,
      address: text(customer?.address, 'Address', 200),
      city: text(customer?.city, 'City', 60),
    },
    items: items.map((item) => {
      if (!Number.isInteger(item?.qty) || item.qty < 1 || item.qty > 50) throw new OrderError('Quantity is not valid');
      const addonIds = item.addonIds ?? [];
      if (!Array.isArray(addonIds) || addonIds.length > 20) throw new OrderError('Extras are not valid');
      return {
        dishId: text(item.dishId, 'Dish', 150),
        qty: item.qty,
        sizeId: item.sizeId ?? null,
        addonIds,
        note: text(item.note, 'Note', 200, { optional: true }),
      };
    }),
  };
}

const ORDER_COLUMNS = `id, restaurant_id AS "restaurantId", restaurant_name AS "restaurantName",
  restaurant_image AS "restaurantImage", eta_minutes AS "etaMinutes", latitude, longitude, lines,
  subtotal, delivery_fee AS "deliveryFee", service_fee AS "serviceFee", discount, total,
  payment_method AS "paymentMethod", payment_status AS "paymentStatus", customer, status,
  created_at AS "placedAt", access_token_hash AS "accessTokenHash", pay_key_hash AS "payKeyHash",
  user_id AS "userId", scheduled_for AS "scheduledFor", status_changed_at AS "statusChangedAt",
  rider_lat AS "riderLat", rider_lng AS "riderLng", rider_at AS "riderAt"`;

async function findOrder(db, id) {
  const { rows } = await db.query(`SELECT ${ORDER_COLUMNS} FROM orders WHERE id = $1`, [id]);
  return rows[0] ?? null;
}

/** A rider position older than this is treated as unknown (the page stopped sharing). */
export const RIDER_FRESH_MS = 60_000;

/**
 * What the app may see: no secret hashes, and the delivery address instead of all contact details.
 * The rider's position is included only while the order is on the way and it is recent.
 */
const publicOrder = ({ accessTokenHash, payKeyHash, userId, customer, riderLat, riderLng, riderAt, ...order }) => {
  const fresh = order.status === 'onTheWay' && riderAt != null && Date.now() - new Date(riderAt).getTime() < RIDER_FRESH_MS;
  return {
    ...order,
    address: customer.address,
    ...(fresh && { riderLatitude: riderLat, riderLongitude: riderLng, riderAt }),
  };
};

export function orderRoutes(db, payhere) {
  const router = express.Router();

  /** An order may be read by whoever holds its token, or by the signed-in account that placed it. */
  async function readableOrder(req) {
    const token = bearerToken(req);
    const order = await findOrder(db, req.params.id);
    if (!order || !token) return null;
    if (matches(token, order.accessTokenHash)) return order;
    const user = order.userId ? await findSessionUser(db, token) : null;
    return user && user.id === order.userId ? order : null;
  }

  router.post('/orders', express.json({ limit: '20kb' }), async (req, res) => {
    // Without a session the order is anonymous. A session that has ended is refused, so a
    // signed-in customer's order is never silently left out of their history.
    const session = bearerToken(req);
    const user = session ? await findSessionUser(db, session) : null;
    if (session && !user) throw new AuthError('Please log in again', 401);
    const request = parseOrderRequest(req.body);
    const online = request.paymentMethod === 'online';
    if (online && !payhere) throw new OrderError('Online payment isn’t set up on the server yet', 503);

    const restaurant = await findRestaurant(db, request.restaurantId);
    if (!restaurant) throw new OrderError('This restaurant is no longer listed', 409);
    checkDeliveryArea(restaurant, request.customer.city);
    const price = priceOrder(restaurant, request.items, request.promoCode);
    if (request.expectedTotal !== undefined && request.expectedTotal !== price.total) {
      throw new OrderError('Prices have changed. Your cart has been updated: please review it.', 409, 'cart_outdated');
    }

    const id = newOrderId();
    const accessToken = randomBytes(32).toString('base64url');
    const payKey = randomBytes(32).toString('base64url');
    await db.query(
      `INSERT INTO orders (id, access_token_hash, pay_key_hash, restaurant_id, restaurant_name, restaurant_image,
        eta_minutes, latitude, longitude, lines, subtotal, delivery_fee, service_fee, discount, total, promo_code,
        payment_method, payment_status, customer, user_id, scheduled_for)
       VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16, $17, $18, $19, $20, $21)`,
      [id, sha256(accessToken), sha256(payKey), restaurant.id, restaurant.name, restaurant.image,
        restaurant.etaMinutes, restaurant.latitude, restaurant.longitude, JSON.stringify(price.lines),
        price.subtotal, price.deliveryFee, price.serviceFee, price.discount, price.total, price.promoCode,
        request.paymentMethod, online ? 'pending' : 'cod', JSON.stringify(request.customer), user?.id ?? null, request.scheduledFor],
    );
    res.status(201).json({
      order: publicOrder(await findOrder(db, id)),
      accessToken,
      checkoutUrl: online ? `${payhere.publicUrl}/pay/${id}?key=${payKey}` : null,
    });
  });

  router.get('/orders/:id', async (req, res) => {
    const order = await readableOrder(req);
    // The same answer for a wrong token and an unknown id.
    if (!order) return res.status(404).json({ error: 'Order not found' });
    res.set('Cache-Control', 'no-store').json({ order: publicOrder(order) });
  });

  router.get('/me/orders', async (req, res) => {
    const user = await findSessionUser(db, bearerToken(req));
    if (!user) throw new AuthError('Please log in again', 401);
    const { rows } = await db.query(
      `SELECT ${ORDER_COLUMNS} FROM orders WHERE user_id = $1 ORDER BY created_at DESC LIMIT 50`, [user.id]);
    res.set('Cache-Control', 'no-store').json({ orders: rows.map(publicOrder) });
  });

  // The customer may cancel until the kitchen starts on the order. The update is conditional, so a
  // cancel and the kitchen's "preparing" at the same moment can't both win. Paying online and then
  // cancelling needs a refund by hand, so the app sends that customer to the restaurant instead.
  router.post('/orders/:id/cancel', async (req, res) => {
    const order = await readableOrder(req);
    if (!order) return res.status(404).json({ error: 'Order not found' });
    if (order.status === 'cancelled') return res.set('Cache-Control', 'no-store').json({ order: publicOrder(order) });
    if (order.paymentMethod === 'online' && order.paymentStatus === 'paid') {
      throw new OrderError('This order is already paid. Call the restaurant to cancel it and arrange a refund.', 409, 'paid');
    }
    const { rows } = await db.query(
      `UPDATE orders SET status = 'cancelled', status_changed_at = now()
       WHERE id = $1 AND status = 'placed' RETURNING id`,
      [order.id],
    );
    if (rows.length === 0) throw new OrderError('The kitchen has already started on this order, so it can’t be cancelled here.', 409, 'started');
    res.set('Cache-Control', 'no-store').json({ order: publicOrder(await findOrder(db, order.id)) });
  });

  // A fresh payment link, for example on another device. It replaces any earlier link.
  router.post('/orders/:id/pay-link', async (req, res) => {
    const order = await readableOrder(req);
    if (!order) return res.status(404).json({ error: 'Order not found' });
    if (!payhere) throw new OrderError('Online payment isn’t set up on the server yet', 503);
    if (order.paymentMethod !== 'online' || order.paymentStatus === 'paid' || order.paymentStatus === 'chargedback') {
      throw new OrderError('This order doesn’t need a payment', 409);
    }
    const payKey = randomBytes(32).toString('base64url');
    await db.query('UPDATE orders SET pay_key_hash = $2 WHERE id = $1', [order.id, sha256(payKey)]);
    res.set('Cache-Control', 'no-store').json({ checkoutUrl: `${payhere.publicUrl}/pay/${order.id}?key=${payKey}` });
  });

  // Return and cancel only tell the customer to go back. PayHere sends no payment result to them.
  router.get('/pay/return', (req, res) => {
    res.send(page('Back to YumLanka', '<h1>Return to the YumLanka app</h1><p>The app shows the payment result once PayHere confirms it.</p>'));
  });
  router.get('/pay/cancel', (req, res) => {
    res.send(page('Payment cancelled', '<h1>Payment cancelled</h1><p>Return to the YumLanka app. Your cart is still there.</p>'));
  });

  router.get('/pay/:id', async (req, res) => {
    const order = await findOrder(db, req.params.id);
    if (!payhere || !order || !matches(req.query.key, order.payKeyHash)) {
      return res.status(404).send(page('Not found', '<h1>Payment link not found</h1>'));
    }
    if (order.status === 'cancelled') return res.send(page('Order cancelled', '<h1>This order was cancelled</h1><p>Return to the YumLanka app.</p>'));
    if (order.paymentStatus === 'paid') return res.send(page('Already paid', '<h1>This order is already paid</h1>'));
    // PayHere checks the Referer header; "origin" sends our domain without the pay key.
    res.set({ 'Referrer-Policy': 'origin', 'Cache-Control': 'no-store' }).send(checkoutPage(payhere, order, req.query.key));
  });

  // The only thing that can mark an order paid. Called by PayHere's servers, so it needs a public URL.
  router.post('/payhere/notify', express.urlencoded({ extended: false, limit: '20kb' }), async (req, res) => {
    if (!payhere || !isGenuineNotification(payhere, req.body)) return res.status(400).send('Rejected');
    const status = paymentStatusFor(req.body.status_code);
    const order = await findOrder(db, req.body.order_id);
    if (!status || !order || order.paymentMethod !== 'online') return res.status(400).send('Rejected');
    if (req.body.payhere_currency !== CURRENCY || req.body.payhere_amount !== formatAmount(order.total)) {
      return res.status(400).send('Rejected');
    }
    // A late or repeated message must not undo a payment; only a chargeback can.
    await db.query(
      `UPDATE orders SET payment_status = $2, payment_id = COALESCE($3, payment_id)
       WHERE id = $1 AND payment_status <> 'chargedback' AND (payment_status <> 'paid' OR $2 = 'chargedback')`,
      [order.id, status, req.body.payment_id ?? null],
    );
    res.send('OK');
  });

  return router;
}
