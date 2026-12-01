# Google sign-in setup (no Firebase)

## How it works

1. The app opens Android's Google account picker (`google_sign_in` package).
2. Google gives the app an **ID token** issued for your Web client ID.
3. The app sends it to `POST /auth/google`.
4. Your API checks the token's signature, issuer, expiry and audience with `google-auth-library`, then starts the same kind of session as email login.
5. Google doesn't share a phone number, so the app asks for one. Checkout asks again if it was skipped.

The app never decides who you are; only the server does. No client secret is needed.

## Create the OAuth clients

In [Google Cloud Console](https://console.cloud.google.com/), create or pick a project. The menu names below may differ slightly; look for **Google Auth Platform** or **APIs & Services**.

1. **Consent screen:** enter the app name and your support email. Choose **External**. While it's in **Testing**, add your Google account under **Test users**.
2. **Web client:** create an OAuth client of type **Web application**. No redirect URIs are needed. Copy its client ID.
3. **Android client:** create an OAuth client of type **Android** with:
   - Package name: `com.example.yum_lanka`
   - SHA-1: your debug certificate fingerprint. Get it with:
     ```
     cd android
     ./gradlew :app:signingReport
     ```
     Use the `SHA1` line under `Variant: debug`.

You don't put the Android client ID anywhere in the code. It only tells Google which app may ask.

A release build is signed with a different key, so it needs its own Android client. If you change the package name, create new Android clients.

## Configure

Both places take the **Web** client ID. It isn't a secret.

`backend/.env`:
```
GOOGLE_CLIENT_ID=1234567890-example.apps.googleusercontent.com
```

Then:
```
npm --prefix backend run db:tables
npm --prefix backend start
```
The server should print `Google sign-in: on`.

Run the app with the same ID:
```
flutter run -d emulator-5554 --dart-define=API_URL=http://10.0.2.2:3000 --dart-define=GOOGLE_CLIENT_ID=1234567890-example.apps.googleusercontent.com
```

The emulator needs a Google Play system image with a Google account added in its settings.

## Accounts with the same email

Email sign-up doesn't verify addresses yet, so someone could register another person's address first. When Google proves ownership of a Gmail or Google Workspace address that already has a password account, the server:

- links Google to that account,
- **removes the old password** and ends all its sessions,
- clears the phone number.

That account then signs in with Google. For other addresses, where Google isn't the email provider, the server doesn't link them and asks the user to log in with the password.

## Troubleshooting

| Problem | Check |
|---|---|
| "Google sign-in isn't set up in this build" | The app was started without `GOOGLE_CLIENT_ID`, or it isn't running on Android |
| "…isn't set up on the server yet" | `GOOGLE_CLIENT_ID` is in `backend/.env` and the API was restarted |
| "Google sign-in was cancelled" right after picking an account | Android reports some setup mistakes this way: check the package name, the SHA-1, and that you passed the **Web** client ID |
| "Google sign-in failed" from the server | The app and server must use the same Web client ID |
| Access blocked | Add your account as a test user on the consent screen |

## Not covered

Only **Android** is set up. Web needs Google's own sign-in button, and iOS needs extra project settings.

References: [google_sign_in](https://pub.dev/packages/google_sign_in), [verifying ID tokens on a server](https://developers.google.com/identity/sign-in/web/backend-auth).
