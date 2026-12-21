# OWASP Mobile Top 10 / MASVS audit — 2026-12-01

Scope: `packages/shared/oms_shared`, `packages/core/*`, `apps/{arena,benemoy,cssl,fakhrul,tkshares}` (env, android, ios, fastlane), `Makefile`, `.github/workflows`.
Method: static review of the client repo only. Backend controls could not be verified and are marked so.

## Executive summary

Overall posture: **5 / 10**. Secrets and backups are handled well, and the biometric key store is strong. The transport layer and release hardening are weak, and session tokens are stored in plaintext.

Top 5 risks:
1. **No TLS pinning, and iOS ATS is fully disabled** (`NSAllowsArbitraryLoads = true` in every app). On a hostile network, or a phone with a user-installed CA, the order socket, tokens and portfolio data can be intercepted or altered.
2. **Access and refresh JWTs stored in plaintext GetStorage** (a JSON file in the app sandbox). They can be read on rooted/jailbroken phones and in device backups or forensic dumps.
3. **JWT sent in the WebSocket URL query** (`?token=`) for the order, cash, position and order-summary sockets. Query strings end up in proxy, load-balancer and server access logs.
4. **Release logs leak order payloads, positions and the OTP.** `printWrapped()` is not gated by `kDebugMode`, and `debugPrint()` also prints in release builds.
5. **No Dart obfuscation, no screenshot protection and minimal RASP.** No `--obfuscate`, no `FLAG_SECURE` or iOS app-switcher cover, and only root/jailbreak detection (used just to disable biometrics).

## Detailed checklist

