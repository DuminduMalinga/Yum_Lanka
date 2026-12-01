import assert from 'node:assert/strict';
import { after, before, beforeEach, describe, it } from 'node:test';
import { createApp } from '../src/app.js';
import { codeEmail } from '../src/codes.js';
import { mailerConfig } from '../src/mailer.js';
import { verifyPassword } from '../src/passwords.js';

/** Just enough of the database for sign-up, codes, reset and sessions. */
const users = new Map(); // by email
const sessions = new Map(); // token hash -> user id
const codes = new Map(); // `${userId}:${purpose}` -> { codeHash, attempts, expired }
const db = {
  async query(sql, p = []) {
    const byId = (id) => [...users.values()].find((u) => u.id === id);
    if (sql.startsWith('INSERT INTO users')) {
      users.set(p[2], { id: p[0], name: p[1], email: p[2], phone: p[3], passwordHash: p[4], emailVerified: false });
    } else if (sql.startsWith('INSERT INTO sessions')) {
      sessions.set(p[0], p[1]);
    } else if (sql.startsWith('DELETE FROM sessions WHERE user_id')) {
      for (const [hash, id] of sessions) if (id === p[0]) sessions.delete(hash);
    } else if (sql.includes('FROM sessions s JOIN users')) {
      const user = byId(sessions.get(p[0]));
      return { rows: user ? [{ ...user, passwordHash: undefined }] : [] };
    } else if (sql.startsWith('INSERT INTO email_codes')) {
      codes.set(`${p[0]}:${p[1]}`, { codeHash: p[2], attempts: 0, expired: false });
    } else if (sql.startsWith('UPDATE email_codes SET attempts')) {
      const entry = codes.get(`${p[0]}:${p[1]}`);
      if (!entry || entry.expired || entry.attempts >= p[2]) return { rows: [] };
      entry.attempts++;
      return { rows: [{ codeHash: entry.codeHash }] };
    } else if (sql.startsWith('DELETE FROM email_codes WHERE user_id = $1 AND purpose')) {
      codes.delete(`${p[0]}:${p[1]}`);
    } else if (sql.startsWith('DELETE FROM email_codes WHERE user_id')) {
      for (const key of [...codes.keys()]) if (key.startsWith(`${p[0]}:`)) codes.delete(key);
    } else if (sql.startsWith('UPDATE users SET password_hash')) {
      Object.assign(byId(p[0]), { passwordHash: p[1], emailVerified: true });
    } else if (sql.startsWith('UPDATE users SET email_verified')) {
      byId(p[0]).emailVerified = true;
    } else if (sql.includes('FROM users WHERE email')) {
      return { rows: users.has(p[0]) ? [users.get(p[0])] : [] };
    }
    return { rows: [] };
  },
};

const account = { name: 'Test <b>Person</b>', email: 'test@example.test', phone: '+94 77 000 0000', password: 'correct horse battery' };

