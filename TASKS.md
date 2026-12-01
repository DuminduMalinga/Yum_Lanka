# YumLanka: move from mock data to live data

The app reads restaurants and menus from Neon (Postgres) through a Node/Express API. It never connects to the database directly.

## 1. Setup
- [x] Ignore `.env` files and `node_modules/`
- [x] Add this task list
- [x] Record the starting state: `flutter analyze` clean, 5 tests passing

## 2. Dataset: 25 districts
- [x] Research one restaurant per district, with `source_url` and a confidence level
- [x] Create sample menus with LKR prices, labelled as sample data
- [x] Write `assets/data/restaurants.json`
- [x] Keep category IDs separate from cuisine labels
- [x] Add `DATA_NOTES.md`

## 3. Database
- [x] Write `backend/db/schema.sql`
- [x] Generate `backend/db/seed.sql` from the JSON
- [x] Create the Neon project and load both files

## 4. API
- [x] `/health`, `/restaurants`, `/restaurants/:id`, `/catalog`
- [x] Error handling, `.env.example` and README
- [x] Endpoint tests

## 5. Flutter data layer
- [x] Add `http`
- [x] Model JSON parsing and location fields
- [x] Asset and API catalog repositories
- [x] `catalogProvider`

## 6. Connect the screens
- [x] Replace restaurant and dish mock data in screens and state
- [x] Loading, error, not-found and empty-menu states
- [x] Cart snapshot restore
- [x] Safe reorder
- [x] Update old sample IDs
- [x] District selector
- [x] Sample-data disclaimer

## 7. Verify
- [x] Analyze and tests pass
- [x] Database counts match the JSON
- [x] Web build works against the local API
- [x] Android emulator works against the local API

## Later
Real login, server-side orders, addresses, favorites and pricing, status polling, API hosting, release APK.

## 10. Small fixes
- [x] `Rs -0` on the web, "1 items" wording, and See all keeping the chosen category
- [x] The cart updates its prices, and drops dishes that are gone, when the menu changes
- [x] The scheduled delivery time is validated, saved and shown
- [x] A cancelled order isn't shown as delivered

## 9. Accounts
- [x] Sign-up, login, sessions and logout on the API
- [x] Hashed passwords and rate limiting
- [x] App login with the token in secure storage
- [x] Check sign-up, restart, logout and a wrong password on the emulator
- [x] Google sign-in code without Firebase (Android), with phone entry
- [x] Create the Google OAuth clients and turn Google sign-in on in the API
- [x] Sign in with a real Google account on the emulator
- [x] Saved addresses, favorites and order history per account on the server
- [x] Live delivery status: the server decides it, a kitchen page moves orders along, the app follows
- [ ] Real rider positions (the rider's route on the map is illustrative, placed from the status time)
- [x] Password reset and email confirmation with emailed codes (needs `RESEND_API_KEY` and `MAIL_FROM` to send)
- [ ] Send a real reset email once Resend is configured, and check it on a phone

## 8. Payments (PayHere sandbox)
- [x] Price and save orders on the server
- [x] Signed sandbox checkout and verified payment notifications
- [x] Remove card fields from the app; add a payment screen
- [x] Keep orders after restart
- [x] Check the flow on the emulator with a locally signed notification
- [x] API runs on Vercel (free), reachable at a subdomain of a domain we own
- [ ] Go live: give the API a domain whose root PayHere can match exactly (a subdomain is rejected), register it, set its merchant secret in the host's settings
- [ ] Pay with a sandbox test card and confirm PayHere notifies the server
