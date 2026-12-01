// Sign-up, login and sessions. A session is a random token; the database keeps only its hash,
// so logging out (deleting the row) really ends it.
import { createHash, randomBytes, randomUUID } from 'node:crypto';
import express from 'express';
import { hashPassword, verifyPassword } from './passwords.js';

const SESSION_DAYS = 30;
const sha256 = (text) => createHash('sha256').update(text).digest('hex');

export class AuthError extends Error {
  constructor(message, status = 400) {
    super(message);
    this.status = status;
  }
}

function field(value, name, { min = 1, max }) {
  const text = typeof value === 'string' ? value.trim() : '';
  if (text.length < min || text.length > max) throw new AuthError(`${name} is missing or not valid`);
  return text;
}

function readEmail(value) {
  const email = field(value, 'Email', { max: 100 }).toLowerCase();
  if (!/^[^@\s<>]+@[^@\s<>]+\.[^@\s<>]+$/.test(email)) throw new AuthError('Email is not valid');
  return email;
}

function readPassword(value) {
  // Not trimmed: spaces are part of a password.
  if (typeof value !== 'string' || value.length < 8 || value.length > 128) {
    throw new AuthError('Password must be 8 to 128 characters');
  }
  return value;
}

/**
 * Slows password guessing: at most [limit] tries per key in each window. Kept in memory,
 * so it resets on restart and works for a single server only.
 */
export function createLimiter({ limit = 10, windowMs = 15 * 60 * 1000, now = Date.now } = {}) {
  const tries = new Map();
  return (key) => {
    const time = now();
    if (tries.size > 10000) {
      for (const [k, v] of tries) if (v.until <= time) tries.delete(k);
    }
    let entry = tries.get(key);
    if (!entry || entry.until <= time) tries.set(key, (entry = { count: 0, until: time + windowMs }));
    return ++entry.count <= limit;
  };
}

const publicUser = ({ id, name, email, phone }) => ({ id, name, email, phone });

export function authRoutes(db, { limiter = createLimiter() } = {}) {
  const router = express.Router();
  const json = express.json({ limit: '4kb' });
  // Compared against when the email is unknown, so both failures take about as long.
  const decoy = hashPassword(randomBytes(16).toString('hex'));

  const allow = (key) => {
    if (!limiter(key)) throw new AuthError('Too many attempts. Wait 15 minutes and try again.', 429);
  };

  async function startSession(userId) {
    const token = randomBytes(32).toString('base64url');
    await db.query('DELETE FROM sessions WHERE user_id = $1 AND expires_at <= now()', [userId]);
    await db.query(
      `INSERT INTO sessions (token_hash, user_id, expires_at) VALUES ($1, $2, now() + make_interval(days => $3))`,
      [sha256(token), userId, SESSION_DAYS],
    );
    return token;
  }

  const bearer = (req) => req.get('authorization')?.match(/^Bearer (\S+)$/)?.[1];

  router.post('/auth/signup', json, async (req, res) => {
    allow(`signup ${req.ip}`);
    const name = field(req.body?.name, 'Name', { min: 2, max: 100 }).replace(/[<>\p{Cc}]/gu, ' ');
    const email = readEmail(req.body?.email);
    const phone = field(req.body?.phone, 'Phone', { max: 20 });
    if (!/^\+?[0-9 ]{9,19}$/.test(phone)) throw new AuthError('Phone number is not valid');
    const user = { id: randomUUID(), name, email, phone };
    try {
      await db.query('INSERT INTO users (id, name, email, phone, password_hash) VALUES ($1, $2, $3, $4, $5)',
        [user.id, name, email, phone, await hashPassword(readPassword(req.body?.password))]);
    } catch (err) {
      // Unique violation. Checked by the database, so two sign-ups at once can't both succeed.
      if (err.code === '23505') throw new AuthError('An account with this email already exists', 409);
      throw err;
    }
    res.status(201).set('Cache-Control', 'no-store').json({ token: await startSession(user.id), user });
  });

  router.post('/auth/login', json, async (req, res) => {
    const email = readEmail(req.body?.email);
    const password = readPassword(req.body?.password);
    allow(`login ${req.ip} ${email}`);
    const { rows } = await db.query('SELECT id, name, email, phone, password_hash AS "passwordHash" FROM users WHERE email = $1', [email]);
    const correct = await verifyPassword(password, rows[0]?.passwordHash ?? (await decoy));
    // One message for both cases, so login doesn't reveal which emails have accounts.
    if (!rows[0] || !correct) throw new AuthError('Email or password is incorrect', 401);
    res.set('Cache-Control', 'no-store').json({ token: await startSession(rows[0].id), user: publicUser(rows[0]) });
  });

  router.get('/auth/me', async (req, res) => {
    const token = bearer(req);
    const { rows } = token
      ? await db.query(
          `SELECT u.id, u.name, u.email, u.phone FROM sessions s JOIN users u ON u.id = s.user_id
           WHERE s.token_hash = $1 AND s.expires_at > now()`,
          [sha256(token)],
        )
      : { rows: [] };
    if (!rows[0]) throw new AuthError('Please log in again', 401);
    res.set('Cache-Control', 'no-store').json({ user: publicUser(rows[0]) });
  });

  router.post('/auth/logout', async (req, res) => {
    const token = bearer(req);
    if (token) await db.query('DELETE FROM sessions WHERE token_hash = $1', [sha256(token)]);
    res.sendStatus(204);
  });

  return router;
}
