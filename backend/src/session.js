// Looks up who a session token belongs to. Shared by every route that needs a signed-in user.
import { createHash } from 'node:crypto';

export const sha256 = (text) => createHash('sha256').update(text).digest('hex');

export const bearerToken = (req) => req.get('authorization')?.match(/^Bearer (\S+)$/)?.[1];

/** The signed-in user, or null. */
export async function findSessionUser(db, token) {
  if (!token) return null;
  const { rows } = await db.query(
    `SELECT u.id, u.name, u.email, u.phone, u.email_verified AS "emailVerified", (u.password_hash IS NOT NULL) AS "hasPassword" FROM sessions s JOIN users u ON u.id = s.user_id
     WHERE s.token_hash = $1 AND s.expires_at > now()`,
    [sha256(token)],
  );
  return rows[0] ?? null;
}