| # | Check | Status | Location | Finding | Fix |
|---|---|---|---|---|---|
| 1.1 | Hardcoded secrets | PASS | `.gitignore:20-30,45`; `apps/*/env/` | Only `example.json` is tracked. No keystores, `key.properties` or service-account JSON in git. `google-services.json` / `GoogleService-Info.plist` are tracked; they are public client ids, not secrets. | In Google Cloud, restrict the Firebase API keys to each app's package/bundle id plus SHA. |
| 1.2 | Build-time config injection | PASS | `Makefile:49-85`; `apps/*/fastlane/Fastfile:43-44`; `packages/core/broker_config` | Every build uses `--dart-define-from-file=env/<env>.json` per house. | None. These are endpoints, not secrets; never put real secrets in dart-defines (they can be extracted from the binary). |
| 1.3 | Tenant isolation | PARTIAL | `packages/core/broker_config/lib/src/broker_house_config.dart:112`; `onboarding/controllers/onboarding_controller.dart:38,46`; `onboarding/views/onboarding_view.dart:96`; `auth/views/login_view.dart:70` | Each app bundles only its own env, brand assets and Firebase files. But `OMS_HOUSE_ID` silently falls back to `benemoy`, the shared onboarding hardcodes "Benemoy", and the login view branches on the house id. | Make `OMS_HOUSE_ID` required (fail the build or start-up). Move "Benemoy" strings into the house profile. Replace the `houseId == "tkshares"` check with a house-profile flag. |
| 1.4 | Tokens in secure storage | **FAIL** | `data/services/storage_service.dart:5`; `home/controllers/home/account_mixin.dart:156-159`; `auth/controllers/token_controller.dart:92-96`; `data/api/interceptors/request_interceptor.dart:8-10` | Access and refresh JWTs, `userInfo` and the FCM token live in GetStorage (plaintext). The biometric keys, by contrast, are in Keystore/Keychain with per-use biometric auth (`biometric_key_store.dart:59-90`), which is good. | Move `token` and `refreshToken` to `flutter_secure_storage` (Keychain `first_unlock_this_device`; Android encrypted). Keep an in-memory cache for the interceptor. Migrate once and wipe the old keys. |
| 2.1 | Biometric/PIN bound to orders | PARTIAL | `home/controllers/home/trade_mixin.dart:153-204`; `withdrawal_request/controllers/withdrawal_request_controller.dart:188` | Orders, replaces and cancels are sent after a UI confirm dialog only. Withdrawal has a biometric confirm, but it is a client-side gate (`biometric_controller.dart:297`): the server never sees proof. Biometric login sends a static per-account secret, not a signed challenge. | Backend: for withdrawals and limit changes, require a server-issued nonce signed by a Keystore/Secure Enclave key (or an OTP/PIN checked server-side). Optional for orders, per house policy. |
| 2.2 | Idle / background timeout | PARTIAL | `data/services/session_timeout_service.dart`; `core/values/session_timeout_config.dart:2` | Logs out after 5 min in the background, persisted across process death. No foreground-inactivity timeout. | Add a foreground idle timer (for example 15 min without touches), reset on pointer events at the app root. |
| 2.3 | Server-side order validation | NOT VERIFIABLE | `trade_mixin.dart:188-199` | Client sends `qty` / `price` from `tryParse(...) ?? 0`, and market buys send the reference price. Correctness depends entirely on the OMS backend. | Confirm with the backend that it re-checks buying power, limits, tick size, lot size, circuit limits, the account matching the token's user (the `boId` in the socket path), and replay or duplicate submissions. |
| 3.1 | Cleartext blocked | **FAIL** (iOS) / PARTIAL (Android) | `apps/*/ios/Runner/Info.plist:46-49`; `apps/*/android/app/src/main/AndroidManifest.xml`; `apps/fakhrul/env/*.json` (`OMS_CONTRACT_URL` is `http://`) | iOS: ATS fully disabled. Android: targetSdk 36 blocks cleartext by default, but there is no explicit `usesCleartextTraffic="false"` or network security config. | Remove `NSAllowsArbitraryLoads`. Add `android:usesCleartextTraffic="false"` plus `res/xml/network_security_config.xml`. Change the Fakhrul contract URL to https. |
| 3.2 | TLS / public-key pinning | **FAIL** | `data/api/base_provider.dart:34-45`; `data/services/socket_db_service.dart:20,126`; `limit_request/controllers/limit_request_controller.dart:74` | Default trust store for Dio and `WebSocketChannel.connect`. No pinning anywhere. | Pin SPKI hashes (leaf plus backup or intermediate) per house. Android: network_security_config `<pin-set>`, which covers Dio and WebSockets. iOS: `NSPinnedDomains` in Info.plist. Or use one Dart `HttpClient` with a pin check, shared by Dio (`IOHttpClientAdapter`) and `IOWebSocketChannel.connect(customClient:)`. |
| 3.3 | Pin rotation across tenants | NOT FOUND | — | No pinning, so no rotation plan. | Put pins in per-house config (native XML/plist generated by `tool/new_app.dart`). Always ship 2+ pins (current plus next key or intermediate) and set an expiration on the Android pin-set. Rotate keys only after a release with the new pin has reached most users. Shorebird can't change native pin files, so rotation needs a store release. |
| 3.4 | Token in WebSocket URL | **FAIL** | `home/controllers/home/socket_mixin.dart:172,194`; `portfolio/controllers/position_controller.dart:210`; `orders/controllers/order_summary_controller.dart:51` | `?token=<JWT>` in the query string, which servers and proxies log. | Backend plus app: send the token in an `Authorization` header (`IOWebSocketChannel.connect(headers:)`) or as the first message after connect, or use a short-lived one-time ticket. |
| 4.1 | Encrypted cache at rest | PARTIAL | `storage_service.dart:5` | No portfolio, order-book or KYC cache on disk (data is live from sockets). GetStorage holds tokens, `userInfo` (PII) and saved username in plaintext. | Covered by 1.4. Move `userInfo` to secure storage or encrypt the box. |
| 4.2 | Logs stripped in release | **FAIL** | `core/utils/helpers/log_helper.dart:19-31`; `home/controllers/home/order_list_mixin.dart:104,423,562,651,729`; `portfolio/controllers/position_controller.dart:245,250`; `auth/views/otp_verify_screen.dart:39`; `bootstrap.dart:89` | `printLog` is gated by `kDebugMode`, which is good. But `printWrapped` is not gated and prints order JSON and positions in release. `debugPrint` is not stripped in release and prints the OTP. Debug builds also log tokens (`token_controller.dart:90-91,97`). | Gate `printWrapped` with `kLOGENABLE`. Replace the `debugPrint` calls with `printLog`. Remove the OTP and token logs. Add a lint/CI grep that fails on `debugPrint(`. |
| 4.3 | Screen capture blocked | **FAIL** | `apps/*/android/app/src/main/kotlin/**/MainActivity.kt`; `apps/*/ios/Runner/AppDelegate.swift` | No `FLAG_SECURE`, and no iOS app-switcher overlay. | Android: `window.setFlags(FLAG_SECURE)` in `MainActivity.onCreate` (app-wide), or toggle it through a method channel on the portfolio, order, OTP and profile screens. iOS: add a blur/brand view on `sceneWillResignActive` and remove it on `didBecomeActive`. Visible change: needs product OK. |
| 4.4 | Clipboard | PASS | `contact_us/controllers/contact_us_controller.dart:109` | Only contact details are copied. No copying of BO account, OTP or token. | If BO-id copy is added later, clear the clipboard after about 60 s. |
| 5.1 | `--obfuscate --split-debug-info` | **FAIL** | `Makefile:49,53,57,73,77`; `apps/*/fastlane/Fastfile:43-44`; `.github/workflows/release.yml` | Dart AOT is not obfuscated. (Java/Kotlin R8 was enabled on 2026-12-01.) | Add `--obfuscate --split-debug-info=build/symbols/<house>/<version>` to every release build and every Shorebird release/patch. Upload the symbols to Crashlytics (`firebase crashlytics:symbols:upload`) and archive them per version. |
| 5.2 | RASP | PARTIAL | `data/services/device_integrity.dart:16-48`; `auth/controllers/biometric_controller.dart:58` | `safe_device` root/jailbreak check, used only to disable biometrics. No emulator, debugger, Frida/hook or repackaging detection, and no server attestation. | Add Play Integrity API (Android) and App Attest (iOS) with server-side verification on login and order sockets, which also covers repackaging. Optionally add freeRASP, reporting to the backend instead of blocking users. |
| 5.3 | `allowBackup` / debuggable | PASS | `AndroidManifest.xml:36,38`; `res/xml/data_extraction_rules.xml` | `allowBackup="false"`, and cloud and device-transfer exclusions are set. No `debuggable` override (release is false). | None. |
| 6.1 | Input validation | PARTIAL | `trade_mixin.dart:42,83,188-190` | Price stepper is clamped. Empty or invalid input becomes `0` and is still sent. No deep links or WebViews (`launchUrl` opens tel, mailto, https and maps only). | Block submit when `qty <= 0`, `price <= 0` for limit orders, or the value is off the tick or lot size. The backend remains the authority (2.3). |
| 6.2 | Supply chain | PARTIAL | `packages/shared/oms_shared/pubspec.yaml` | `dart pub outdated` shows no security advisories. Several packages are a major version behind (firebase_* 4→5 / 16→17, flutter_local_notifications 22→23, syncfusion 34→35, google_fonts 8→9, flutter_easyloading 3→4, popover 0.4→0.5). Riverpod/hooks packages are present but unused (migration deferred). | Monthly `dart pub outdated` plus Dependabot. Upgrade Firebase and notifications first. Remove unused Riverpod deps until the migration starts. |

