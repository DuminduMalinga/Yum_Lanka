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

### Settings (`backend/.env`, never committed)

| Setting | Needed for |
|---|---|
| `DATABASE_URL` | Everything. Your Neon connection string. |
| `GOOGLE_CLIENT_ID` | Google sign-in (the **Web** client id; not a secret) |
| `ADMIN_TOKEN` | The kitchen page. At least 24 random characters. |
| `RIDER_TOKEN` | The rider page, for live position on the tracking map. At least 24 random characters, different from `ADMIN_TOKEN`. |
| `RESEND_API_KEY`, `MAIL_FROM` | Emailed codes. Both must be set. |
| `PAYHERE_MERCHANT_ID`, `PAYHERE_MERCHANT_SECRET`, `PUBLIC_URL` | Online payment. All three must be set. |
| `SUPPORT_EMAIL` | Optional. Shown on the Terms and Privacy pages as the contact address |
| `HOST`, `TRUST_PROXY=1` | Only behind a hosting proxy |

The server prints which features are on when it starts. It listens on `127.0.0.1` and allows browser requests only from localhost by default.

### Endpoints

| Method | Path | Does |
|---|---|---|
| GET | `/health` | `{ "status": "ok" }` once the database answers |
| GET | `/catalog` | Every restaurant with its menu (used by the app) |
| GET | `/restaurants`, `/restaurants/:id` | Restaurants (optional `?district=`), or one with its menu |
| POST | `/auth/signup`, `/auth/login` | `{ token, user }` |
| POST | `/auth/google` | `{ idToken }` gives `{ token, user }` |
| GET, PATCH | `/auth/me` | The signed-in user; update the phone number |
| POST | `/auth/logout` | Ends that session |
| POST | `/auth/forgot` | `{ email }` gives 204 always; emails a reset code if the account exists |
| POST | `/auth/reset` | `{ email, code, password }` gives 204; sets the password and ends every session |
| POST | `/auth/verify/send`, `/auth/verify` | Email a confirmation code, then confirm with `{ code }` |
| POST | `/orders` | Prices and saves an order (`scheduledFor` is optional) |
| GET | `/orders/:id` | One order, for its account or the holder of its order token |
| POST | `/orders/:id/pay-link` | A new payment link; the old one stops working |
| POST | `/orders/:id/cancel` | Cancels an order the kitchen hasn't started on (409 `started`, or `paid` for a paid online order) |
| GET | `/me/orders` | The account's latest 50 orders |
| GET, POST | `/me/addresses` | List or add addresses; PUT/DELETE `/me/addresses/:id`; PUT `/me/addresses/:id/default` |
| GET | `/me/favorites` | Saved restaurant ids; PUT/DELETE `/me/favorites/:restaurantId` |
| DELETE | `/me` | Deletes the account (`{ password }` if it has one) and erases personal details from its orders |
| GET | `/terms`, `/privacy` | The public Terms of use and Privacy policy pages |
| GET, POST | `/admin`, `/admin/api/...` | The kitchen page (needs `ADMIN_TOKEN`) |
| GET, POST | `/rider`, `/rider/api/...` | The rider page: orders on the way, and `POST /rider/api/orders/:id/location` `{ lat, lng }` (needs `RIDER_TOKEN`) |

`/me` routes need `Authorization: Bearer <session token>`. Send it with `POST /orders` too, so the order joins the account's history. A cart that is out of date is refused with HTTP 409 and `"code": "cart_outdated"`. A cart below the kitchen's minimum order is refused with 400 `below_minimum`, and a delivery address outside the kitchen's district with 400 `out_of_area` (a kitchen delivers within its own district; the app has people pick the district).

Passwords are hashed with scrypt. Sessions last 30 days and only a hash of each token is stored. Login, sign-up and code attempts are limited in memory, which suits a single server.

## Accounts

**Google sign-in** (Android, without Firebase). The app opens Android's account picker and gets an ID token for your Web client; the API checks its signature, issuer, expiry and audience, then starts the same kind of session as email login. No client secret is needed.

