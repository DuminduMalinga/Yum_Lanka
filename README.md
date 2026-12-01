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

### Android emulator

Inside an emulator, `127.0.0.1` is the emulator itself. Use `10.0.2.2` to reach the API on your computer.
Start the API, then:

```
flutter emulators --launch Pixel_9_Pro
flutter run -d emulator-5554 --dart-define=API_URL=http://10.0.2.2:3000
```

Use your own emulator name and id (`flutter emulators`, `flutter devices`). No Android network settings
need changing. This setup is for the emulator only; a real phone can't use `10.0.2.2`.

If the API can't be reached, the app shows an error with a Retry button. It doesn't switch to the sample data.

## Online payment

Checkout offers cash on delivery, or online payment through the PayHere **sandbox** when the API is in use. Follow [PAYHERE_SETUP.md](PAYHERE_SETUP.md) to turn it on.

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

With the API, sign-up and login are real: passwords are stored hashed, and the session token is kept in the device's secure storage. Without it the app runs in demo mode with no accounts. Google sign-in (Android, without Firebase) is built; to turn it on, follow [GOOGLE_SIGNIN_SETUP.md](GOOGLE_SIGNIN_SETUP.md). Phone sign-in, password reset and email verification aren't built. A signed-in account's addresses, favorites and order history are saved on the server.

With the API, an order's status comes from the server and is moved along on the kitchen page (`/admin`, see [backend/README.md](backend/README.md)); the rider's route on the map is illustrative. Without the API, delivery is simulated. Payments use PayHere's sandbox only. With the API, orders are priced and saved on the server; without it they stay on the device. See [TASKS.md](TASKS.md).
