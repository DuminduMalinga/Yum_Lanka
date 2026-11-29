import express from 'express';
import { findRestaurant, fullCatalog, listRestaurants } from './catalog.js';

// Browser builds of the app run on a random localhost port during development.
const LOCAL_ORIGIN = /^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/;

/** @param db anything with a pg-style `query(sql, params)` method. */
export function createApp(db, { logError = console.error } = {}) {
  const app = express();
  app.disable('x-powered-by');

  app.use((req, res, next) => {
    const { origin } = req.headers;
    if (origin && LOCAL_ORIGIN.test(origin)) {
      res.set('Access-Control-Allow-Origin', origin);
      res.vary('Origin');
    }
    next();
  });

  app.get('/health', async (req, res) => {
    await db.query('SELECT 1');
    res.json({ status: 'ok' });
  });

  app.get('/catalog', async (req, res) => {
    res.json({ restaurants: await fullCatalog(db) });
  });

  app.get('/restaurants', async (req, res) => {
    const { district } = req.query;
    if (district !== undefined && typeof district !== 'string') {
      return res.status(400).json({ error: 'district must be a single value' });
    }
    res.json({ restaurants: await listRestaurants(db, { district }) });
  });

  app.get('/restaurants/:id', async (req, res) => {
    const restaurant = await findRestaurant(db, req.params.id);
    if (!restaurant) return res.status(404).json({ error: 'Restaurant not found' });
    res.json(restaurant);
  });

  app.use((req, res) => res.status(404).json({ error: 'Not found' }));

  // Database details stay in the server log, never in the response.
  app.use((err, req, res, next) => {
    logError(err);
    res.status(500).json({ error: 'Something went wrong' });
  });

  return app;
}
