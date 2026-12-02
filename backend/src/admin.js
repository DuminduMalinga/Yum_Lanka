// The kitchen's controls: see active orders and move them along. Protected by one secret token
// (ADMIN_TOKEN). Without it these routes don't exist.
import { timingSafeEqual } from 'node:crypto';
import express from 'express';
import { adminHtml, adminScript } from './admin-page.js';
import { AuthError } from './auth.js';
import { ACTIVE, checkTransition, TRANSITIONS } from './status.js';
import { sha256 } from './session.js';

const MIN_TOKEN_LENGTH = 24;

/** Counts failed attempts per key; blocks a key for the window after [limit] failures. */
export function createFailureLimiter({ limit = 10, windowMs = 15 * 60 * 1000, now = Date.now } = {}) {
  const failures = new Map();
  const current = (key) => {
    const entry = failures.get(key);
    return entry && entry.until > now() ? entry : null;
  };
  return {
    blocked: (key) => (current(key)?.count ?? 0) >= limit,
    fail(key) {
      const entry = current(key) ?? { count: 0, until: now() + windowMs };
      entry.count++;
      failures.set(key, entry);
    },
  };
}

/** Token settings are usable only if long enough to be unguessable. */
export const validAdminToken = (token) => typeof token === 'string' && token.trim().length >= MIN_TOKEN_LENGTH;

const ADMIN_COLUMNS = `id, restaurant_name AS "restaurantName", lines, total, payment_method AS "paymentMethod",
  payment_status AS "paymentStatus", customer, status, created_at AS "placedAt", scheduled_for AS "scheduledFor"`;

export function adminRoutes(db, { adminToken, limiter = createFailureLimiter() } = {}) {
  const router = express.Router();
  if (!validAdminToken(adminToken)) return router;
  const expected = Buffer.from(sha256(adminToken.trim()));

  router.use('/admin', (req, res, next) => {
    res.set({
      'Cache-Control': 'no-store',
      'Content-Security-Policy': "default-src 'none'; script-src 'self'; style-src 'unsafe-inline'; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
      'X-Frame-Options': 'DENY',
      'X-Content-Type-Options': 'nosniff',
      'Referrer-Policy': 'no-referrer',
    });
    next();
  });

  router.get('/admin', (req, res) => res.type('html').send(adminHtml));
  router.get('/admin/app.js', (req, res) => res.type('js').send(adminScript));

  router.use('/admin/api', (req, res, next) => {
    if (limiter.blocked(req.ip)) throw new AuthError('Too many wrong tokens. Wait 15 minutes and try again.', 429);
    const given = Buffer.from(sha256(req.get('authorization')?.match(/^Bearer (\S+)$/)?.[1] ?? ''));
    if (!timingSafeEqual(given, expected)) {
      limiter.fail(req.ip);
      throw new AuthError('The admin token was not accepted', 401);
    }
    next();
  });

  router.get('/admin/api/orders', async (req, res) => {
    const [active, recent] = await Promise.all([
      db.query(`SELECT ${ADMIN_COLUMNS} FROM orders WHERE status = ANY($1) ORDER BY created_at`, [ACTIVE]),
      db.query(`SELECT ${ADMIN_COLUMNS} FROM orders WHERE status <> ALL($1) ORDER BY status_changed_at DESC LIMIT 10`, [ACTIVE]),
    ]);
    res.json({ active: active.rows, recent: recent.rows });
  });

  router.post('/admin/api/orders/:id/status', express.json({ limit: '2kb' }), async (req, res) => {
    const { status, from } = req.body ?? {};
    if (typeof status !== 'string' || !Object.hasOwn(TRANSITIONS, status)) throw new AuthError('Unknown status');
    const found = await db.query(
      `SELECT status, payment_method AS "paymentMethod", payment_status AS "paymentStatus" FROM orders WHERE id = $1`,
      [req.params.id],
    );
    const order = found.rows[0];
    if (!order) throw new AuthError('Order not found', 404);
    checkTransition(order, status);
    // The page says which status it was looking at, so two people can't both move the same order.
    if (typeof from === 'string' && from !== order.status) {
      throw new AuthError('Someone already changed this order. The list has been refreshed.', 409);
    }
    const changed = await db.query(
      `UPDATE orders SET status = $2, status_changed_at = now(), rider_lat = NULL, rider_lng = NULL, rider_at = NULL
       WHERE id = $1 AND status = $3 RETURNING id`,
      [req.params.id, status, order.status],
    );
    if (changed.rows.length === 0) throw new AuthError('Someone already changed this order. The list has been refreshed.', 409);
    res.json({ id: req.params.id, status });
  });

  return router;
}
