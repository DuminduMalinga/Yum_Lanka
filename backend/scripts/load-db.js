// Applies db/schema.sql and db/seed.sql to the database in DATABASE_URL.
import { readFileSync } from 'node:fs';
import pg from 'pg';

if (!process.env.DATABASE_URL) {
  console.error('DATABASE_URL is not set. Copy .env.example to .env and fill it in.');
  process.exit(1);
}

const sql = (name) => readFileSync(new URL(`../db/${name}`, import.meta.url), 'utf8');
const client = new pg.Client({ connectionString: process.env.DATABASE_URL });
await client.connect();
try {
  await client.query(sql('schema.sql'));
  await client.query(sql('seed.sql'));
  const { rows } = await client.query(`SELECT
    (SELECT count(*)::int FROM restaurants) AS restaurants,
    (SELECT count(DISTINCT district)::int FROM restaurants) AS districts,
    (SELECT count(*)::int FROM menu_items) AS menu_items`);
  console.log(rows[0]);
} finally {
  await client.end();
}
