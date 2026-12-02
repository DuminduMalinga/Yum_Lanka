// The rider's page: lists orders that are on the way and lets the rider share their phone's
// position for one of them. Protected by its own secret (RIDER_TOKEN, not the kitchen's). Without
// it these routes don't exist. Only the last position is kept, and it is cleared as soon as the
// order's status changes (see admin.js), so nothing is tracked after delivery.
import { timingSafeEqual } from 'node:crypto';
import express from 'express';
import { createFailureLimiter } from './admin.js';
import { AuthError } from './auth.js';
import { riderHtml, riderScript } from './rider-page.js';
import { sha256 } from './session.js';

/** Roughly the box around Sri Lanka. A point outside it is a mistake or someone playing with the API. */
const BOUNDS = { minLat: 5.8, maxLat: 10.0, minLng: 79.4, maxLng: 82.1 };
const MIN_GAP_SECONDS = 3;

const inRange = (value, min, max) => typeof value === 'number' && Number.isFinite(value) && value >= min && value <= max;

export function riderRoutes(db, { riderToken, limiter = createFailureLimiter() } = {}) {
  const router = express.Router();
  if (typeof riderToken !== 'string' || riderToken.trim().length < 24) return router;
  const expected = Buffer.from(sha256(riderToken.trim()));

  router.use('/rider', (req, res, next) => {
    res.set({
      'Cache-Control': 'no-store',
      'Content-Security-Policy': "default-src 'none'; script-src 'self'; style-src 'unsafe-inline'; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
      'X-Frame-Options': 'DENY',
      'X-Content-Type-Options': 'nosniff',
      'Referrer-Policy': 'no-referrer',
      // This page is the one place that may ask the browser for the position.
      'Permissions-Policy': 'geolocation=(self)',
    });
    next();
  });

  router.get('/rider', (req, res) => res.type('html').send(riderHtml));
  router.get('/rider/app.js', (req, res) => res.type('js').send(riderScript));

  router.use('/rider/api', (req, res, next) => {
    if (limiter.blocked(req.ip)) throw new AuthError('Too many wrong tokens. Wait 15 minutes and try again.', 429);
    const given = Buffer.from(sha256(req.get('authorization')?.match(/^Bearer (\S+)$/)?.[1] ?? ''));
    if (!timingSafeEqual(given, expected)) {
      limiter.fail(req.ip);
      throw new AuthError('The rider token was not accepted', 401);
    }
    next();
  });

  // What a rider needs to deliver: where to, who to call, and what to collect.
  router.get('/rider/api/orders', async (req, res) => {
    const { rows } = await db.query(
      `SELECT id, restaurant_name AS "restaurantName", total, payment_method AS "paymentMethod",
              payment_status AS "paymentStatus", customer
       FROM orders WHERE status = 'onTheWay' ORDER BY status_changed_at`,
    );
    res.json({ orders: rows });
  });

  router.post('/rider/api/orders/:id/location', express.json({ limit: '1kb' }), async (req, res) => {
    const { lat, lng } = req.body ?? {};
    if (!inRange(lat, BOUNDS.minLat, BOUNDS.maxLat) || !inRange(lng, BOUNDS.minLng, BOUNDS.maxLng)) {
      throw new AuthError('That position is not in Sri Lanka');
    }
    const found = await db.query('SELECT status FROM orders WHERE id = $1', [req.params.id]);
    const order = found.rows[0];
    if (!order) throw new AuthError('Order not found', 404);
    if (order.status !== 'onTheWay') throw new AuthError('This order is no longer on the way, so the position is not shared', 409);
    // Conditional, so a flood of posts only writes once every few seconds.
    const saved = await db.query(
      `UPDATE orders SET rider_lat = $2, rider_lng = $3, rider_at = now()
       WHERE id = $1 AND status = 'onTheWay' AND (rider_at IS NULL OR rider_at < now() - make_interval(secs => $4))
       RETURNING id`,
      [req.params.id, lat, lng, MIN_GAP_SECONDS],
    );
    if (saved.rows.length === 0) return res.status(202).json({ saved: false });
    res.json({ saved: true });
  });

  return router;
}
