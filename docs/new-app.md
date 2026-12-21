# Adding a broker-house app

Step-by-step guide for a developer adding a new broker house (example:
Fakhrul Securities). Run every command from the workspace root.

## 0. Collect from the company first

| Item | Used in |
|---|---|
| App name and registered company name | steps 2, 5 |
| Android package id and iOS bundle id (e.g. `com.fakhrulsecurities.app`) | step 2 |
| UAT and production server URLs | step 3 |
| Logo (light/dark), splash (light/dark), two onboarding images, brand colors | steps 3, 4 |
| App icon, 1024×1024 PNG | step 6 |
| Phone, WhatsApp, email, website, office address | step 5 |
| Access to their Firebase project, Apple Developer team, Play Console | steps 6, 7, 9 |

## 1. Prepare the workspace

```sh
git pull
make setup
```

## 2. Create the app

```sh
rm -rf apps/app_fakhrul        # only for Fakhrul: remove the old starter app
make new-app ID=fakhrul NAME="Fakhrul Securities" \
  ANDROID_ID=com.fisbd.app IOS_ID=com.fakhrulsecurities.app
```

This copies Benemoy's app and sets the new name, Android package id, iOS
bundle id and `MainActivity` package everywhere. It never copies Benemoy's
env files, Firebase files or signing keys. It ends by printing the checklist
that the steps below follow.

## 3. Server URLs and brand settings: `apps/fakhrul/env/`

```sh
cp apps/fakhrul/env/example.json apps/fakhrul/env/uat.json
cp apps/fakhrul/env/example.json apps/fakhrul/env/prod.json
```

- `uat.json`: UAT server URLs.
- `prod.json`: production server URLs and `"OMS_ENV": "prod"`.
- Keep `OMS_HOUSE_NAME`, colors and locale identical in both files.
- Both files are git-ignored automatically. Never put passwords or keys in
  them; their values are compiled into the app.
- API URLs must be `https://` and socket URLs `wss://` (the app refuses to
  start otherwise, and `make validate` fails).

### TLS pinning (`OMS_TLS_PINNING`, `OMS_TLS_PINNED_CAS`)

`"off"` (default) uses the phone's normal trust store. `"enforce"` trusts only
the root CAs in `OMS_TLS_PINNED_CAS` (`isrg` = Let's Encrypt, `gts` = Google
Trust Services; default `isrg,gts`) for every REST call and socket, so a
user-installed or wrongly issued certificate cannot read or change orders.

Turn it on per house and per environment, UAT first:

1. `make check-pins APP=fakhrul`: every host must say `OK`. A `FAIL` means
   that server's CA is not in the list; a `SKIP` means the host could not be
   checked (no DNS, expired certificate). Do not enforce with either.
2. Set `"OMS_TLS_PINNING": "enforce"` in `uat.json`, run the app, check login,
   market, order placement, portfolio and the CSE switch.
3. Then `prod.json`. Run `make check-pins` again before every release, and
   ask the server team to tell you before they move a server to another CA.

The pinned roots live in `packages/core/broker_config/lib/src/tls_pinning.dart`
(Dart, so a change ships with a Shorebird patch). Flutter ignores Android
`network_security_config` pin-sets and iOS `NSPinnedDomains`: do not pin there.

## 4. Brand images: `apps/fakhrul/assets/brand/`

Replace these seven files, keeping exactly these names (they start out as
Benemoy's images):

```text
logo_light.svg     logo_dark.svg
splash_light.svg   splash_dark.svg
onboarding_first.png   onboarding_second.png
app_icon.png       (square PNG, e.g. the launcher icon: printed on PDF reports)
```

Use `apps/benemoy/assets/brand/` as the size reference.

## 5. Company details: `apps/fakhrul/lib/src/house_profile.dart`

Fill in every `TODO`: legal name, phone, WhatsApp, email, website, office
address. `appStoreId` and `appStoreShareUrl` exist only after the App Store
listing is created; until then the `TODO` only produces a warning.

**Stock exchanges** (`exchangeMode`), set by `EXCHANGE=` in `make new-app`:

| House trades on | `make new-app …` | `house_profile.dart` |
|---|---|---|
| DSE only (default) | `EXCHANGE=dse` or nothing | `exchangeMode: ExchangeMode.dseOnly` |
| CSE only | `EXCHANGE=cse` | `exchangeMode: ExchangeMode.cseOnly` |
| DSE and CSE | `EXCHANGE=both` | `exchangeMode: ExchangeMode.dseAndCse` |

Change it later by editing that one line. Shared code reads it through
`AppConfig.hasDse` / `hasCse` / `hasBothExchanges` (UI does not use it yet; see
`.claude/tasks/plans/2026-10-18-exchange-ui-architecture.md`).

## 6. Firebase and app icon

```sh
cd apps/fakhrul && flutterfire configure && cd ../..
```

- Choose the house's Firebase project and both Android and iOS. This writes
  `lib/firebase_options.dart`, `android/app/google-services.json` and
  `ios/Runner/GoogleService-Info.plist`.
- For iOS push notifications, upload the house's Apple APNs key in the
  Firebase console.
- Open **Crashlytics** in the house's Firebase console once. The app already
  reports uncaught errors from release builds (`lib/src/run.dart`).
- App icon:
  - Android: replace `android/app/src/main/res/mipmap-*/` (Android Studio →
    Image Asset generates all sizes).
  - iOS: replace `ios/Runner/Assets.xcassets/AppIcon.appiconset/`.

## 7. Signing

- **Android:** create a new keystore and put `key.properties` plus the `.jks`
  in `apps/fakhrul/android/` (same format as Benemoy). Both are git-ignored.
  **Back up the keystore**: without it the app can never be updated on the
  Play Store.
- **iOS:** open `apps/fakhrul/ios/Runner.xcworkspace` in Xcode → Signing &
  Capabilities. It starts with Benemoy's team (`VGW88Y8A73`); change it if
  the house publishes under its own Apple account.

## 8. Validate and run

```sh
make validate                       # lists anything still missing; fix all
make run APP=fakhrul                # test on UAT
make run APP=fakhrul ENV=prod       # one check against production
```

Test login, splash, onboarding, the contact page and notifications.

If the house should not have a screen, remove its route from
`apps/fakhrul/lib/src/routing/app_pages.dart`. Shared code stays untouched.

## 9. Release and commit

```sh
make appbundle APP=fakhrul          # Play Store
make ipa APP=fakhrul                # App Store
git add apps/fakhrul .vscode/launch.json
git commit -m "Add Fakhrul Securities app"
```

To build the new app in CI, add it to the build job in
`.github/workflows/ci.yml` and create a `FAKHRUL_UAT_PROFILE_JSON` repository
secret.

`make validate` can be run at any point. It reports missing env files,
images, Firebase files, open `TODO`s and app ids that clash with another app.
