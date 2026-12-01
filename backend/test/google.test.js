import assert from 'node:assert/strict';
import { after, before, beforeEach, describe, it } from 'node:test';
import { createApp } from '../src/app.js';
import { googleVerifier, ownsEmail } from '../src/google.js';

/** Just enough of the database for these routes. */
const users = new Map();
const sessions = new Map();
const publicRow = (u) => u && { id: u.id, name: u.name, email: u.email, phone: u.phone };
const db = {
  async query(sql, p = []) {
    const all = [...users.values()];
    let row;
    if (sql.startsWith('INSERT INTO users (id, name, email, phone, google_sub)')) {
      users.set(p[0], { id: p[0], name: p[1], email: p[2], phone: p[3], googleSub: p[4], passwordHash: null });
    } else if (sql.startsWith('INSERT INTO users')) {
      users.set(p[0], { id: p[0], name: p[1], email: p[2], phone: p[3], passwordHash: p[4], googleSub: null });
    } else if (sql.startsWith('INSERT INTO sessions')) {
      sessions.set(p[0], p[1]);
    } else if (sql.startsWith('DELETE FROM sessions WHERE user_id = $1 AND')) {
      // Expired sessions only; none expire during a test.
    } else if (sql === 'DELETE FROM sessions WHERE user_id = $1') {
      for (const [token, userId] of sessions) if (userId === p[0]) sessions.delete(token);
    } else if (sql.startsWith('UPDATE users SET google_sub')) {
      Object.assign(users.get(p[0]), { googleSub: p[1], passwordHash: null, phone: '' });
    } else if (sql.startsWith('UPDATE users SET phone')) {
      users.get(p[0]).phone = p[1];
    } else if (sql.includes('FROM sessions s JOIN users')) {
      row = publicRow(users.get(sessions.get(p[0])));
    } else if (sql.includes('WHERE google_sub = $1')) {
      row = publicRow(all.find((u) => u.googleSub === p[0]));
    } else if (sql.includes('google_sub AS "googleSub" FROM users WHERE email')) {
      row = all.find((u) => u.email === p[0]);
    } else if (sql.includes('FROM users WHERE email')) {
      row = all.find((u) => u.email === p[0]);
    }
    return { rows: row ? [{ ...row }] : [] };
  },
};

// Stand-in for Google: each fake token maps to the claims a real, verified token would carry.
const tokens = {
  new: { sub: 'g-1', email: 'Person@Gmail.com', email_verified: true, name: 'Google <b>Person</b>' },
  victim: { sub: 'g-2', email: 'victim@gmail.com', email_verified: true, name: 'Real Owner' },
  thirdParty: { sub: 'g-3', email: 'victim@company.test', email_verified: true, name: 'Someone' },
  unverified: { sub: 'g-4', email: 'u@gmail.com', email_verified: false },
};
const google = async (idToken) => {
  if (!tokens[idToken]) throw new Error('Invalid token signature');
  return tokens[idToken];
};

describe('Google sign-in', () => {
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
    [server, base] = await listen(createApp(db, { google, logError: () => {} }));
    [offServer, offBase] = await listen(createApp(db, { logError: () => {} }));
  });
  after(() => {
    server.close();
    offServer.close();
  });
  beforeEach(() => {
    users.clear();
    sessions.clear();
  });

  const call = async (path, { body, token, method = body ? 'POST' : 'GET', url = base } = {}) => {
    const res = await fetch(url + path, {
      method,
      headers: { ...(body && { 'Content-Type': 'application/json' }), ...(token && { Authorization: `Bearer ${token}` }) },
      body: body && JSON.stringify(body),
    });
    return { status: res.status, body: res.status === 204 ? null : await res.json() };
  };
  const signIn = (idToken, url) => call('/auth/google', { body: { idToken }, url });
  const passwordSignup = (email) =>
    call('/auth/signup', { body: { name: 'First Comer', email, phone: '+94 77 111 1111', password: 'attacker password' } });

  it('creates one account, then reuses it', async () => {
    const first = await signIn('new');
    assert.equal(first.status, 200);
    assert.deepEqual([first.body.user.email, first.body.user.phone], ['person@gmail.com', '']);
    assert.ok(!first.body.user.name.includes('<'));
    assert.equal((await signIn('new')).body.user.id, first.body.user.id);
    assert.equal(users.size, 1);
  });

  it('rejects forged tokens and unverified email', async () => {
    assert.equal((await signIn('forged')).status, 401);
    assert.equal((await signIn('unverified')).status, 401);
    assert.equal(users.size, 0);
  });

  it('takes an unproven password account away from whoever created it', async () => {
    const squatter = await passwordSignup('victim@gmail.com');
    const owner = await signIn('victim');
    assert.equal(owner.body.user.id, squatter.body.user.id);
    assert.equal(owner.body.user.phone, '');
    assert.equal((await call('/auth/me', { token: squatter.body.token })).status, 401);
    assert.equal(
      (await call('/auth/login', { body: { email: 'victim@gmail.com', password: 'attacker password' } })).status,
      401,
    );
    assert.equal((await call('/auth/me', { token: owner.body.token })).status, 200);
  });

  it('does not link an address Google has no authority over', async () => {
    const original = await passwordSignup('victim@company.test');
    assert.equal((await signIn('thirdParty')).status, 409);
    assert.equal((await call('/auth/me', { token: original.body.token })).status, 200);
  });

  it('lets a signed-in user add a valid phone number', async () => {
    const { body } = await signIn('new');
    const patch = (phone, token = body.token) => call('/auth/me', { method: 'PATCH', body: { phone }, token });
    assert.equal((await patch('abc')).status, 400);
    assert.equal((await patch('+94 77 222 2222', 'forged')).status, 401);
    assert.equal((await patch('+94 77 222 2222')).body.user.phone, '+94 77 222 2222');
  });

  it('is off until a client ID is configured', async () => {
    assert.equal((await signIn('new', offBase)).status, 503);
    assert.equal(googleVerifier({ GOOGLE_CLIENT_ID: '  ' }), null);
  });

  it('asks the library to check the audience', async () => {
    let asked;
    const verify = googleVerifier({ GOOGLE_CLIENT_ID: 'my-client' }, {
      verifyIdToken: async (options) => {
        asked = options;
        return { getPayload: () => ({ sub: 'x' }) };
      },
    });
    await verify('t');
    assert.deepEqual(asked, { idToken: 't', audience: 'my-client' });
  });

  it('treats only Gmail and Workspace addresses as owned', () => {
    assert.equal(ownsEmail({ email: 'a@gmail.com', email_verified: true }), true);
    assert.equal(ownsEmail({ email: 'a@work.test', email_verified: true, hd: 'work.test' }), true);
    assert.equal(ownsEmail({ email: 'a@work.test', email_verified: true }), false);
    assert.equal(ownsEmail({ email: 'a@gmail.com', email_verified: false }), false);
  });
});
