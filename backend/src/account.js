// A signed-in user's saved addresses and favorites. Every query is filtered by the user id taken
// from the session, never from the request, so one account can't read or change another's data.
// Each change answers with the full list, so the app never has to guess the result.
import { randomUUID } from 'node:crypto';
import express from 'express';
import { AuthError, createLimiter } from './auth.js';
import { verifyPassword } from './passwords.js';
import { bearerToken, findSessionUser } from './session.js';

const MAX_ADDRESSES = 10;
const MAX_FAVORITES = 200;

function field(value, name, { min, max }) {
  const text = typeof value === 'string' ? value.replace(/[<>\p{Cc}]/gu, ' ').trim() : '';
  if (text.length < min || text.length > max) throw new AuthError(`${name} is missing or not valid`);
  return text;
}

const readAddress = (body) => ({
  label: field(body?.label, 'Label', { min: 1, max: 30 }),
  line: field(body?.line, 'Address', { min: 5, max: 200 }),
  city: field(body?.city, 'City', { min: 2, max: 60 }),
});

export function accountRoutes(db) {
  const router = express.Router();
  const json = express.json({ limit: '4kb' });

  async function userId(req) {
    const user = await findSessionUser(db, bearerToken(req));
    if (!user) throw new AuthError('Please log in again', 401);
    return user.id;
  }

  async function addresses(res, user, status = 200) {
    const { rows } = await db.query(
      `SELECT id, label, line, city, is_default AS "isDefault" FROM addresses
       WHERE user_id = $1 ORDER BY created_at, id`,
      [user],
    );
    res.status(status).set('Cache-Control', 'no-store').json({ addresses: rows });
  }

  /** One statement, so there is never a moment with two defaults. */
  const makeDefault = (user, id) =>
    db.query('UPDATE addresses SET is_default = (id = $2) WHERE user_id = $1', [user, id]);

  async function requireAddress(user, id) {
    const { rows } = await db.query('SELECT id FROM addresses WHERE user_id = $1 AND id = $2', [user, id]);
    if (!rows[0]) throw new AuthError('Address not found', 404);
  }

  router.get('/me/addresses', async (req, res) => addresses(res, await userId(req)));

  router.post('/me/addresses', json, async (req, res) => {
    const user = await userId(req);
    const { label, line, city } = readAddress(req.body);
    const { rows } = await db.query('SELECT count(*)::int AS n FROM addresses WHERE user_id = $1', [user]);
    if (rows[0].n >= MAX_ADDRESSES) throw new AuthError(`You can save up to ${MAX_ADDRESSES} addresses`, 409);
    const id = randomUUID();
    await db.query('INSERT INTO addresses (id, user_id, label, line, city) VALUES ($1, $2, $3, $4, $5)',
      [id, user, label, line, city]);
    // A newly added address is the one the user wants to use.
    await makeDefault(user, id);
    await addresses(res, user, 201);
  });

  router.put('/me/addresses/:id', json, async (req, res) => {
    const user = await userId(req);
    const { label, line, city } = readAddress(req.body);
    await requireAddress(user, req.params.id);
    await db.query('UPDATE addresses SET label = $3, line = $4, city = $5 WHERE user_id = $1 AND id = $2',
      [user, req.params.id, label, line, city]);
    await addresses(res, user);
  });

  router.put('/me/addresses/:id/default', async (req, res) => {
    const user = await userId(req);
    await requireAddress(user, req.params.id);
    await makeDefault(user, req.params.id);
    await addresses(res, user);
  });

  router.delete('/me/addresses/:id', async (req, res) => {
    const user = await userId(req);
    await requireAddress(user, req.params.id);
    await db.query('DELETE FROM addresses WHERE user_id = $1 AND id = $2', [user, req.params.id]);
    // If the default went, the oldest remaining address takes its place.
    await db.query(
      `UPDATE addresses SET is_default = true
       WHERE id = (SELECT id FROM addresses WHERE user_id = $1 ORDER BY created_at, id LIMIT 1)
         AND NOT EXISTS (SELECT 1 FROM addresses WHERE user_id = $1 AND is_default)`,
      [user],
    );
    await addresses(res, user);
  });

  async function favorites(res, user) {
    const { rows } = await db.query(
      'SELECT restaurant_id AS id FROM favorites WHERE user_id = $1 ORDER BY created_at, restaurant_id', [user]);
    res.set('Cache-Control', 'no-store').json({ favorites: rows.map((r) => r.id) });
  }

  router.get('/me/favorites', async (req, res) => favorites(res, await userId(req)));

  router.put('/me/favorites/:restaurantId', async (req, res) => {
    const user = await userId(req);
    const known = await db.query('SELECT id FROM restaurants WHERE id = $1', [req.params.restaurantId]);
    if (!known.rows[0]) throw new AuthError('Restaurant not found', 404);
    const { rows } = await db.query('SELECT count(*)::int AS n FROM favorites WHERE user_id = $1', [user]);
    if (rows[0].n >= MAX_FAVORITES) throw new AuthError('You have too many favorites', 409);
    await db.query('INSERT INTO favorites (user_id, restaurant_id) VALUES ($1, $2) ON CONFLICT DO NOTHING',
      [user, req.params.restaurantId]);
    await favorites(res, user);
  });

  router.delete('/me/favorites/:restaurantId', async (req, res) => {
    const user = await userId(req);
    await db.query('DELETE FROM favorites WHERE user_id = $1 AND restaurant_id = $2', [user, req.params.restaurantId]);
    await favorites(res, user);
  });

  // Deleting the account removes the user, their sessions, addresses, favorites and codes (the
  // database cascades). Their past orders stay for the restaurant's records, but lose every personal
  // detail. One statement, so the orders are never scrubbed without the account going, or the reverse.
  // An account with a password must give it, so a stolen session alone can't erase it.
  const wrongPasswords = createLimiter({ limit: 5 });
  router.delete('/me', json, async (req, res) => {
    const user = await findSessionUser(db, bearerToken(req));
    if (!user) throw new AuthError('Please log in again', 401);
    const { rows } = await db.query('SELECT password_hash AS "passwordHash" FROM users WHERE id = $1', [user.id]);
    const hash = rows[0]?.passwordHash;
    if (hash) {
      if (!wrongPasswords(`delete ${user.id}`)) throw new AuthError('Too many attempts. Wait 15 minutes and try again.', 429);
      const given = typeof req.body?.password === 'string' ? req.body.password : '';
      if (!(await verifyPassword(given, hash))) throw new AuthError('That password isn’t right', 403);
    }
    await db.query(
      `WITH scrub AS (
         UPDATE orders
         SET customer = jsonb_build_object('name', 'Deleted customer', 'email', '', 'phone', '', 'address', '', 'city', customer->>'city'),
             user_id = NULL
         WHERE user_id = $1
       )
       DELETE FROM users WHERE id = $1`,
      [user.id],
    );
    res.set('Cache-Control', 'no-store').sendStatus(204);
  });

  return router;
}
