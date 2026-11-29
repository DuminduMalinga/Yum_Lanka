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

The API is read-only and has no authentication yet. It listens on `127.0.0.1` by default and allows browser requests only from localhost.

Restaurant names come from public listings. Menus and prices are invented sample data (see [DATA_NOTES.md](../DATA_NOTES.md)).