## Priority remediation plan

**Critical (before the next trading release)**
1. Remove `NSAllowsArbitraryLoads` from all 5 `Info.plist` files. Add `usesCleartextTraffic="false"` and a network security config on Android. Change the Fakhrul contract URL to https.
2. Stop release logging: gate `printWrapped`, replace `debugPrint` (OTP, order socket), and remove token logging.
3. Move access and refresh tokens (and `userInfo`) from GetStorage to `flutter_secure_storage`, with a one-time migration.

**High (next sprint)**
4. TLS public-key pinning for REST and WebSockets per house, with a backup pin and a rotation runbook.
5. Backend plus app: move the JWT out of WebSocket query strings.
6. `--obfuscate --split-debug-info` in Makefile, fastlane, CI and Shorebird, with symbol upload.
7. `FLAG_SECURE` and an iOS app-switcher cover (product sign-off needed: it blocks user screenshots).

**Medium**
8. Play Integrity / App Attest, verified server-side on login.
9. Server-verified step-up (signed challenge or OTP) for withdrawals and limit changes. Confirm backend order validation (2.3).
10. Foreground idle timeout.
11. Client-side order input guards (qty > 0, price > 0, tick/lot).

**Low**
12. Required `OMS_HOUSE_ID`, and remove the hardcoded "Benemoy" strings from shared code.
13. Dependency upgrades, removal of unused Riverpod packages, and Dependabot.
14. Restrict the Firebase API keys in Google Cloud console.
