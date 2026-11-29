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
