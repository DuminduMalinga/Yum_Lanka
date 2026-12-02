import pg from 'pg';
import { createApp } from './app.js';
import { validAdminToken } from './admin.js';
import { resilient } from './db.js';
import { googleVerifier } from './google.js';
import { validSupportEmail } from './legal.js';
import { mailerConfig } from './mailer.js';
import { payhereConfig } from './payhere.js';

/** Builds the app from environment settings. Used by the server and by the Vercel function. */
export function bootApp(env, { poolSize = 5 } = {}) {
  if (!env.DATABASE_URL) throw new Error('DATABASE_URL is not set. Copy .env.example to .env and fill it in.');
  const pool = new pg.Pool({ connectionString: env.DATABASE_URL, max: poolSize, connectionTimeoutMillis: 15000 });
  // Neon closes idle connections; without this handler that would crash the process.
  pool.on('error', (err) => console.error('Idle database connection error:', err.message));
  const payhere = payhereConfig(env);
  const google = googleVerifier(env);
  const mailer = mailerConfig(env);
  const adminToken = validAdminToken(env.ADMIN_TOKEN) ? env.ADMIN_TOKEN : null;
  const riderToken = validAdminToken(env.RIDER_TOKEN) ? env.RIDER_TOKEN : null;
  const app = createApp(resilient(pool), { payhere, google, adminToken, riderToken, mailer, supportEmail: validSupportEmail(env.SUPPORT_EMAIL) ? env.SUPPORT_EMAIL : null, trustProxy: env.TRUST_PROXY === '1' });
  return { app, payhere, google, adminToken, riderToken, mailer };
}
