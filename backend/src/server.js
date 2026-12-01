import pg from 'pg';
import { createApp } from './app.js';
import { validAdminToken } from './admin.js';
import { googleVerifier } from './google.js';
import { payhereConfig } from './payhere.js';

const { DATABASE_URL, PORT = '3000', HOST = '127.0.0.1' } = process.env;
if (!DATABASE_URL) {
  console.error('DATABASE_URL is not set. Copy .env.example to .env and fill it in.');
  process.exit(1);
}

const pool = new pg.Pool({ connectionString: DATABASE_URL, max: 5, connectionTimeoutMillis: 15000 });
// Neon closes idle connections; without this handler that would crash the process.
pool.on('error', (err) => console.error('Idle database connection error:', err.message));

const payhere = payhereConfig(process.env);
const google = googleVerifier(process.env);
const adminToken = validAdminToken(process.env.ADMIN_TOKEN) ? process.env.ADMIN_TOKEN : null;
createApp(pool, { payhere, google, adminToken, trustProxy: process.env.TRUST_PROXY === '1' }).listen(Number(PORT), HOST, () => {
  console.log(`YumLanka API on http://${HOST}:${PORT}`);
  console.log(`Kitchen page: ${adminToken ? `on, at /admin` : 'off (set ADMIN_TOKEN, 24+ characters)'}`);
  console.log(`Google sign-in: ${google ? 'on' : 'off (see GOOGLE_SIGNIN_SETUP.md)'}`);
  console.log(payhere ? `PayHere sandbox: on, public URL ${payhere.publicUrl}` : 'PayHere sandbox: off (see .env.example)');
});
