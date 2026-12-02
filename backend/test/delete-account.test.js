import assert from 'node:assert/strict';
import { after, before, beforeEach, describe, it } from 'node:test';
import { createApp } from '../src/app.js';
import { hashPassword } from '../src/passwords.js';
import { sha256 } from '../src/session.js';

/** Just enough of the database to delete an account: users, sessions and orders. */
const users = new Map();
const sessions = new Map(); // token hash -> user id
const orders = new Map();
const db = {
  async query(sql, p = []) {
    if (sql.includes('FROM sessions s JOIN users')) {
      const user = users.get(sessions.get(p[0]));
      return { rows: user ? [{ id: user.id, name: user.name, email: user.email, phone: user.phone, emailVerified: true, hasPassword: user.passwordHash != null }] : [] };
    }
    if (sql.startsWith('SELECT password_hash')) return { rows: [{ passwordHash: users.get(p[0])?.passwordHash ?? null }] };
    if (sql.startsWith('WITH scrub AS')) {
      assert.match(sql, /DELETE FROM users WHERE id = \$1/, 'the orders and the account go in one statement');
      for (const order of orders.values()) {
        if (order.userId === p[0]) {
          order.customer = { name: 'Deleted customer', email: '', phone: '', address: '', city: order.customer.city };
          order.userId = null;
        }
      }
      users.delete(p[0]);
      for (const [hash, id] of sessions) if (id === p[0]) sessions.delete(hash);
      return { rows: [] };
    }
    return { rows: [] };
  },
};

describe('deleting an account', () => {
  let server;
  let base;
  before(async () => {
    server = createApp(db, { logError: () => {} }).listen(0, '127.0.0.1');
    await new Promise((resolve) => server.once('listening', resolve));
    base = `http://127.0.0.1:${server.address().port}`;
  });
  after(() => server.close());
  beforeEach(async () => {
    users.clear();
    sessions.clear();
    orders.clear();
    users.set('u1', { id: 'u1', name: 'Nimal', email: 'n@example.test', phone: '0771234567', passwordHash: await hashPassword('right password') });
    users.set('g1', { id: 'g1', name: 'Gayani', email: 'g@example.test', phone: '', passwordHash: null });
    sessions.set(sha256('token-u1'), 'u1');
    sessions.set(sha256('token-g1'), 'g1');
    orders.set('YL-1', { userId: 'u1', customer: { name: 'Nimal', email: 'n@example.test', phone: '0771234567', address: '1 Road', city: 'Kandy' } });
    orders.set('YL-2', { userId: 'g1', customer: { name: 'Gayani', email: 'g@example.test', phone: '', address: '2 Road', city: 'Galle' } });
  });

  const remove = async (token, body) => {
    const res = await fetch(`${base}/me`, {
      method: 'DELETE',
      headers: { 'Content-Type': 'application/json', ...(token && { Authorization: `Bearer ${token}` }) },
      body: body && JSON.stringify(body),
    });
    return { status: res.status, body: await res.json().catch(() => null) };
  };

  it('needs a signed-in user', async () => {
    assert.equal((await remove(null)).status, 401);
    assert.equal((await remove('wrong-token')).status, 401);
    assert.equal(users.size, 2);
  });

  it('asks an account with a password for it, and a wrong one deletes nothing', async () => {
    assert.equal((await remove('token-u1')).status, 403);
    const wrong = await remove('token-u1', { password: 'nope nope nope' });
    assert.equal(wrong.status, 403);
    assert.match(wrong.body.error, /password/i);
    assert.ok(users.has('u1'));
    assert.equal(orders.get('YL-1').customer.name, 'Nimal');
  });

  it('removes the account and strips every personal detail from its orders, but keeps the orders', async () => {
    assert.equal((await remove('token-u1', { password: 'right password' })).status, 204);
    assert.ok(!users.has('u1'));
    assert.equal(sessions.has(sha256('token-u1')), false);
    assert.deepEqual(orders.get('YL-1').customer, { name: 'Deleted customer', email: '', phone: '', address: '', city: 'Kandy' });
    assert.equal(orders.get('YL-1').userId, null);
    assert.ok(users.has('g1'), 'nobody else is touched');
    assert.equal(orders.get('YL-2').customer.name, 'Gayani');
  });

  it('lets a Google account, which has no password, delete itself', async () => {
    assert.equal((await remove('token-g1')).status, 204);
    assert.ok(!users.has('g1'));
    assert.equal(orders.get('YL-2').customer.address, '');
  });

  it('slows down password guessing', async () => {
    // A fresh user, because the limit is kept per user for the life of the server.
    users.set('u2', { id: 'u2', name: 'Kamal', email: 'k@example.test', phone: '', passwordHash: await hashPassword('right password') });
    sessions.set(sha256('token-u2'), 'u2');
    const statuses = [];
    for (let i = 0; i < 7; i++) statuses.push((await remove('token-u2', { password: `guess ${i} guess` })).status);
    assert.deepEqual(statuses, [403, 403, 403, 403, 403, 429, 429]);
    assert.ok(users.has('u2'));
  });
});
