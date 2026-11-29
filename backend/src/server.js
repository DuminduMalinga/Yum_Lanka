import pg from 'pg';
import { createApp } from './app.js';

const { DATABASE_URL, PORT = '3000', HOST = '127.0.0.1' } = process.env;
if (!DATABASE_URL) {
  console.error('DATABASE_URL is not set. Copy .env.example to .env and fill it in.');
  process.exit(1);
}

const pool = new pg.Pool({ connectionString: DATABASE_URL, max: 5, connectionTimeoutMillis: 15000 });
// Neon closes idle connections; without this handler that would crash the process.
pool.on('error', (err) => console.error('Idle database connection error:', err.message));

createApp(pool).listen(Number(PORT), HOST, () => console.log(`YumLanka API on http://${HOST}:${PORT}`));
