import assert from 'node:assert/strict';
import { after, before, beforeEach, describe, it } from 'node:test';
import { createApp } from '../src/app.js';
import { riderScript } from '../src/rider-page.js';
import { sha256 } from '../src/session.js';

const RIDER = 'test-only-rider-token-0123456789-abcdef';
const ADMIN = 'test-only-admin-token-0123456789-abcdef';
const ORDER_TOKEN = 'customer-order-token';

/** One order and the few queries these routes make, including the throttle and the clearing rule. */
let order;
let now;
const fresh = () => ({
  id: 'YL-RIDE', status: 'onTheWay', paymentMethod: 'cash', paymentStatus: 'cod', total: 1500, restaurantName: 'A',
  customer: { name: 'Test Person', phone: '+94 77 000 0000', address: '1 Test Road', city: 'Colombo' },
  accessTokenHash: sha256(ORDER_TOKEN), payKeyHash: 'x', userId: null,
  lines: [], riderLat: null, riderLng: null, riderAt: null,
});
const db = {
  async query(sql, p = []) {
    if (sql.startsWith('SELECT id, restaurant_name')) return { rows: order.status === 'onTheWay' ? [{ ...order }] : [] };
    if (sql.startsWith('SELECT status FROM orders')) return { rows: p[0] === order.id ? [{ status: order.status }] : [] };
    if (sql.startsWith('UPDATE orders SET rider_lat')) {
      const gapOk = order.riderAt === null || now() - order.riderAt >= p[3] * 1000;
      if (p[0] !== order.id || order.status !== 'onTheWay' || !gapOk) return { rows: [] };
      Object.assign(order, { riderLat: p[1], riderLng: p[2], riderAt: now() });
      return { rows: [{ id: order.id }] };
    }
    if (sql.startsWith('SELECT status, payment_method')) return { rows: [{ ...order }] };
    if (sql.startsWith('UPDATE orders SET status')) {
      assert.match(sql, /rider_lat = NULL, rider_lng = NULL, rider_at = NULL/);
      Object.assign(order, { status: p[1], riderLat: null, riderLng: null, riderAt: null });
      return { rows: [{ id: order.id }] };
    }
    if (sql.includes('FROM orders WHERE id = $1')) {
      return { rows: p[0] === order.id ? [{ ...order, riderAt: order.riderAt && new Date(order.riderAt) }] : [] };
    }
    return { rows: [] };
  },
};

