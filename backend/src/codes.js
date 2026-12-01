// Six-digit codes sent by email, for confirming an address and for resetting a password.
// Only a hash is stored. A code works once, expires, and allows a few wrong tries.
import { randomInt, timingSafeEqual } from 'node:crypto';
import { sha256 } from './session.js';

export const CODE_MINUTES = 15;
const MAX_TRIES = 5;

const hashCode = (userId, purpose, code) => sha256(`${userId}:${purpose}:${code}`);

/** Makes a new code for this user and purpose, replacing any earlier one. */
export async function issueCode(db, userId, purpose) {
  const code = String(randomInt(0, 1_000_000)).padStart(6, '0');
  await db.query(
    `INSERT INTO email_codes (user_id, purpose, code_hash, expires_at, attempts)
     VALUES ($1, $2, $3, now() + make_interval(mins => $4), 0)
     ON CONFLICT (user_id, purpose)
     DO UPDATE SET code_hash = EXCLUDED.code_hash, expires_at = EXCLUDED.expires_at, attempts = 0`,
    [userId, purpose, hashCode(userId, purpose, code), CODE_MINUTES],
  );
  return code;
}

/** True once for the right, unexpired code. Every try is counted first, so parallel guesses can't beat the limit. */
export async function useCode(db, userId, purpose, code) {
  if (typeof code !== 'string' || !/^[0-9]{6}$/.test(code)) return false;
  const { rows } = await db.query(
    `UPDATE email_codes SET attempts = attempts + 1
     WHERE user_id = $1 AND purpose = $2 AND expires_at > now() AND attempts < $3
     RETURNING code_hash AS "codeHash"`,
    [userId, purpose, MAX_TRIES],
  );
  if (!rows[0]) return false;
  const stored = Buffer.from(rows[0].codeHash);
  const given = Buffer.from(hashCode(userId, purpose, code));
  const right = stored.length === given.length && timingSafeEqual(stored, given);
  if (right) await db.query('DELETE FROM email_codes WHERE user_id = $1 AND purpose = $2', [userId, purpose]);
  return right;
}

const HTML = { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' };
const escapeHtml = (text) => text.replace(/[&<>"']/g, (c) => HTML[c]);

const WORDING = {
  verify: { subject: 'Confirm your YumLanka email', line: 'Use this code to confirm your email address' },
  reset: { subject: 'Reset your YumLanka password', line: 'Use this code to choose a new password' },
};

/** The email for a code. The name comes from the user, so it is escaped in the HTML. */
export function codeEmail(name, code, purpose) {
  const { subject, line } = WORDING[purpose];
  const text = `Hi ${name},\n\n${line}: ${code}\n\nIt works once and expires in ${CODE_MINUTES} minutes. If you didn't ask for this, ignore this email.\n\nYumLanka`;
  const html =
    `<p>Hi ${escapeHtml(name)},</p><p>${line}:</p>` +
    `<p style="font-size:28px;letter-spacing:6px;font-weight:bold">${code}</p>` +
    `<p>It works once and expires in ${CODE_MINUTES} minutes. If you didn't ask for this, ignore this email.</p><p>YumLanka</p>`;
  return { subject, text, html };
}

/** Makes a code and emails it. */
export async function sendCode(db, mailer, user, purpose) {
  const code = await issueCode(db, user.id, purpose);
  await mailer({ to: user.email, ...codeEmail(user.name, code, purpose) });
}
