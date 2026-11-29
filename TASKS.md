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
- [ ] Write `backend/db/schema.sql`
- [ ] Generate `backend/db/seed.sql` from the JSON
- [ ] Create the Neon project and load both files

## 4. API
- [ ] `/health`, `/restaurants`, `/restaurants/:id`, `/catalog`
- [ ] Error handling, `.env.example` and README
- [ ] Endpoint tests

## 5. Flutter data layer
- [ ] Add `http`
- [ ] Model JSON parsing and location fields
- [ ] Asset and API catalog repositories
- [ ] `catalogProvider`

## 6. Connect the screens
- [ ] Replace restaurant and dish mock data in screens and state
- [ ] Loading, error, not-found and empty-menu states
- [ ] Cart snapshot restore
- [ ] Safe reorder
- [ ] Update old sample IDs
- [ ] District selector
- [ ] Sample-data disclaimer

## 7. Verify
- [ ] Analyze and tests pass
- [ ] Database counts match the JSON
- [ ] Web build works against the local API

## Later
Real login, server-side orders, addresses, favorites and pricing, status polling, API hosting, release APK.
