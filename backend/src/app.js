import express from 'express';
import { accountRoutes } from './account.js';
import { adminRoutes } from './admin.js';
import { AuthError, authRoutes } from './auth.js';
import { findRestaurant, fullCatalog, listRestaurants } from './catalog.js';
import { legalRoutes } from './legal.js';
import { orderRoutes } from './orders.js';
import { riderRoutes } from './rider.js';
import { recoveryRoutes } from './recovery.js';
import { OrderError } from './pricing.js';

// Browser builds of the app run on a random localhost port during development.
const LOCAL_ORIGIN = /^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/;

/** @param db anything with a pg-style `query(sql, params)` method. */
export function createApp(db, { logError = console.error, payhere = null, google = null, adminToken = null, adminLimiter, riderToken = null, riderLimiter, trustProxy = false, mailer = null, supportEmail = null } = {}) {
  const app = express();
  app.disable('x-powered-by');
  // Behind a hosting proxy the real caller is in X-Forwarded-For; without this every caller shares one address.
  if (trustProxy) app.set('trust proxy', 1);

  app.use((req, res, next) => {
    const { origin } = req.headers;
    if (origin && LOCAL_ORIGIN.test(origin)) {
      res.set('Access-Control-Allow-Origin', origin);
      res.vary('Origin');
      if (req.method === 'OPTIONS') {
        return res
          .set({ 'Access-Control-Allow-Methods': 'GET, POST, PUT, PATCH, DELETE', 'Access-Control-Allow-Headers': 'Content-Type, Authorization' })
          .sendStatus(204);
      }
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

  app.use(authRoutes(db, { google, mailer, logError }));
  app.use(recoveryRoutes(db, { mailer, logError }));
  app.use(legalRoutes({ supportEmail }));
  app.use(accountRoutes(db));
  app.use(orderRoutes(db, payhere));
  app.use(adminRoutes(db, { adminToken, limiter: adminLimiter }));
  app.use(riderRoutes(db, { riderToken, limiter: riderLimiter }));

  app.use((req, res) => res.status(404).json({ error: 'Not found' }));

  // Database details stay in the server log, never in the response.
  app.use((err, req, res, next) => {
    if (err instanceof OrderError || err instanceof AuthError) {
      return res.status(err.status).json({ error: err.message, ...(err.code && { code: err.code }) });
    }
    // Body parser errors, such as bad JSON or a body that is too large.
    if (err.status >= 400 && err.status < 500) return res.status(err.status).json({ error: 'The request could not be read' });
    logError(err);
    res.status(500).json({ error: 'Something went wrong' });
  });

  return app;
}
