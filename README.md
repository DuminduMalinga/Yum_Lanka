# YumLanka

A Sri Lankan food delivery app built with Flutter. It covers restaurants in all 25 districts, with a Node/Express API and a Neon Postgres database behind it.

[![CI](https://github.com/DuminduMalinga/Yum_Lanka/actions/workflows/ci.yml/badge.svg)](https://github.com/DuminduMalinga/Yum_Lanka/actions/workflows/ci.yml)

> **Sample data.** Restaurant names come from public web listings. Menus, prices, ratings, fees and delivery times are invented for demonstration. See [About the data](#about-the-data).

<table>
<tr>
<td align="center"><img src="docs/screenshots/00-splash.webp" width="200" alt="Splash"><br><sub>Splash</sub></td>
<td align="center"><img src="docs/screenshots/01-home.webp" width="200" alt="Home"><br><sub>Home</sub></td>
<td align="center"><img src="docs/screenshots/02-menu.webp" width="200" alt="Restaurant menu"><br><sub>Restaurant menu</sub></td>
<td align="center"><img src="docs/screenshots/03-dish.webp" width="200" alt="Dish and size"><br><sub>Dish and size</sub></td>
</tr>
<tr>
<td align="center"><img src="docs/screenshots/04-cart.webp" width="200" alt="Cart"><br><sub>Cart</sub></td>
<td align="center"><img src="docs/screenshots/05-schedule.webp" width="200" alt="Schedule delivery"><br><sub>Schedule delivery</sub></td>
<td align="center"><img src="docs/screenshots/06-tracking.webp" width="200" alt="Order tracking"><br><sub>Order tracking</sub></td>
</tr>
</table>

Screenshots are from the Android emulator in demo mode.

## What it does

- Browse restaurants and menus from all 25 districts, search and filter by category.
- Cart and checkout with cash on delivery, or online payment through the PayHere **sandbox**. Delivery can be scheduled up to 24 hours ahead.
- Real accounts: email sign-up and login, Google sign-in (Android, no Firebase), password reset and email confirmation with emailed codes.
- Saved addresses, favorites and order history, kept per account on the server.
- Live order tracking: the **server** decides an order's status, a small kitchen page moves orders along, and the app follows.
- Server-side pricing: the app sends dish ids and quantities, never prices.
- Without a server the app runs in **demo mode** on bundled sample data, with delivery simulated on the device.

## How it fits together

```
Flutter app  ->  Node/Express API (backend/)  ->  Neon Postgres
                      |-> PayHere sandbox (payments)
                      |-> Resend (emailed codes)
                      '-> Google (ID token check)
```

The app talks only to the API, so no database connection string ships inside it. `lib/data/catalog_repository.dart` has one source for the bundled file and one for the API; screens don't know which is in use.

| Part | Technology |
|---|---|
| App | Flutter 3.50, Riverpod, go_router, flutter_secure_storage, google_sign_in |
| API | Node 24, Express 5, `pg`, `google-auth-library` |
| Database | Neon Postgres (schema in `backend/db/schema.sql`) |
| Checks | `node --test`, `flutter test`, GitHub Actions |

## Run it

With one device connected (an emulator or a phone), no device flag is needed.

**Demo mode** (no server; sample data, delivery is simulated on the device):

```
flutter pub get
flutter run
```

**With the API** (accounts, real orders, live tracking). Fill in `backend/.env` first (see "Set up the API"). In one terminal:

```
cd backend
npm install
npm run db:load
npm start
```

In a second terminal, from the project folder:

```
flutter run --dart-define=API_URL=http://10.0.2.2:3000
```

A plain `flutter run` never uses the API; `API_URL` is what points the app at it. `10.0.2.2` is how an Android emulator reaches your computer. A real phone can't use it: use your computer's Wi-Fi address, and start the API with `HOST=0.0.0.0`. In Chrome use `flutter run -d chrome --dart-define=API_URL=http://127.0.0.1:3000`. With more than one device connected, add `-d <device id>` (`flutter devices` lists them). If the API can't be reached, the app shows an error with a Retry button; it does not fall back to sample data.

## Set up the API

```
cd backend
cp .env.example .env      # then fill it in
npm install
npm run db:load           # creates the tables and REPLACES the catalog with db/seed.sql
npm start                 # http://127.0.0.1:3000
npm test                  # runs without a database
```

`npm run db:tables` creates any missing tables without touching existing data. After editing `assets/data/restaurants.json`, run `npm run seed:build` to regenerate `db/seed.sql`.

## Live order tracking

Orders move placed, preparing, on the way, delivered (or cancelled), and only the kitchen moves them. Set `ADMIN_TOKEN` (24+ random characters), restart, and open `/admin`. Paste the token once (it stays in that browser tab). The page lists active orders and moves each one; an online order can't be cooked until it is paid, and cancelling a paid one warns about the refund. Wrong tokens are rate limited. The app polls every few seconds. The tracking map shows the kitchen, and "arriving in about N min" is an estimate counted from when the kitchen sent the order out. Live rider position is optional: set `RIDER_TOKEN` (24+ random characters, not the kitchen's), restart, and a rider opens `/rider` on their phone, pastes the token, and taps **Share my location** on the order they are delivering (the browser asks them first). The position is sent every 8 seconds, only the last point is kept (never a trail), it is shown only to that order's customer while it is on the way and is hidden if older than a minute, and it is erased when the kitchen marks the order delivered or cancelled. It works only while the page is open with the screen on; a rider app with background location is a separate, larger job. There is no distance-based ETA, because orders store only a text address, not a destination point. A customer can cancel in the app until the kitchen starts on an order. Without `API_URL` the app simulates delivery on the device.

## Hosting

The API also runs as a Vercel function (`backend/api/index.js`, with `backend/vercel.json`). Create a Vercel project from this repo with **Root Directory** `backend`, add the same settings as `.env` in the project's environment variables (plus `TRUST_PROXY=1`), and redeploy after changing them. Rate limits are kept in memory per function instance, so they are weaker there than on one long-running server. `render.yaml` describes the same API for Render. The live API is not public by design until launch.

## About the data

`assets/data/restaurants.json` holds 100 restaurants, 4 in each of the 25 districts, with 12 dishes each. It is **sample data**. In each district the first kitchen is named after a public web listing (`confidence` high, medium or low). The other 75 are **made up** (`confidence: "fictional"`, no address, phone or `sourceUrl`); any likeness to a real business is a coincidence.

| Field | Source |
|---|---|
| Name, area, address, phone | Listed kitchens: web search result summaries (the pages weren't opened one by one); empty where nothing was found. Made-up kitchens: invented name, a real nearby town as the area, no address or phone |
| `sourceUrl` | A page from the search results. Check it before relying on the entry. |
| Latitude and longitude | Approximate town-level points |
| Menus, descriptions, prices, ratings, fees, delivery times | **Invented** |

The listed picks are not a verified "best in district" ranking, and opening status wasn't checked. Confidence in each name and location: high for Colombo, Kandy, Galle and Anuradhapura; medium for Kalutara, Matale, Nuwara Eliya, Matara, Hambantota, Jaffna, Vavuniya, Ampara, Trincomalee, Kurunegala, Polonnaruwa and Badulla; **low** (replace with a place you know) for Gampaha, Kilinochchi, Mannar, Mullaitivu, Batticaloa, Puttalam, Monaragala, Ratnapura and Kegalle. Prices are whole rupees; `categories` are the app's category ids (`kottu`, `hoppers`, `biryani`, `burgers`, `pizza`, `desserts`, `drinks`), set from the dishes each kitchen actually serves.

**Kitchen pictures.** Each kitchen's picture is `assets/images/restaurants/<id>.webp`. The 25 listed kitchens have one; until a made-up kitchen's file is added, the app shows a plain placeholder. To add one, save a square WebP (at least 1024 x 1024) under that name and restart the app; no code change is needed.

**Dish images.** The 54 dish pictures in `assets/images/dishes/` were generated with Google Gemini by the project owner (November 2026) and cropped to 800 x 800 WebP. They are illustrations, not photos of the listed restaurants' food. To replace one, save a square WebP or PNG (under about 150 KB, whole dish inside the middle 85%) under the same name, run `npm --prefix backend run images:apply`, restart the app, and `npm --prefix backend run db:load` to update the database (this replaces the catalog tables).

## Tests

```
flutter analyze
flutter test
cd backend && npm test
```

GitHub Actions runs all three on every push and pull request.

## Status and next steps

Done: the dataset, API and database, accounts (email, Google, reset, confirmation), saved addresses, favorites and history, server-priced orders, PayHere sandbox checkout with verified notifications, live tracking with a kitchen page, CI, and a Vercel deployment.

Still to do:
- **Go live:** a domain PayHere can match exactly, registered in PayHere with its own secret set on the host, then a sandbox card payment.
- Release preparation: a proper app ID instead of `com.example.yum_lanka`, an icon, and a signed APK for a real phone.
- Map tiles: the app uses OpenStreetMap's own server, which is for light use. Before launch set `--dart-define=MAP_TILE_URL=...` to a tile provider you have a key for.
- Real rider positions (needs a rider app), restaurant cover photos, and replacing the weakly-sourced restaurants.
- Review the Terms and Privacy text (`backend/src/legal.js`) before launch, and set `SUPPORT_EMAIL`.
- Phone sign-in, and Google sign-in on web and iOS.
