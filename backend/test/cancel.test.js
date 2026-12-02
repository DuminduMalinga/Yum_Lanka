import assert from 'node:assert/strict';
import { after, before, beforeEach, describe, it } from 'node:test';
import { createApp } from '../src/app.js';

const payhere = { merchantId: '1200000', merchantSecret: 'test-only-secret', publicUrl: 'https://pay.example.test' };
const dish = { id: 'a--kottu', restaurantId: 'a', name: 'Kottu', price: 1000, sizes: [], addons: [] };
const restaurant = { id: 'a', name: 'A', image: 'x.svg', etaMinutes: 30, deliveryFee: 200, latitude: 7, longitude: 80 };

/** Just enough of the database for placing and cancelling orders. */
const orders = new Map();
const db = {
  async query(sql, p = []) {
    if (sql.startsWith('INSERT INTO orders')) {
      orders.set(p[0], {
        id: p[0], accessTokenHash: p[1], payKeyHash: p[2], restaurantName: p[4], lines: JSON.parse(p[9]),
        subtotal: p[10], total: p[14], paymentMethod: p[16], paymentStatus: p[17], customer: JSON.parse(p[18]), status: 'placed',
      });
      return { rows: [] };
    }
    if (sql.startsWith("UPDATE orders SET status = 'cancelled'")) {
      assert.match(sql, /AND status = 'placed'/, 'the cancel must be conditional');
      const order = orders.get(p[0]);
      if (order.status !== 'placed') return { rows: [] };
      order.status = 'cancelled';
      return { rows: [{ id: order.id }] };
    }
    if (sql.includes('FROM orders')) return { rows: orders.has(p[0]) ? [{ ...orders.get(p[0]) }] : [] };
    if (sql.includes('FROM menu_items')) return { rows: [structuredClone(dish)] };
    return { rows: p[0] === 'a' ? [{ ...restaurant }] : [] };
  },
};

describe('cancelling an order', () => {
  let server;
  let base;
  before(async () => {
    server = createApp(db, { logError: () => {}, payhere }).listen(0, '127.0.0.1');
    await new Promise((resolve) => server.once('listening', resolve));
    base = `http://127.0.0.1:${server.address().port}`;
  });
  after(() => server.close());
  beforeEach(() => orders.clear());

  const place = async (paymentMethod = 'cash') => {
    const res = await fetch(`${base}/orders`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        restaurantId: 'a', paymentMethod, items: [{ dishId: 'a--kottu', qty: 2, addonIds: [] }],
        customer: { name: 'Test Person', email: 'test@example.test', phone: '+94 77 000 0000', address: '1 Road', city: 'Colombo' },
      }),
    });
    return res.json();
  };
  const cancel = async (id, token) => {
    const res = await fetch(`${base}/orders/${id}/cancel`, { method: 'POST', headers: token ? { Authorization: `Bearer ${token}` } : {} });
    return { status: res.status, body: await res.json() };
  };

  it('lets the holder of the order cancel it before the kitchen starts, and doing it twice is harmless', async () => {
    const { order, accessToken } = await place();
    const first = await cancel(order.id, accessToken);
    assert.equal(first.status, 200);
    assert.equal(first.body.order.status, 'cancelled');
    assert.ok(!('accessTokenHash' in first.body.order));
    assert.equal((await cancel(order.id, accessToken)).status, 200);
  });

  it('refuses once the kitchen has started, and says why', async () => {
    const { order, accessToken } = await place();
    orders.get(order.id).status = 'preparing';
    const refused = await cancel(order.id, accessToken);
    assert.equal(refused.status, 409);
    assert.equal(refused.body.code, 'started');
    assert.equal(orders.get(order.id).status, 'preparing');
  });

  it('sends a paid online order to the restaurant instead, because it needs a refund', async () => {
    const { order, accessToken } = await place('online');
    orders.get(order.id).paymentStatus = 'paid';
    const refused = await cancel(order.id, accessToken);
    assert.equal(refused.status, 409);
    assert.equal(refused.body.code, 'paid');
    assert.equal(orders.get(order.id).status, 'placed');
  });

  it('cancels an unpaid online order, and its payment link stops working', async () => {
    const { order, accessToken, checkoutUrl } = await place('online');
    assert.equal((await cancel(order.id, accessToken)).status, 200);
    const page = await fetch(base + new URL(checkoutUrl).pathname + new URL(checkoutUrl).search);
    assert.match(await page.text(), /This order was cancelled/);
  });

  it('answers the same for a wrong token and an unknown order', async () => {
    const { order } = await place();
    assert.equal((await cancel(order.id, 'wrong-token')).status, 404);
    assert.equal((await cancel(order.id)).status, 404);
    assert.equal((await cancel('YL-NOPE', 'x')).status, 404);
    assert.equal(orders.get(order.id).status, 'placed');
  });
});