describe('email codes', () => {
  let server;
  let base;
  let sent;
  let failSending = false;
  const mailer = async (mail) => {
    if (failSending) throw new Error('provider down');
    sent.push(mail);
  };
  const codeFrom = (mail) => mail.text.match(/: (\d{6})\n/)[1];

  const call = async (path, { body, token } = {}) => {
    const res = await fetch(base + path, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', ...(token && { Authorization: `Bearer ${token}` }) },
      body: body && JSON.stringify(body),
    });
    return { status: res.status, body: await res.json().catch(() => null) };
  };
  const signUp = async () => (await call('/auth/signup', { body: account })).body;

  before(async () => {
    server = createApp(db, { logError: () => {}, mailer }).listen(0, '127.0.0.1');
    await new Promise((resolve) => server.once('listening', resolve));
    base = `http://127.0.0.1:${server.address().port}`;
  });
  after(() => server.close());
  beforeEach(() => {
    users.clear();
    sessions.clear();
    codes.clear();
    sent = [];
    failSending = false;
  });

  it('sign-up sends a code, and entering it confirms the address', async () => {
    const { token, user } = await signUp();
    assert.equal(user.emailVerified, false);
    assert.equal(sent.length, 1);
    assert.equal(sent[0].to, 'test@example.test');
    // The stored value is a hash of the code, never the code.
    assert.ok(![...codes.values()].some((c) => c.codeHash.includes(codeFrom(sent[0]))));

    assert.equal((await call('/auth/verify', { token, body: { code: '000000' } })).status, 400);
    const ok = await call('/auth/verify', { token, body: { code: codeFrom(sent[0]) } });
    assert.equal(ok.status, 200);
    assert.equal(ok.body.user.emailVerified, true);
    assert.equal(users.get('test@example.test').emailVerified, true);
  });

  it('a code works once, and five wrong tries burn it', async () => {
    const { token } = await signUp();
    const code = codeFrom(sent[0]);
    for (let i = 0; i < 5; i++) await call('/auth/verify', { token, body: { code: '111111' === code ? '222222' : '111111' } });
    assert.equal((await call('/auth/verify', { token, body: { code } })).status, 400);

    assert.equal((await call('/auth/verify/send', { token })).status, 204);
    const fresh = codeFrom(sent[1]);
    assert.equal((await call('/auth/verify', { token, body: { code: fresh } })).status, 200);
    codes.set(`${users.get('test@example.test').id}:verify`, { codeHash: 'x', attempts: 0, expired: true });
    assert.equal((await call('/auth/verify', { token, body: { code: fresh } })).status, 200); // already confirmed
  });

  it('an expired code is refused', async () => {
    const { token } = await signUp();
    const code = codeFrom(sent[0]);
    for (const entry of codes.values()) entry.expired = true;
    assert.equal((await call('/auth/verify', { token, body: { code } })).status, 400);
  });

  it('forgot password answers the same for known and unknown emails, and only emails real accounts', async () => {
    await signUp();
    sent = [];
    const known = await call('/auth/forgot', { body: { email: 'test@example.test' } });
    const unknown = await call('/auth/forgot', { body: { email: 'nobody@example.test' } });
    assert.deepEqual([known.status, unknown.status], [204, 204]);
    assert.equal(sent.length, 1);
    assert.match(sent[0].subject, /Reset/);
  });

  it('a send failure does not reveal anything', async () => {
    await signUp();
    failSending = true;
    assert.equal((await call('/auth/forgot', { body: { email: 'test@example.test' } })).status, 204);
  });

  it('resets the password with the code, ends old sessions, and the code cannot be reused', async () => {
    const { token } = await signUp();
    sent = [];
    await call('/auth/forgot', { body: { email: 'test@example.test' } });
    const code = codeFrom(sent[0]);

    const weak = await call('/auth/reset', { body: { email: 'test@example.test', code, password: 'short' } });
    assert.equal(weak.status, 400);
    const wrong = await call('/auth/reset', { body: { email: 'test@example.test', code: '123456', password: 'a brand new password' } });
    assert.equal(wrong.status, 400);

    const ok = await call('/auth/reset', { body: { email: 'test@example.test', code, password: 'a brand new password' } });
    assert.equal(ok.status, 204);
    const user = users.get('test@example.test');
    assert.equal(await verifyPassword('a brand new password', user.passwordHash), true);
    assert.equal(user.emailVerified, true);
    assert.equal(sessions.has(token), false);
    assert.equal(sessions.size, 0);
    assert.equal((await call('/auth/reset', { body: { email: 'test@example.test', code, password: 'another password 1' } })).status, 400);
    assert.equal((await call('/auth/reset', { body: { email: 'nobody@example.test', code, password: 'another password 1' } })).status, 400);
  });

  it('limits how many codes can be requested for one address', async () => {
    // A fresh address, because the limit is kept per address for the life of the server.
    await call('/auth/signup', { body: { ...account, email: 'limit@example.test' } });
    const results = [];
    for (let i = 0; i < 4; i++) results.push((await call('/auth/forgot', { body: { email: 'limit@example.test' } })).status);
    assert.deepEqual(results, [204, 204, 204, 429]);
  });

  it('escapes the name in the HTML email', () => {
    const { html, text } = codeEmail('<script>alert(1)</script>', '123456', 'reset');
    assert.ok(!html.includes('<script>'));
    assert.ok(html.includes('&lt;script&gt;'));
    assert.ok(text.includes('123456'));
  });
});

describe('email codes when email is not set up', () => {
  it('stays off without a key, and still lets people sign up', async () => {
    assert.equal(mailerConfig({}), null);
    assert.equal(mailerConfig({ RESEND_API_KEY: 'x' }), null);
    users.clear();
    const server = createApp(db, { logError: () => {} }).listen(0, '127.0.0.1');
    await new Promise((resolve) => server.once('listening', resolve));
    const base = `http://127.0.0.1:${server.address().port}`;
    const post = (path, body) => fetch(base + path, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) });
    assert.equal((await post('/auth/signup', account)).status, 201);
    assert.equal((await post('/auth/forgot', { email: account.email })).status, 503);
    server.close();
  });
});
