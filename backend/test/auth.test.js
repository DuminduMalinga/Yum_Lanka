import assert from 'node:assert/strict';
import { after, before, beforeEach, describe, it } from 'node:test';
import { createApp } from '../src/app.js';
import { createLimiter } from '../src/auth.js';
import { hashPassword, verifyPassword } from '../src/passwords.js';

/** Just enough of the database for the auth routes. */
const users = new Map();
const sessions = new Map();
const db = {
  async query(sql, p = []) {
    if (sql.startsWith('INSERT INTO users')) {
      if (users.has(p[2])) throw Object.assign(new Error('duplicate key'), { code: '23505' });
      users.set(p[2], { id: p[0], name: p[1], email: p[2], phone: p[3], passwordHash: p[4] });
    } else if (sql.startsWith('INSERT INTO sessions')) {
      sessions.set(p[0], p[1]);
    } else if (sql.startsWith('DELETE FROM sessions WHERE token_hash')) {
      sessions.delete(p[0]);
    } else if (sql.includes('FROM sessions s JOIN users')) {
      assert.match(sql, /expires_at > now\(\)/);
      const user = [...users.values()].find((u) => u.id === sessions.get(p[0]));
      if (user) {
        const { passwordHash, ...safe } = user;
        return { rows: [safe] };
      }
    } else if (sql.includes('FROM users WHERE email')) {
      return { rows: users.has(p[0]) ? [users.get(p[0])] : [] };
    }
    return { rows: [] };
  },
};

const account = { name: 'Test Person', email: 'Test@Example.test', phone: '+94 77 000 0000', password: 'correct horse battery' };

describe('passwords', () => {
  it('are salted, hashed and verifiable', async () => {
    const first = await hashPassword('same password');
    const second = await hashPassword('same password');
    assert.notEqual(first, second);
    assert.match(first, /^scrypt\$32768\$8\$3\$/);
    assert.ok(!first.includes('same password'));
    assert.equal(await verifyPassword('same password', first), true);
    assert.equal(await verifyPassword('Same password', first), false);
  });
});

describe('limiter', () => {
  it('blocks after the limit and opens again after the window', () => {
    let time = 0;
    const allow = createLimiter({ limit: 2, windowMs: 100, now: () => time });
    assert.deepEqual([allow('a'), allow('a'), allow('a'), allow('b')], [true, true, false, true]);
    time = 101;
    assert.equal(allow('a'), true);
  });
});

describe('auth routes', () => {
  let server;
  let base;
  before(async () => {
    server = createApp(db, { logError: () => {} }).listen(0, '127.0.0.1');
    await new Promise((resolve) => server.once('listening', resolve));
    base = `http://127.0.0.1:${server.address().port}`;
  });
  after(() => server.close());
  beforeEach(() => {
    users.clear();
    sessions.clear();
  });

  const call = async (path, { body, token, method = body ? 'POST' : 'GET' } = {}) => {
    const res = await fetch(base + path, {
      method,
      headers: { ...(body && { 'Content-Type': 'application/json' }), ...(token && { Authorization: `Bearer ${token}` }) },
      body: body && JSON.stringify(body),
    });
    return { status: res.status, body: res.status === 204 ? null : await res.json() };
  };

  it('signs up, hiding the hash and storing only a hashed token', async () => {
    const { status, body } = await call('/auth/signup', { body: account });
    assert.equal(status, 201);
    assert.deepEqual(Object.keys(body.user).sort(), ['email', 'emailVerified', 'hasPassword', 'id', 'name', 'phone']);
    assert.equal(body.user.emailVerified, false);
    assert.equal(body.user.email, 'test@example.test');
    assert.ok(!sessions.has(body.token) && sessions.size === 1);
    assert.ok(!users.get('test@example.test').passwordHash.includes(account.password));
  });

  it('rejects a duplicate email and weak input', async () => {
    await call('/auth/signup', { body: account });
    assert.equal((await call('/auth/signup', { body: { ...account, email: 'test@example.test' } })).status, 409);
    for (const bad of [{ password: 'short' }, { email: 'nope' }, { name: 'x' }, { phone: 'abc' }]) {
      assert.equal((await call('/auth/signup', { body: { ...account, email: 'new@example.test', ...bad } })).status, 400);
    }
    assert.equal(users.size, 1);
  });

  it('logs in only with the right password, with one message for both failures', async () => {
    await call('/auth/signup', { body: account });
    const good = await call('/auth/login', { body: { email: ' TEST@example.test ', password: account.password } });
    assert.equal(good.status, 200);
    const wrong = await call('/auth/login', { body: { email: account.email, password: 'wrong password' } });
    const unknown = await call('/auth/login', { body: { email: 'who@example.test', password: 'wrong password' } });
    assert.deepEqual([wrong.status, unknown.status], [401, 401]);
    assert.deepEqual(wrong.body, unknown.body);
  });

  it('knows the user by token until logout', async () => {
    const { body } = await call('/auth/signup', { body: account });
    assert.equal((await call('/auth/me', { token: body.token })).body.user.name, 'Test Person');
    assert.equal((await call('/auth/me', { token: 'forged' })).status, 401);
    assert.equal((await call('/auth/me')).status, 401);
    assert.equal((await call('/auth/logout', { method: 'POST', token: body.token })).status, 204);
    assert.equal((await call('/auth/me', { token: body.token })).status, 401);
  });

  it('stops repeated password guessing', async () => {
    const guess = () => call('/auth/login', { body: { email: 'target@example.test', password: 'wrong password' } });
    let last;
    for (let i = 0; i < 11; i++) last = await guess();
    assert.equal(last.status, 429);
  });
});
