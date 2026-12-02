import assert from 'node:assert/strict';
import { after, before, describe, it } from 'node:test';
import { createApp } from '../src/app.js';
import { sha256 } from '../src/session.js';

const users = new Map([['u1', { id: 'u1', name: 'Nimal', email: 'n@example.test', phone: '+94 77 111 2222' }]]);
const sessions = new Map([[sha256('tok'), 'u1']]);
const db = {
  async query(sql, p = []) {
    if (sql.includes('FROM sessions s JOIN users')) {
      const user = users.get(sessions.get(p[0]));
      return { rows: user ? [{ ...user, emailVerified: true, hasPassword: true }] : [] };
    }
    if (sql.startsWith('UPDATE users SET name')) Object.assign(users.get(p[0]), { name: p[1], phone: p[2] });
    return { rows: [] };
  },
};

describe('changing your name and phone number', () => {
  let server;
  let base;
  before(async () => {
    server = createApp(db, { logError: () => {} }).listen(0, '127.0.0.1');
    await new Promise((resolve) => server.once('listening', resolve));
    base = `http://127.0.0.1:${server.address().port}`;
  });
  after(() => server.close());

  const patch = async (body, token = 'tok') => {
    const res = await fetch(`${base}/auth/me`, {
      method: 'PATCH',
      headers: { 'Content-Type': 'application/json', ...(token && { Authorization: `Bearer ${token}` }) },
      body: JSON.stringify(body),
    });
    return { status: res.status, body: await res.json() };
  };

  it('changes only what is sent, and tidies both', async () => {
    const renamed = await patch({ name: '  Nimal <Perera> ' });
    assert.equal(renamed.status, 200);
    assert.equal(renamed.body.user.name, 'Nimal  Perera', 'spaces around it and angle brackets are removed');
    assert.equal(renamed.body.user.phone, '+94 77 111 2222');

    const rephoned = await patch({ phone: '0712345678' });
    assert.equal(rephoned.body.user.phone, '+94 71 234 5678');
    assert.equal(rephoned.body.user.name, 'Nimal  Perera');
    assert.deepEqual([users.get('u1').name, users.get('u1').phone], ['Nimal  Perera', '+94 71 234 5678']);
  });

  it('refuses a bad name, a bad phone, an empty change and a stranger, changing nothing', async () => {
    const before = structuredClone(users.get('u1'));
    assert.equal((await patch({ name: 'x' })).status, 400);
    assert.equal((await patch({ name: 'y'.repeat(101) })).status, 400);
    assert.equal((await patch({ phone: '12345' })).status, 400);
    assert.equal((await patch({})).status, 400);
    assert.equal((await patch({ name: 'Someone Else' }, 'wrong')).status, 401);
    assert.deepEqual(users.get('u1'), before);
  });
});
