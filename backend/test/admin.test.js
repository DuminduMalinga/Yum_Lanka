import assert from 'node:assert/strict';
import { after, before, beforeEach, describe, it } from 'node:test';
import { createApp } from '../src/app.js';
import { createFailureLimiter, validAdminToken } from '../src/admin.js';
import { adminScript } from '../src/admin-page.js';
import { checkTransition } from '../src/status.js';

const TOKEN = 'test-only-admin-token-0123456789-abcdef';

/** One order, whose status the fake database really changes. */
let order;
let lostRace = false;
const writes = [];
const db = {
  async query(sql, p = []) {
    if (sql.startsWith('SELECT status, payment_method')) return { rows: p[0] === order.id ? [{ ...order }] : [] };
    if (sql.startsWith('UPDATE orders SET status')) {
      writes.push(p);
      if (lostRace || order.status !== p[2]) return { rows: [] };
      order.status = p[1];
      return { rows: [{ id: order.id }] };
    }
    if (sql.includes('FROM orders WHERE status = ANY')) return { rows: [{ ...order, lines: [], customer: {} }] };
    return { rows: [] };
  },
};

describe('status rules', () => {
  const o = (status, paymentMethod = 'cash', paymentStatus = 'cod') => ({ status, paymentMethod, paymentStatus });

  it('allows one step forward, or cancelling, and nothing else', () => {
    for (const [from, to] of [['placed', 'preparing'], ['preparing', 'onTheWay'], ['onTheWay', 'delivered'], ['placed', 'cancelled'], ['onTheWay', 'cancelled']]) {
      assert.doesNotThrow(() => checkTransition(o(from), to), `${from} → ${to}`);
    }
    for (const [from, to] of [['placed', 'delivered'], ['placed', 'onTheWay'], ['preparing', 'placed'], ['delivered', 'cancelled'], ['cancelled', 'placed'], ['delivered', 'delivered']]) {
      assert.throws(() => checkTransition(o(from), to), { status: 409 }, `${from} → ${to}`);
    }
  });

  it('keeps an unpaid online order from being cooked, but lets it be cancelled', () => {
    assert.throws(() => checkTransition(o('placed', 'online', 'pending'), 'preparing'), /waiting for its online payment/);
    assert.throws(() => checkTransition(o('placed', 'online', 'failed'), 'preparing'), { status: 409 });
    assert.doesNotThrow(() => checkTransition(o('placed', 'online', 'paid'), 'preparing'));
    assert.doesNotThrow(() => checkTransition(o('placed', 'online', 'pending'), 'cancelled'));
  });
});

describe('admin settings', () => {
  it('accepts only a long token', () => {
    assert.equal(validAdminToken(TOKEN), true);
    for (const weak of [undefined, '', 'admin', 'x'.repeat(23), '   ']) assert.equal(validAdminToken(weak), false);
  });

  it('the page script puts order text in with textContent, never as HTML', () => {
    assert.ok(!/innerHTML|outerHTML|insertAdjacentHTML|document\.write|eval\(/.test(adminScript));
  });

  it('blocks a client after too many failures, then lets it try again', () => {
    let time = 0;
    const limiter = createFailureLimiter({ limit: 2, windowMs: 100, now: () => time });
    limiter.fail('a');
    assert.equal(limiter.blocked('a'), false);
    limiter.fail('a');
    assert.deepEqual([limiter.blocked('a'), limiter.blocked('b')], [true, false]);
    time = 101;
    assert.equal(limiter.blocked('a'), false);
  });
});

describe('admin routes', () => {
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
    [server, base] = await listen(createApp(db, { adminToken: TOKEN, logError: () => {} }));
    [off, offBase] = await listen(createApp(db, { logError: () => {} }));
  });
  after(() => {
    server.close();
    off.close();
  });
  beforeEach(() => {
    order = { id: 'YL-TEST', status: 'placed', paymentMethod: 'cash', paymentStatus: 'cod' };
    lostRace = false;
    writes.length = 0;
  });

  const call = async (path, { token = TOKEN, body, url = base } = {}) => {
    const res = await fetch(url + path, {
      method: body ? 'POST' : 'GET',
      headers: { ...(body && { 'Content-Type': 'application/json' }), ...(token && { Authorization: `Bearer ${token}` }) },
      body: body && JSON.stringify(body),
    });
    return { status: res.status, headers: res.headers, text: await res.text() };
  };
  const move = (status, extra = {}) => call('/admin/api/orders/YL-TEST/status', { body: { status, ...extra } });

  it('does not exist without a token', async () => {
    assert.equal((await call('/admin', { url: offBase })).status, 404);
    assert.equal((await call('/admin/api/orders', { url: offBase })).status, 404);
  });

  it('serves the page with a policy that forbids inline script, framing and caching', async () => {
    const page = await call('/admin', { token: null });
    assert.equal(page.status, 200);
    assert.ok(!page.text.includes(TOKEN));
    assert.match(page.headers.get('content-security-policy'), /script-src 'self'/);
    assert.equal(page.headers.get('x-frame-options'), 'DENY');
    assert.equal(page.headers.get('cache-control'), 'no-store');
    assert.equal((await call('/admin/app.js', { token: null })).status, 200);
  });

  it('refuses the API without the right token', async () => {
    for (const token of [null, 'wrong', TOKEN.slice(1)]) assert.equal((await call('/admin/api/orders', { token })).status, 401);
    assert.equal((await call('/admin/api/orders/YL-TEST/status', { token: null, body: { status: 'preparing' } })).status, 401);
    assert.equal(writes.length, 0);
  });

  it('moves an order forward and records it', async () => {
    assert.equal((await move('preparing', { from: 'placed' })).status, 200);
    assert.equal(order.status, 'preparing');
    assert.equal((await move('delivered')).status, 409);
    assert.equal(order.status, 'preparing');
  });

  it('refuses unknown statuses and orders', async () => {
    assert.equal((await move('flying')).status, 400);
    assert.equal((await move({ x: 1 })).status, 400);
    assert.equal((await call('/admin/api/orders/NOPE/status', { body: { status: 'preparing' } })).status, 404);
  });

  it('stops two people moving the same order', async () => {
    assert.equal((await move('preparing', { from: 'cancelled' })).status, 409); // stale page
    lostRace = true;
    assert.equal((await move('preparing', { from: 'placed' })).status, 409); // changed between read and write
    assert.equal(order.status, 'placed');
  });

  it('lists the active orders', async () => {
    assert.equal((await call('/admin/api/orders')).status, 200);
  });

  it('blocks a client that keeps guessing', async () => {
    const limited = createApp(db, { adminToken: TOKEN, adminLimiter: createFailureLimiter({ limit: 3 }), logError: () => {} }).listen(0, '127.0.0.1');
    await new Promise((resolve) => limited.once('listening', resolve));
    const url = `http://127.0.0.1:${limited.address().port}`;
    for (let i = 0; i < 3; i++) await call('/admin/api/orders', { token: 'wrong', url });
    // Even the right token waits out the block, so guessing can't be mixed with real use.
    assert.equal((await call('/admin/api/orders', { url })).status, 429);
    limited.close();
  });
});
