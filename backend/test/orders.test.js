import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { after, before, beforeEach, describe, it } from 'node:test';
import { createApp } from '../src/app.js';
import { checkoutHash, payhereConfig } from '../src/payhere.js';
import { priceOrder } from '../src/pricing.js';

const md5 = (s) => createHash('md5').update(s).digest('hex').toUpperCase();
// Made-up values for tests only.
const payhere = { merchantId: '1200000', merchantSecret: 'test-only-secret', publicUrl: 'https://pay.example.test' };

const dish = {
  id: 'a--kottu', restaurantId: 'a', name: 'Kottu', price: 1000,
  sizes: [{ id: 'regular', label: 'Regular', price: 0 }, { id: 'large', label: 'Large', price: 350 }],
  addons: [{ id: 'egg', label: 'Egg', price: 150 }],
};
const restaurant = { id: 'a', name: 'A', image: 'x.svg', etaMinutes: 30, deliveryFee: 200, latitude: 7, longitude: 80 };

/** Just enough of the database for these routes, including the payment update rule. */
const orders = new Map();
const db = {
  async query(sql, p = []) {
    if (sql.startsWith('INSERT INTO orders')) {
      orders.set(p[0], {
        id: p[0], accessTokenHash: p[1], payKeyHash: p[2], restaurantName: p[4], lines: JSON.parse(p[9]),
        subtotal: p[10], discount: p[13], total: p[14], paymentMethod: p[16], paymentStatus: p[17],
        customer: JSON.parse(p[18]), status: 'placed',
      });
      return { rows: [] };
    }
    if (sql.startsWith('UPDATE orders')) {
      assert.match(sql, /payment_status <> 'paid' OR \$2 = 'chargedback'/);
      const o = orders.get(p[0]);
      if (o.paymentStatus !== 'chargedback' && (o.paymentStatus !== 'paid' || p[1] === 'chargedback')) o.paymentStatus = p[1];
      return { rows: [] };
    }
    if (sql.includes('FROM orders')) return { rows: orders.has(p[0]) ? [{ ...orders.get(p[0]) }] : [] };
    if (sql.includes('FROM menu_items')) return { rows: [structuredClone(dish)] };
    return { rows: p[0] === 'a' ? [{ ...restaurant }] : [] };
  },
};

const request = (changes = {}) => ({
  restaurantId: 'a',
  paymentMethod: 'online',
  items: [{ dishId: 'a--kottu', qty: 2, sizeId: 'large', addonIds: ['egg'], note: '' }],
  customer: { name: 'Test Person', email: 'test@example.test', phone: '+94 77 000 0000', address: '1 "Test" <b>Road</b>', city: 'Colombo' },
  ...changes,
});

describe('pricing', () => {
  const full = { ...restaurant, menu: [dish] };

  it('uses menu prices, delivery, service fee and the capped promo', () => {
    const p = priceOrder(full, [{ dishId: 'a--kottu', qty: 2, sizeId: 'large', addonIds: ['egg', 'egg'] }], 'YUM20');
    assert.deepEqual([p.subtotal, p.discount, p.total], [3000, 500, 3000 + 200 + 250 - 500]);
  });

  it('rejects unknown dishes, sizes and extras', () => {
    for (const item of [
      { dishId: 'b--other', qty: 1, addonIds: [] },
      { dishId: 'a--kottu', qty: 1, sizeId: 'huge', addonIds: [] },
      { dishId: 'a--kottu', qty: 1, sizeId: null, addonIds: [] },
      { dishId: 'a--kottu', qty: 1, sizeId: 'large', addonIds: ['gold'] },
    ]) {
      assert.throws(() => priceOrder(full, [item]), { status: 409 });
    }
  });
});

describe('PayHere signing', () => {
  it('matches the documented formula, with two decimals and no separators', () => {
    assert.equal(
      checkoutHash(payhere, 'YL-1', 12500),
      md5('1200000' + 'YL-1' + '12500.00' + 'LKR' + md5('test-only-secret')),
    );
  });

  it('stays off until every setting is present', () => {
    assert.equal(payhereConfig({ PAYHERE_MERCHANT_ID: '1', PAYHERE_MERCHANT_SECRET: 's' }), null);
    assert.equal(
      payhereConfig({ PAYHERE_MERCHANT_ID: '1', PAYHERE_MERCHANT_SECRET: 's', PUBLIC_URL: 'https://x.test/' }).publicUrl,
      'https://x.test',
    );
  });
});

