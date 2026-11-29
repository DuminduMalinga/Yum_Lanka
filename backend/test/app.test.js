import assert from 'node:assert/strict';
import { after, before, describe, it } from 'node:test';
import { createApp } from '../src/app.js';

const restaurant = { id: 'a', name: 'A', district: 'Kandy' };
const dish = { id: 'a--rice', restaurantId: 'a', name: 'Rice', price: 500 };
const calls = [];
let failing = false;

const db = {
  async query(sql, params = []) {
    calls.push({ sql, params });
    if (failing) throw new Error('password authentication failed');
    if (sql.includes('FROM menu_items')) return { rows: [{ ...dish }] };
    if (sql.includes('WHERE id = $1')) return { rows: params[0] === 'a' ? [{ ...restaurant }] : [] };
    return { rows: [{ ...restaurant }] };
  },
};

describe('YumLanka API', () => {
  let server;
  let base;

  before(async () => {
    server = createApp(db, { logError: () => {} }).listen(0, '127.0.0.1');
    await new Promise((resolve) => server.once('listening', resolve));
    base = `http://127.0.0.1:${server.address().port}`;
  });
  after(() => server.close());

  const get = async (path, headers) => {
    const res = await fetch(base + path, { headers });
    return { status: res.status, headers: res.headers, body: await res.json() };
  };

  it('reports health', async () => {
    assert.deepEqual((await get('/health')).body, { status: 'ok' });
  });

  it('nests menus in the catalog', async () => {
    const { body } = await get('/catalog');
    assert.deepEqual(body.restaurants[0].menu, [{ id: 'a--rice', name: 'Rice', price: 500 }]);
  });

  it('passes the district as a query parameter, not as SQL text', async () => {
    calls.length = 0;
    const attack = "Kandy' OR '1'='1";
    await get(`/restaurants?district=${encodeURIComponent(attack)}`);
    assert.deepEqual(calls[0].params, [attack]);
    assert.ok(!calls[0].sql.includes(attack));
  });

  it('rejects a repeated district', async () => {
    assert.equal((await get('/restaurants?district=a&district=b')).status, 400);
  });

  it('returns one restaurant with its menu', async () => {
    const { status, body } = await get('/restaurants/a');
    assert.equal(status, 200);
    assert.equal(body.menu.length, 1);
  });

  it('returns 404 for unknown restaurants and routes', async () => {
    assert.equal((await get('/restaurants/missing')).status, 404);
    assert.equal((await get('/nope')).status, 404);
  });

  it('allows only localhost browser origins', async () => {
    const local = await get('/health', { Origin: 'http://localhost:5173' });
    assert.equal(local.headers.get('access-control-allow-origin'), 'http://localhost:5173');
    const other = await get('/health', { Origin: 'http://localhost.example.com' });
    assert.equal(other.headers.get('access-control-allow-origin'), null);
  });

  it('hides database errors from clients', async () => {
    failing = true;
    const { status, body } = await get('/catalog');
    failing = false;
    assert.equal(status, 500);
    assert.deepEqual(body, { error: 'Something went wrong' });
  });
});
