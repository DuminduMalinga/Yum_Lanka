// Checks Google ID tokens sent by the app.
import { OAuth2Client } from 'google-auth-library';

/**
 * Returns a function that resolves to the token's claims, or null when Google sign-in isn't
 * configured. The library checks the signature, issuer, expiry and that the token was issued
 * for our client ID.
 */
export function googleVerifier(env, client = new OAuth2Client()) {
  const audience = env.GOOGLE_CLIENT_ID?.trim();
  if (!audience) return null;
  return async (idToken) => (await client.verifyIdToken({ idToken, audience })).getPayload();
}

/**
 * Whether Google is the authority for this address: a Gmail address, or a Google Workspace
 * account. For other addresses, "verified" may not mean the person still owns the mailbox.
 */
export const ownsEmail = (claims) =>
  claims.email_verified === true && (claims.email.toLowerCase().endsWith('@gmail.com') || Boolean(claims.hd));
