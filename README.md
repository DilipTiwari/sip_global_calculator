# SIP Global Calculator

Flutter starter app for a Play Store-ready SIP calculator with:

- SIP maturity calculation
- Annual step-up SIP
- World currency dropdown from exchange-rate API
- Exchange-rate caching
- Inflation adjustment ON/OFF
- Manual inflation rate
- Latest available country inflation via World Bank API
- Firebase email/password signup and login
- 5 free guest calculations, then login required
- Unlimited calculations after login
- Firestore user profile and saved calculation storage
- In-app account deletion entry point

## Important data-source notes

1. Currency rates use `https://open.er-api.com/v6/latest/USD` by default. The open endpoint updates once daily and requires attribution. For a production Play Store app with stricter reliability or more frequent updates, replace it with a paid/pro exchange-rate API.
2. Inflation data is fetched from the World Bank indicator `FP.CPI.TOTL.ZG`. This is latest available official annual data, not live real-time inflation.
3. The app is a calculator and educational tool. Do not market it as investment advice.

## How the 5 free attempts work

- Guest attempts are stored locally with `shared_preferences`.
- Every successful calculation while logged out increments the counter.
- Once the counter reaches 5, the user is redirected to login/signup.
- Once logged in, attempts are unlimited.
- Logged-in calculations are saved under: `users/{uid}/calculations/{calculationId}`.

## Setup steps

### 1. Install Flutter

Install Flutter SDK and Android Studio.

### 2. Generate missing platform folders

This source package contains Flutter code and config. To generate Android/iOS folders, run:

```bash
cd sip_global_calculator
flutter create .
flutter pub get
```

### 3. Firebase setup

Create a Firebase project, then enable:

- Authentication > Sign-in method > Email/Password
- Firestore Database

Then run:

```bash
dart pub global activate flutterfire_cli
firebase login
flutterfire configure
```

This will replace `lib/firebase_options.dart` with your real Firebase settings and create Android/iOS Firebase config.

### 4. Firestore rules

Copy `firestore/firestore.rules` into Firebase Console > Firestore > Rules.

### 5. Run locally

```bash
flutter run
```

### 6. Build Play Store Android App Bundle

```bash
flutter build appbundle --release
```

Output will be inside:

```text
build/app/outputs/bundle/release/app-release.aab
```

Upload this `.aab` to Google Play Console.

## Files to customize before publishing

- App name
- Package name / application ID
- App icon
- Privacy policy URL
- Support email
- Screenshots
- Play Store short and full description
- Data safety form answers
- Financial features declaration
- Account deletion web link

## Recommended package rename

Before publishing, use a unique package ID, for example:

```text
com.yourcompany.sipglobalcalculator
```

Do not publish with the default `com.example...` package.

## Privacy and compliance

Because the app has account creation, Google Play requires an in-app path to delete account and associated data. This starter includes Profile > Delete account and data. You should also provide a web link where users can request account deletion.