1. In [Google Cloud Console](https://console.cloud.google.com/), set up the consent screen (External; add yourself as a test user while in Testing).
2. Create an OAuth client of type **Web application** (no redirect URIs) and copy its client ID.
3. Create an OAuth client of type **Android** with package `com.example.yum_lanka` and your debug SHA-1 (`cd android && ./gradlew :app:signingReport`, line `SHA1` under `Variant: debug`). A release build needs its own Android client.
4. Put the Web client ID in `backend/.env` as `GOOGLE_CLIENT_ID`, restart the API (it prints `Google sign-in: on`), and put the same ID as the default of `googleClientId` in `lib/state/auth_state.dart` (it is already set to this project's ID; the ID isn't a secret). `--dart-define=GOOGLE_CLIENT_ID=<id>` overrides it for one run. The Android build also needs an Android OAuth client with the app's package name and signing key's SHA-1 in Google Cloud, and the emulator needs a Google Play image with a Google account.

When Google proves ownership of a Gmail or Workspace address that already has an unconfirmed password account, the server links Google to it, **removes the old password**, ends its sessions and clears the phone number. For other addresses it doesn't link, and asks the user to log in with the password. Only Android is set up; web and iOS need more work.

**Emailed codes.** Sign-up, "Forgot password" and "Confirm your email" use six-digit codes sent through [Resend](https://resend.com). Set `RESEND_API_KEY` and `MAIL_FROM` (for example `YumLanka <no-reply@mail.yourdomain.com>`, on a domain verified in Resend). Until both are set, reset and confirm answer 503 and sign-up still works. A code works once, expires after 15 minutes and is burnt after 5 wrong tries; only a hash is stored. At most 3 emails per address per 15 minutes, and "forgot" answers the same, after the same delay, for unknown addresses. Resetting a password also confirms the email and signs the account out everywhere. Google accounts count as confirmed.

## Online payment (PayHere sandbox)

1. The app sends dish ids and quantities; the server prices the order and saves it as pending.
2. The app opens the server's `/pay/...` page, which sends a signed form to PayHere.
3. You type a PayHere test card on PayHere's page. The app and server never see card details.
4. PayHere calls `/payhere/notify`. The server checks the signature, currency and amount, then marks the order paid. Returning from PayHere proves nothing, so only this step can mark an order paid.
5. The app checks every few seconds and shows the order as placed.

To turn it on:

1. Give the API a public `https` address that **stays the same** (PayHere can't call `localhost`).
2. In your sandbox account (Integrations, Add Domain/App) register that domain and copy its **Merchant Secret** and your Merchant ID.
3. Set `PAYHERE_MERCHANT_ID`, `PAYHERE_MERCHANT_SECRET` and `PUBLIC_URL` (no trailing slash) in `backend/.env` and restart. The server prints `PayHere sandbox: on`.

> **Lessons learned.** PayHere only accepts a **root domain** (`example.com`) and checks that checkout requests come from exactly that host. A subdomain such as `api.example.com`, or a free tunnel address, is answered with "Unauthorized payment request" even with the right secret. Each registered domain also has its **own** merchant secret.

Sandbox test cards (any name, CVV and future expiry): success `4916217501611292`, insufficient funds `4024007194349121`, limit exceeded `4929119799365646`, do not honor `4929768900837248`, network error `4024007120869333`. An order can be read or paid by the account that placed it, or with the order token saved on that device. Reference: [PayHere Checkout API](https://support.payhere.lk/api-&-mobile-sdk/checkout-api).

## Live order tracking

Orders move placed, preparing, on the way, delivered (or cancelled), and only the kitchen moves them. Set `ADMIN_TOKEN` (24+ random characters), restart, and open `/admin`. Paste the token once (it stays in that browser tab). The page lists active orders and moves each one; an online order can't be cooked until it is paid, and cancelling a paid one warns about the refund. Wrong tokens are rate limited. The app polls every few seconds. The tracking map shows the kitchen, and "arriving in about N min" is an estimate counted from when the kitchen sent the order out. Live rider position is optional: set `RIDER_TOKEN` (24+ random characters, not the kitchen's), restart, and a rider opens `/rider` on their phone, pastes the token, and taps **Share my location** on the order they are delivering (the browser asks them first). The position is sent every 8 seconds, only the last point is kept (never a trail), it is shown only to that order's customer while it is on the way and is hidden if older than a minute, and it is erased when the kitchen marks the order delivered or cancelled. It works only while the page is open with the screen on; a rider app with background location is a separate, larger job. There is no distance-based ETA, because orders store only a text address, not a destination point. A customer can cancel in the app until the kitchen starts on an order. Without `API_URL` the app simulates delivery on the device.

## Hosting

The API also runs as a Vercel function (`backend/api/index.js`, with `backend/vercel.json`). Create a Vercel project from this repo with **Root Directory** `backend`, add the same settings as `.env` in the project's environment variables (plus `TRUST_PROXY=1`), and redeploy after changing them. Rate limits are kept in memory per function instance, so they are weaker there than on one long-running server. `render.yaml` describes the same API for Render. The live API is not public by design until launch.

## About the data

`assets/data/restaurants.json` holds one restaurant for each of the 25 districts. It is **sample data**.

| Field | Source |
|---|---|
| Name, area, address, phone | Web search result summaries (the pages weren't opened one by one); empty where nothing was found |
| `sourceUrl` | A page from the search results. Check it before relying on the entry. |
| Latitude and longitude | Approximate town-level points |
| Menus, descriptions, prices, ratings, fees, delivery times | **Invented** |

The picks are not a verified "best in district" ranking, and opening status wasn't checked. Confidence in each name and location: high for Colombo, Kandy, Galle and Anuradhapura; medium for Kalutara, Matale, Nuwara Eliya, Matara, Hambantota, Jaffna, Vavuniya, Ampara, Trincomalee, Kurunegala, Polonnaruwa and Badulla; **low** (replace with a place you know) for Gampaha, Kilinochchi, Mannar, Mullaitivu, Batticaloa, Puttalam, Monaragala, Ratnapura and Kegalle. Prices are whole rupees; `categories` are the app's category ids (`kottu`, `hoppers`, `biryani`, `burgers`, `pizza`, `desserts`, `drinks`).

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
