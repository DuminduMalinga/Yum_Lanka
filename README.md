# Yum_Lanka
Official Sri Lankan Food Delivery App

A Flutter food delivery app covering restaurants in all 25 districts of Sri Lanka.

> **Sample data.** Restaurant names come from public web listings. Menus, prices, ratings, fees and delivery times are invented for demonstration. See [DATA_NOTES.md](DATA_NOTES.md).

## Run the app

With the bundled sample data (no server needed):

```
flutter pub get
flutter run
```

With live data from the API (set it up first, see [backend/README.md](backend/README.md)):

```
flutter run -d chrome --dart-define=API_URL=http://127.0.0.1:3000
```

If the API can't be reached, the app shows an error with a Retry button. It doesn't switch to the sample data.

## How the data flows

```
Flutter app  →  Node/Express API (backend/)  →  Neon Postgres
```

`lib/data/catalog_repository.dart` has one source for the bundled file and one for the API. The screens use `catalogProvider` and don't know which is in use.

## Tests

```
flutter analyze
flutter test
cd backend && npm test
```

## Not built yet

Login, payments and order tracking are simulated. Orders reset when the app restarts, and prices and promo codes are calculated in the app. See [TASKS.md](TASKS.md).
