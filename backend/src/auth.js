// Sign-up, login and sessions. A session is a random token; the database keeps only its hash,
// so logging out (deleting the row) really ends it.
import { randomBytes, randomUUID } from 'node:crypto';
import express from 'express';
import { sendCode } from './codes.js';
import { normalizePhone } from './phone.js';
import { ownsEmail } from './google.js';
import { hashPassword, verifyPassword } from './passwords.js';
import { bearerToken as bearer, findSessionUser, sha256 } from './session.js';

const SESSION_DAYS = 30;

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

export function readEmail(value) {
  const email = field(value, 'Email', { max: 100 }).toLowerCase();
  if (!/^[^@\s<>]+@[^@\s<>]+\.[^@\s<>]+$/.test(email)) throw new AuthError('Email is not valid');
  return email;
}

export function readPassword(value) {
  // Not trimmed: spaces are part of a password.
  if (typeof value !== 'string' || value.length < 8 || value.length > 128) {
    throw new AuthError('Password must be 8 to 128 characters');
  }
  return value;
}

function readPhone(value) {
  const phone = normalizePhone(value);
  if (!phone) throw new AuthError('Enter a Sri Lankan phone number, like 077 123 4567');
  return phone;
}

const cleanName = (name) => name.replace(/[<>\p{Cc}]/gu, ' ').trim();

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

// hasPassword tells the app whether deleting the account needs a password: Google accounts have none.
const publicUser = ({ id, name, email, phone, emailVerified, hasPassword }) => ({
  id, name, email, phone, emailVerified: Boolean(emailVerified), hasPassword: hasPassword === true,
});

export function authRoutes(db, { limiter = createLimiter(), google = null, mailer = null, logError = console.error } = {}) {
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

  router.post('/auth/signup', json, async (req, res) => {
    allow(`signup ${req.ip}`);
    const name = cleanName(field(req.body?.name, 'Name', { min: 2, max: 100 }));
    const email = readEmail(req.body?.email);
    const phone = readPhone(req.body?.phone);
    const user = { id: randomUUID(), name, email, phone };
    try {
      await db.query('INSERT INTO users (id, name, email, phone, password_hash) VALUES ($1, $2, $3, $4, $5)',
        [user.id, name, email, phone, await hashPassword(readPassword(req.body?.password))]);
    } catch (err) {
      // Unique violation. Checked by the database, so two sign-ups at once can't both succeed.
      if (err.code === '23505') throw new AuthError('An account with this email already exists', 409);
      throw err;
    }
    // Best effort: the account exists either way, and the app can ask for the code again.
    if (mailer) await sendCode(db, mailer, user, 'verify').catch((err) => logError('Could not send a confirmation code:', err.message));
    res.status(201).set('Cache-Control', 'no-store').json({ token: await startSession(user.id), user: { ...user, emailVerified: false, hasPassword: true } });
  });

  router.post('/auth/login', json, async (req, res) => {
    const email = readEmail(req.body?.email);
    const password = readPassword(req.body?.password);
    allow(`login ${req.ip} ${email}`);
    const { rows } = await db.query('SELECT id, name, email, phone, email_verified AS "emailVerified", password_hash AS "passwordHash" FROM users WHERE email = $1', [email]);
    const correct = await verifyPassword(password, rows[0]?.passwordHash ?? (await decoy));
    // One message for both cases, so login doesn't reveal which emails have accounts.
    if (!rows[0] || !correct) throw new AuthError('Email or password is incorrect', 401);
    res.set('Cache-Control', 'no-store').json({ token: await startSession(rows[0].id), user: publicUser({ ...rows[0], hasPassword: true }) });
  });

  /** Finds, links or creates the account for a verified Google identity. */
  async function googleUser(claims) {
    const email = claims.email.toLowerCase();
    const byGoogle = await db.query('SELECT id, name, email, phone, email_verified AS "emailVerified" FROM users WHERE google_sub = $1', [claims.sub]);
    if (byGoogle.rows[0]) return byGoogle.rows[0];

    const byEmail = await db.query(
      'SELECT id, name, email, phone, email_verified AS "emailVerified", google_sub AS "googleSub" FROM users WHERE email = $1', [email]);
    const existing = byEmail.rows[0];
    if (existing) {
      if (existing.googleSub || !ownsEmail(claims)) {
        throw new AuthError('An account with this email already exists. Log in with your password.', 409);
      }
      // Email sign-up doesn't prove who owns an address, so someone else may have set that
      // password. Google just proved ownership: remove it and end every session made with it.
      await db.query("UPDATE users SET google_sub = $2, password_hash = NULL, phone = '', email_verified = true WHERE id = $1", [existing.id, claims.sub]);
      await db.query('DELETE FROM sessions WHERE user_id = $1', [existing.id]);
      return { ...existing, phone: '', emailVerified: true };
    }

    const user = { id: randomUUID(), name: cleanName(claims.name || email.split('@')[0]).slice(0, 100), email, phone: '' };
    await db.query('INSERT INTO users (id, name, email, phone, google_sub, email_verified) VALUES ($1, $2, $3, $4, $5, true)',
      [user.id, user.name, user.email, user.phone, claims.sub]);
    return { ...user, emailVerified: true };
  }

  router.post('/auth/google', express.json({ limit: '8kb' }), async (req, res) => {
    if (!google) throw new AuthError('Google sign-in isn’t set up on the server yet', 503);
    allow(`google ${req.ip}`);
    const idToken = field(req.body?.idToken, 'Google token', { max: 4096 });
    let claims;
    try {
      claims = await google(idToken);
    } catch {
      throw new AuthError('Google sign-in failed. Try again.', 401);
    }
    if (!claims?.sub || !claims.email || claims.email_verified !== true) {
      throw new AuthError('Google didn’t confirm your email address', 401);
    }
    const user = await googleUser(claims);
    res.set('Cache-Control', 'no-store').json({ token: await startSession(user.id), user: publicUser(user) });
  });

  async function sessionUser(req) {
    const user = await findSessionUser(db, bearer(req));
    if (!user) throw new AuthError('Please log in again', 401);
    return user;
  }

  router.get('/auth/me', async (req, res) => {
    res.set('Cache-Control', 'no-store').json({ user: publicUser(await sessionUser(req)) });
  });

  router.patch('/auth/me', json, async (req, res) => {
    const user = await sessionUser(req);
    // Either field may be sent; whatever is sent is checked, and at least one must be.
    const { name: sentName, phone: sentPhone } = req.body ?? {};
    if (sentName === undefined && sentPhone === undefined) throw new AuthError('Nothing to change');
    const name = sentName === undefined ? user.name : cleanName(field(sentName, 'Name', { min: 2, max: 100 }));
    const phone = sentPhone === undefined ? user.phone : readPhone(sentPhone);
    await db.query('UPDATE users SET name = $2, phone = $3 WHERE id = $1', [user.id, name, phone]);
    res.set('Cache-Control', 'no-store').json({ user: publicUser({ ...user, name, phone }) });
  });

  router.post('/auth/logout', async (req, res) => {
    const token = bearer(req);
    if (token) await db.query('DELETE FROM sessions WHERE token_hash = $1', [sha256(token)]);
    res.sendStatus(204);
  });

  return router;
}