describe('rider page', () => {
  it('puts order text in with textContent, never as HTML', () => {
    assert.ok(!/innerHTML|outerHTML|insertAdjacentHTML|document\.write|eval\(/.test(riderScript));
  });
});

describe('rider routes', () => {
  let server;
  let base;
  let off;
  let offBase;
  const listen = async (app) => {
    const s = app.listen(0, '127.0.0.1');
    await new Promise((resolve) => s.once('listening', resolve));
    return [s, `http://127.0.0.1:${s.address().port}`];
  };
  before(async () => {
    [server, base] = await listen(createApp(db, { riderToken: RIDER, adminToken: ADMIN, logError: () => {} }));
    [off, offBase] = await listen(createApp(db, { logError: () => {} }));
  });
  after(() => {
    server.close();
    off.close();
  });
  beforeEach(() => {
    order = fresh();
    now = () => Date.now();
  });

  const call = async (path, { token = RIDER, body, url = base, method } = {}) => {
    const res = await fetch(url + path, {
      method: method ?? (body ? 'POST' : 'GET'),
      headers: { ...(body && { 'Content-Type': 'application/json' }), ...(token && { Authorization: `Bearer ${token}` }) },
      body: body && JSON.stringify(body),
    });
    return { status: res.status, headers: res.headers, text: await res.text() };
  };
  const share = (lat = 6.9271, lng = 79.8612, id = 'YL-RIDE') => call(`/rider/api/orders/${id}/location`, { body: { lat, lng } });
  const customerView = async () => JSON.parse((await call('/orders/YL-RIDE', { token: ORDER_TOKEN })).text).order;

  it('does not exist without a rider token', async () => {
    assert.equal((await call('/rider', { url: offBase })).status, 404);
    assert.equal((await call('/rider/api/orders', { url: offBase })).status, 404);
  });

  it('serves the page with a policy that allows only this page to read the position', async () => {
    const page = await call('/rider', { token: null });
    assert.equal(page.status, 200);
    assert.ok(!page.text.includes(RIDER));
    assert.match(page.headers.get('content-security-policy'), /script-src 'self'/);
    assert.equal(page.headers.get('permissions-policy'), 'geolocation=(self)');
    assert.equal(page.headers.get('x-frame-options'), 'DENY');
    assert.equal(page.headers.get('cache-control'), 'no-store');
  });

  it('refuses the API without the rider token, and the kitchen token is not enough', async () => {
    for (const token of [null, 'wrong', ADMIN]) {
      assert.equal((await call('/rider/api/orders', { token })).status, 401);
      assert.equal((await call('/rider/api/orders/YL-RIDE/location', { token, body: { lat: 7, lng: 80 } })).status, 401);
    }
    assert.equal(order.riderLat, null);
  });

  it('lists only orders that are on the way', async () => {
    assert.equal(JSON.parse((await call('/rider/api/orders')).text).orders.length, 1);
    order.status = 'preparing';
    assert.equal(JSON.parse((await call('/rider/api/orders')).text).orders.length, 0);
  });

  it('saves a position and shows it to the customer of that order', async () => {
    assert.equal((await share()).status, 200);
    const seen = await customerView();
    assert.deepEqual([seen.riderLatitude, seen.riderLongitude], [6.9271, 79.8612]);
    assert.ok(seen.riderAt);
  });

  it('does not show it to someone without the order token', async () => {
    await share();
    assert.equal((await call('/orders/YL-RIDE', { token: 'someone-else' })).status, 404);
    assert.equal((await call('/orders/YL-RIDE', { token: null })).status, 404);
  });

  it('refuses positions that are not numbers or not in Sri Lanka', async () => {
    for (const [lat, lng] of [[51.5, -0.12], [7, 'x'], [null, 80], [7, 200], [Number.NaN, 80]]) {
      const res = await call('/rider/api/orders/YL-RIDE/location', { body: { lat, lng } });
      assert.equal(res.status, 400, JSON.stringify([lat, lng]));
    }
    assert.equal(order.riderLat, null);
  });

  it('refuses a position for an unknown order or one that is not on the way', async () => {
    assert.equal((await share(7, 80, 'NOPE')).status, 404);
    order.status = 'delivered';
    assert.equal((await share()).status, 409);
    assert.equal(order.riderLat, null);
  });

  it('writes at most once every few seconds', async () => {
    let time = 1_000_000;
    now = () => time;
    assert.equal((await share(7, 80)).status, 200);
    time += 1000;
    const second = await share(7.1, 80.1);
    assert.equal(second.status, 202);
    assert.equal(order.riderLat, 7);
    time += 3000;
    assert.equal((await share(7.1, 80.1)).status, 200);
    assert.equal(order.riderLat, 7.1);
  });

  it('hides a position that has gone stale, and one that is not on the way', async () => {
    await share();
    order.riderAt -= 61_000;
    assert.equal((await customerView()).riderLatitude, undefined);
    order.riderAt = Date.now();
    assert.notEqual((await customerView()).riderLatitude, undefined);
    order.status = 'delivered';
    assert.equal((await customerView()).riderLatitude, undefined);
  });

  it('clears the position when the kitchen moves the order on', async () => {
    await share();
    assert.notEqual(order.riderLat, null);
    const res = await call('/admin/api/orders/YL-RIDE/status', { token: ADMIN, body: { status: 'delivered' } });
    assert.equal(res.status, 200);
    assert.deepEqual([order.riderLat, order.riderLng, order.riderAt], [null, null, null]);
  });
});
