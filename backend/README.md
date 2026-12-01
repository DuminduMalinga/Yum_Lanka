# YumLanka API

Node + Express in front of Neon Postgres. The Flutter app talks only to this API, so the database connection string never ships inside the app.

## Run

```
cp .env.example .env      # paste your Neon connection string
npm install
npm run db:load           # creates the tables and REPLACES the catalog with db/seed.sql
npm start                 # http://127.0.0.1:3000
npm test                  # runs without a database
```

## Endpoints

| Method | Path | Returns |
|---|---|---|
| GET | `/health` | `{ "status": "ok" }` once the database answers |
| GET | `/catalog` | Every restaurant with its menu (used by the app) |
| GET | `/restaurants?district=Kandy` | Restaurants without menus; `district` is optional |
| GET | `/restaurants/:id` | One restaurant with its menu, or 404 |
| POST | `/auth/signup` | `{ name, email, phone, password }` → `{ token, user }` |
| POST | `/auth/login` | `{ email, password }` → `{ token, user }` |
| POST | `/auth/google` | `{ idToken }` → `{ token, user }` ([setup](../GOOGLE_SIGNIN_SETUP.md)) |
| PATCH | `/auth/me` | `{ phone }` → `{ user }` |
| GET | `/auth/me` | The user for `Authorization: Bearer <token>` |
| POST | `/auth/logout` | Ends that session |
| POST | `/auth/forgot` | `{ email }` → 204 always; emails a 6-digit reset code if the account exists |
| POST | `/auth/reset` | `{ email, code, password }` → 204; sets the password and ends every session |
| POST | `/auth/verify/send` | Emails the signed-in user a confirmation code (204) |
| POST | `/auth/verify` | `{ code }` → `{ user }` with `emailVerified: true` |
| POST | `/orders` | Prices and saves an order |
| GET | `/orders/:id` | One order, for its account or the holder of its order token |
| POST | `/orders/:id/pay-link` | A new payment link; the old one stops working |
| GET | `/me/orders` | The account's latest 50 orders |
| GET, POST | `/me/addresses` | List or add addresses (a new one becomes the default) |
| PUT, DELETE | `/me/addresses/:id` | Edit or delete one |
| PUT | `/me/addresses/:id/default` | Choose the delivery address |
| GET | `/me/favorites` | Saved restaurant ids |
| PUT, DELETE | `/me/favorites/:restaurantId` | Save or remove one |

`POST /orders` also takes `scheduledFor` (an ISO time between 15 minutes and 24 hours ahead). A cart that is out of date is refused with HTTP 409 and `"code": "cart_outdated"`.

The `/me` routes need `Authorization: Bearer <session token>`. Send it with `POST /orders` too, so the order joins the account's history.

## Email codes

Sign-up, "Forgot password" and "Confirm your email" use six-digit codes sent through [Resend](https://resend.com). Set both `RESEND_API_KEY` and `MAIL_FROM` (for example `YumLanka <no-reply@mail.yourdomain.com>`, on a domain you have verified in Resend). Until both are set, the reset and confirm routes answer 503 and sign-up still works. A code works once, expires after 15 minutes, and is burnt after 5 wrong tries. Only a hash of it is stored. Codes are limited to 3 emails per address per 15 minutes, and "forgot" answers the same, after the same delay, for unknown addresses. Resetting a password also marks the email confirmed and signs the account out everywhere. Google accounts are confirmed already.

## Kitchen page

Orders only move along when the kitchen says so. Set `ADMIN_TOKEN` in `.env` to a random string of at least 24 characters, restart, and open `http://127.0.0.1:3000/admin`. Paste the token once (it stays in that browser tab only). The page lists active orders and moves each one: placed → preparing → on the way → delivered, or cancelled. An online order cannot be cooked until it is paid. Without a token the page and its routes are off. Wrong tokens are rate limited.

| Method | Path | Does |
|---|---|---|
| GET | `/admin/api/orders` | `{ active, recent }`, with customer details |
| POST | `/admin/api/orders/:id/status` | `{ status, from }`; refused with 409 if the order has moved since `from` |

The app polls the order every few seconds, so a change shows up quickly. Without `API_URL` the app still simulates delivery on the device.

Run `npm run db:tables` to create any missing tables without touching existing data. For payment routes see [PAYHERE_SETUP.md](../PAYHERE_SETUP.md).

Passwords are hashed with scrypt. Sessions last 30 days and only a hash of each token is stored. Login and sign-up attempts are limited in memory, which works for a single server. Behind a hosting proxy, set Express's `trust proxy` so the limit sees real addresses.

It listens on `127.0.0.1` by default and allows browser requests only from localhost.

Restaurant names come from public listings. Menus and prices are invented sample data (see [DATA_NOTES.md](../DATA_NOTES.md)).

## Hosting on Vercel

The API also runs as a Vercel function (`api/index.js`, with `vercel.json` sending every path to it). Create a Vercel project from this repo with **Root Directory** `backend`, and set the same variables as `.env` in the project settings (`DATABASE_URL`, `GOOGLE_CLIENT_ID`, `ADMIN_TOKEN`, `PAYHERE_MERCHANT_ID`, `PAYHERE_MERCHANT_SECRET`, `PUBLIC_URL`, `TRUST_PROXY=1`). Rate limits are kept in memory per function instance, so they are weaker there than on one long-running server.
