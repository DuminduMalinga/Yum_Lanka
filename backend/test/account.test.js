import assert from 'node:assert/strict';
import { after, before, beforeEach, describe, it } from 'node:test';
import { createApp } from '../src/app.js';

// Records every query. Only the token "good" belongs to a user.
const queries = [];
const db = {
  async query(sql, params = []) {
    queries.push({ sql, params });
    if (sql.includes('FROM sessions s JOIN users')) {
      return { rows: params[0] === GOOD_HASH ? [{ id: 'me', name: 'Me', email: 'me@example.test', phone: '' }] : [] };
    }
    if (sql.includes('count(*)')) return { rows: [{ n: 0 }] };
    return { rows: [] };
  },
};
const GOOD_HASH = '770e607624d689265ca6c44884d0807d9b054d23c473c106c72be9de08b7376c';

const routes = [
  ['GET', '/me/addresses'], ['POST', '/me/addresses'], ['PUT', '/me/addresses/x'], ['PUT', '/me/addresses/x/default'],
  ['DELETE', '/me/addresses/x'], ['GET', '/me/favorites'], ['PUT', '/me/favorites/x'], ['DELETE', '/me/favorites/x'],
  ['GET', '/me/orders'],
];

describe('saved data routes', () => {
  let server;
  let base;
  before(async () => {
    server = createApp(db, { logError: () => {} }).listen(0, '127.0.0.1');
    await new Promise((resolve) => server.once('listening', resolve));
    base = `http://127.0.0.1:${server.address().port}`;
  });
  after(() => server.close());
  beforeEach(() => {
    queries.length = 0;
  });

  const call = (method, path, { token, body } = {}) =>
    fetch(base + path, {
      method,
      headers: { ...(body && { 'Content-Type': 'application/json' }), ...(token && { Authorization: `Bearer ${token}` }) },
      body: body && JSON.stringify(body),
    });

  it('refuses every route without a valid session', async () => {
    for (const [method, path] of routes) {
      assert.equal((await call(method, path)).status, 401, `${method} ${path}`);
      assert.equal((await call(method, path, { token: 'forged' })).status, 401, `${method} ${path}`);
    }
    assert.ok(queries.every((q) => q.sql.includes('FROM sessions')), 'nothing else was read or written');
  });

  it('filters every query on private data by the session’s user, never one from the request', async () => {
    const address = { label: 'Home', line: '1 Test Street', city: 'Colombo', userId: 'someone-else' };
    for (const [method, path] of routes) {
      await call(method, path, { token: 'good', body: method === 'GET' ? undefined : address });
    }
    const privateQueries = queries.filter((q) => /(FROM|INTO|UPDATE) (addresses|favorites|orders)/.test(q.sql));
    assert.ok(privateQueries.length >= routes.length - 1);
    for (const q of privateQueries) assert.ok(q.params.includes('me') && !q.params.includes('someone-else'), q.sql);
  });

  it('rejects an incomplete address', async () => {
    for (const bad of [{}, { label: 'Home', line: 'x', city: 'Colombo' }, { label: '', line: '1 Test Street', city: 'Colombo' }]) {
      assert.equal((await call('POST', '/me/addresses', { token: 'good', body: bad })).status, 400);
    }
  });

  it('allows the browser to use PUT and DELETE from localhost', async () => {
    const res = await fetch(`${base}/me/favorites/x`, { method: 'OPTIONS', headers: { Origin: 'http://localhost:5000' } });
    assert.match(res.headers.get('access-control-allow-methods'), /PUT.*DELETE/);
  });
});
