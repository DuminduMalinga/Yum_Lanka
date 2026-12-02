// Forgotten passwords and email confirmation, using the codes in codes.js.
import express from 'express';
import { AuthError, createLimiter, readEmail, readPassword } from './auth.js';
import { sendCode, useCode } from './codes.js';
import { hashPassword } from './passwords.js';
import { bearerToken, findSessionUser } from './session.js';

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

/** @param mailer from mailer.js, or null when email isn't set up. */
export function recoveryRoutes(db, { mailer = null, logError = console.error, minMs = 600 } = {}) {
  const router = express.Router();
  const json = express.json({ limit: '4kb' });
  // Emails are limited tightly, so nobody can use this to flood an inbox.
  const sendLimit = createLimiter({ limit: 3 });
  const tryLimit = createLimiter({ limit: 10 });
  const within = (limiter, key) => {
    if (!limiter(key)) throw new AuthError('Too many attempts. Wait 15 minutes and try again.', 429);
  };
  const needMailer = () => {
    if (!mailer) throw new AuthError('Email isn’t set up on the server yet', 503);
  };
  const noStore = (res) => res.set('Cache-Control', 'no-store');

  router.post('/auth/forgot', json, async (req, res) => {
    needMailer();
    const email = readEmail(req.body?.email);
    within(tryLimit, `forgot ${req.ip}`);
    within(sendLimit, `forgot ${email}`);
    const started = Date.now();
    const { rows } = await db.query('SELECT id, name, email FROM users WHERE email = $1', [email]);
    if (rows[0]) {
      try {
        await sendCode(db, mailer, rows[0], 'reset');
      } catch (err) {
        logError('Could not send a reset code:', err.message);
      }
    }
    // The same answer, after about the same time, whether or not the email has an account.
    await sleep(Math.max(0, minMs - (Date.now() - started)));
    noStore(res).sendStatus(204);
  });

  router.post('/auth/reset', json, async (req, res) => {
    const email = readEmail(req.body?.email);
    const password = readPassword(req.body?.password);
    within(tryLimit, `reset ${req.ip}`);
    within(tryLimit, `reset ${email}`);
    const { rows } = await db.query('SELECT id FROM users WHERE email = $1', [email]);
    const user = rows[0];
    if (!user || !(await useCode(db, user.id, 'reset', req.body?.code))) {
      throw new AuthError('That code is wrong or has expired', 400);
    }
    // Having the code proves the address is theirs. Every older session ends, in case someone else had the password.
    await db.query('UPDATE users SET password_hash = $2, email_verified = true WHERE id = $1', [user.id, await hashPassword(password)]);
    await db.query('DELETE FROM sessions WHERE user_id = $1', [user.id]);
    await db.query('DELETE FROM email_codes WHERE user_id = $1', [user.id]);
    noStore(res).sendStatus(204);
  });

  async function sessionUser(req) {
    const user = await findSessionUser(db, bearerToken(req));
    if (!user) throw new AuthError('Please log in again', 401);
    return user;
  }

  router.post('/auth/verify/send', async (req, res) => {
    needMailer();
    const user = await sessionUser(req);
    if (!user.emailVerified) {
      within(sendLimit, `verify ${user.id}`);
      try {
        await sendCode(db, mailer, user, 'verify');
      } catch (err) {
        logError('Could not send a confirmation code:', err.message);
        throw new AuthError('We couldn’t send the email. Try again later.', 502);
      }
    }
    noStore(res).sendStatus(204);
  });

  router.post('/auth/verify', json, async (req, res) => {
    const user = await sessionUser(req);
    within(tryLimit, `verify ${user.id}`);
    if (!user.emailVerified) {
      if (!(await useCode(db, user.id, 'verify', req.body?.code))) throw new AuthError('That code is wrong or has expired', 400);
      await db.query('UPDATE users SET email_verified = true WHERE id = $1', [user.id]);
    }
    noStore(res).json({ user: { id: user.id, name: user.name, email: user.email, phone: user.phone, emailVerified: true, hasPassword: user.hasPassword === true } });
  });

  return router;
}