describe('order and payment routes', () => {
  let server;
  let base;
  let offServer;
  let offBase;
  const listen = async (app) => {
    const s = app.listen(0, '127.0.0.1');
    await new Promise((resolve) => s.once('listening', resolve));
    return [s, `http://127.0.0.1:${s.address().port}`];
  };

  before(async () => {
    [server, base] = await listen(createApp(db, { payhere, logError: () => {} }));
    [offServer, offBase] = await listen(createApp(db, { logError: () => {} }));
  });
  after(() => {
    server.close();
    offServer.close();
  });
  beforeEach(() => orders.clear());

  const post = async (body, url = base) => {
    const res = await fetch(`${url}/orders`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: typeof body === 'string' ? body : JSON.stringify(body),
    });
    return { status: res.status, body: await res.json() };
  };
  const notify = async (order, { status = '2', amount, secret = payhere.merchantSecret, currency = 'LKR' } = {}) => {
    const fields = {
      merchant_id: payhere.merchantId, order_id: order.id, payment_id: 'P1',
      payhere_amount: amount ?? order.total.toFixed(2), payhere_currency: currency, status_code: status,
    };
    fields.md5sig = md5(fields.merchant_id + fields.order_id + fields.payhere_amount + currency + status + md5(secret));
    return (await fetch(`${base}/payhere/notify`, { method: 'POST', body: new URLSearchParams(fields) })).status;
  };

  it('saves a server-priced order and never returns its secrets', async () => {
    const { status, body } = await post(request({ total: 1 }));
    assert.equal(status, 201);
    assert.equal(body.order.total, 3450);
    assert.equal(body.order.paymentStatus, 'pending');
    assert.match(body.order.id, /^YL-[2-9A-Z]{8}$/);
    assert.ok(!JSON.stringify(body.order).match(/Hash|test@example/));
    assert.ok(![...orders.values()][0].accessTokenHash.includes(body.accessToken));
    assert.match(body.checkoutUrl, /^https:\/\/pay\.example\.test\/pay\/YL-\w+\?key=/);
  });

  it('tells the app when its cart is out of date', async () => {
    const stale = await post(request({ expectedTotal: 100 }));
    assert.deepEqual([stale.status, stale.body.code], [409, 'cart_outdated']);
    const gone = await post(request({ items: [{ dishId: 'a--gone', qty: 1, addonIds: [] }] }));
    assert.deepEqual([gone.status, gone.body.code], [409, 'cart_outdated']);
    assert.equal((await post(request({ items: [] }))).body.code, undefined);
  });

  it('accepts a delivery time to order for, and rejects others', async () => {
    const minutes = (m) => new Date(Date.now() + m * 60000).toISOString();
    const ok = await post(request({ scheduledFor: minutes(60) }));
    assert.equal(ok.status, 201);
    for (const bad of [minutes(5), minutes(-30), minutes(60 * 30), 'tomorrow', 12345]) {
      assert.equal((await post(request({ scheduledFor: bad }))).status, 400, String(bad));
    }
    assert.equal((await post(request({ scheduledFor: null }))).status, 201);
  });

  it('refuses a stale total, bad input and unreadable JSON', async () => {
    assert.equal((await post(request({ expectedTotal: 100 }))).status, 409);
    assert.equal((await post(request({ items: [] }))).status, 400);
    assert.equal((await post(request({ items: [{ dishId: 'a--kottu', qty: -1 }] }))).status, 400);
    assert.equal((await post(request({ customer: { name: 'x' } }))).status, 400);
    assert.equal((await post('{nope')).status, 400);
    assert.equal(orders.size, 0);
  });

  it('takes cash orders but not online ones while PayHere is off', async () => {
    assert.equal((await post(request(), offBase)).status, 503);
    const cash = await post(request({ paymentMethod: 'cash' }), offBase);
    assert.deepEqual([cash.status, cash.body.order.paymentStatus, cash.body.checkoutUrl], [201, 'cod', null]);
  });

  it('shows an order only to the holder of its token', async () => {
    const { body } = await post(request());
    const read = async (token) =>
      (await fetch(`${base}/orders/${body.order.id}`, { headers: token ? { Authorization: `Bearer ${token}` } : {} })).status;
    assert.equal(await read(body.accessToken), 200);
    assert.equal(await read('wrong'), 404);
    assert.equal(await read(), 404);
  });

  it('serves a signed, escaped sandbox form only with the pay key', async () => {
    const { body } = await post(request());
    const url = body.checkoutUrl.replace(payhere.publicUrl, base);
    const res = await fetch(url);
    const html = await res.text();
    assert.equal(res.status, 200);
    assert.equal(res.headers.get('referrer-policy'), 'origin');
    assert.ok(html.includes('action="https://sandbox.payhere.lk/pay/checkout"'));
    assert.ok(html.includes(`value="${checkoutHash(payhere, body.order.id, body.order.total)}"`));
    assert.ok(!html.includes(payhere.merchantSecret));
    assert.ok(!html.includes('<b>') && html.includes('&#34;Test&#34;'));
    assert.equal((await fetch(url.replace(/key=.*/, 'key=wrong'))).status, 404);
  });

  it('marks an order paid only for a genuine notification with the right amount', async () => {
    const { body } = await post(request());
    const saved = () => orders.get(body.order.id).paymentStatus;
    assert.equal(await notify(body.order, { secret: 'forged' }), 400);
    assert.equal(await notify(body.order, { amount: '1.00' }), 400);
    assert.equal(await notify(body.order, { currency: 'USD' }), 400);
    assert.equal(saved(), 'pending');
    assert.equal(await notify(body.order), 200);
    assert.equal(saved(), 'paid');
  });

  it('never lets a later message undo a payment, except a chargeback', async () => {
    const { body } = await post(request());
    const saved = () => orders.get(body.order.id).paymentStatus;
    await notify(body.order);
    await notify(body.order, { status: '-2' });
    assert.equal(saved(), 'paid');
    await notify(body.order, { status: '-3' });
    assert.equal(saved(), 'chargedback');
    await notify(body.order);
    assert.equal(saved(), 'chargedback');
  });

  it('ignores payment notifications for cash orders', async () => {
    const { body } = await post(request({ paymentMethod: 'cash' }));
    assert.equal(await notify(body.order), 400);
  });

  it('allows the browser preflight from localhost only', async () => {
    const preflight = (origin) => fetch(`${base}/orders`, { method: 'OPTIONS', headers: { Origin: origin } });
    assert.equal((await preflight('http://localhost:5000')).headers.get('access-control-allow-headers'), 'Content-Type, Authorization');
    assert.equal((await preflight('https://evil.example')).headers.get('access-control-allow-origin'), null);
  });
});
