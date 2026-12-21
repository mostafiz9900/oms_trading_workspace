# OWASP Mobile Top 10 (2024) / MASVS re-audit — 2026-12-05

Branch `feature/flutter-3.50-migration` @ `7f54393`. Static review of the client repo
(`packages/shared/oms_shared`, `packages/core/*`, `apps/{arena,benemoy,cssl,fakhrul,tkshares}`,
Makefile, fastlane, CI). Follow-up of `2026-12-01-owasp-mobile-security-audit.md`; backend
controls cannot be verified from here and are marked so.

## Fixed since 2026-12-01 (verified in code)
| Item | Evidence |
|---|---|
| iOS ATS disabled | `NSAllowsArbitraryLoads` gone from all 5 `Info.plist` |
| Android cleartext | `android:usesCleartextTraffic="false"` in all 5 manifests |
| Tokens in GetStorage | `StorageService.secureKeys` → `KeychainValueStore` (`flutter_secure_storage`, iOS `first_unlock_this_device`), one-time migration, Keychain wiped on fresh install (`storage_service.dart:14-70`, `secure_value_store.dart`) — **but see C-1** |
| Release logging | `printLog` / `printWrapped` gated by `kLOGENABLE = kDebugMode`; 0 `debugPrint(` / bare `print(` in `lib/` |
| Dart obfuscation | `Makefile:24` `--obfuscate --split-debug-info`, fastlane, CI keep symbols, Crashlytics upload |
| Location permissions | removed with `tools:node="remove"` |

## Findings (open)

### C-1 — CRITICAL — Session tokens still stored in plaintext (inside `userInfo`)
- **OWASP**: M9 Insecure Data Storage · MASVS-STORAGE-1
- **Code**: `modules/auth/controllers/auth_controller.dart:127-130` (password login) and `:187-190` (biometric login)
  ```dart
  await StorageService.saveMap(StorageConstants.userInfo, res.data!.toJson());
  ```
  `UserProfile.toJson()` contains `"token": {"access": …, "refresh": …}` (`user_profile.dart:62,79`);
  `StorageService.saveMap` writes to plain GetStorage (`storage_service.dart:113-115`).
- **Risk**: the Keystore migration is bypassed — the same access **and refresh** JWT sit in the
  GetStorage JSON file. On a rooted/jailbroken phone, a forensic dump or a debug-build backup, the
  refresh token gives a long-lived session to the attacker (orders, withdrawals). The migration in
  `initSecure` only moves the `token` / `refreshToken` keys, so the copy inside `userInfo` stays on
  devices that already logged in.
- **Fix**: never persist the token part of the profile, and scrub existing copies once.
  ```dart
  // storage_service.dart
  /// User profile without the session tokens (those live only in the
  /// secure store).
  static Future<void> saveUserInfo(Map<String, dynamic> profile) =>
      _box.write(StorageConstants.userInfo, Map.of(profile)..remove('token'));

  // in initSecure(), after the token migration:
  final info = _box.read(StorageConstants.userInfo);
  if (info is Map && info.containsKey('token')) {
    await _box.write(
      StorageConstants.userInfo,
      Map<String, dynamic>.from(info)..remove('token'),
    );
  }

  // auth_controller.dart (both logins)
  await StorageService.saveUserInfo(res.data!.toJson());
  ```
  Check every reader of `userInfo` (`app_helper.dart:53`, `home_controller.dart:107`,
  `portfolio_mixin.dart:91`) never needs `token` (they should read `StorageService.read(token)`).
  Add a test: after login, `GetStorage().read('userInfo')` has no `token` key.

### H-1 — HIGH — No TLS / public-key pinning (REST + WebSockets)
- **OWASP**: M5 Insecure Communication · MASVS-NETWORK-2
- **Code**: `data/api/base_provider.dart:34-45` (plain `dio.Dio`), `data/services/socket_db_service.dart:22`
  (`WebSocketChannel.connect`). No `badCertificateCallback`, `network_security_config` pin-set or `NSPinnedDomains`.
- **Risk**: with a user-installed CA, MDM CA or a mis-issued certificate, an attacker on the network can read
  and change login, order-socket and portfolio traffic (place/cancel orders as the user).
- **Fix** (native, covers Dio *and* WebSockets, no Dart change):
  ```xml
  <!-- apps/<house>/android/app/src/main/res/xml/network_security_config.xml -->
  <network-security-config>
    <base-config cleartextTrafficPermitted="false" />
    <domain-config>
      <domain includeSubdomains="true">skytrade.us</domain>
      <domain includeSubdomains="true">fistradebd.com</domain>
      <pin-set expiration="2027-12-31">
        <pin digest="SHA-256">CURRENT_LEAF_OR_INTERMEDIATE_SPKI_BASE64=</pin>
        <pin digest="SHA-256">BACKUP_KEY_SPKI_BASE64=</pin>
      </pin-set>
    </domain-config>
  </network-security-config>
  <!-- AndroidManifest <application android:networkSecurityConfig="@xml/network_security_config" ...> -->
  ```
  ```xml
  <!-- apps/<house>/ios/Runner/Info.plist -->
  <key>NSAppTransportSecurity</key><dict>
    <key>NSPinnedDomains</key><dict>
      <key>skytrade.us</key><dict>
        <key>NSIncludesSubdomains</key><true/>
        <key>NSPinnedLeafIdentities</key><array>
          <dict><key>SPKI-SHA256-BASE64</key><string>CURRENT=</string></dict>
          <dict><key>SPKI-SHA256-BASE64</key><string>BACKUP=</string></dict>
        </array>
      </dict>
    </dict>
  </dict>
  ```
  Always 2+ pins, per house (generate from `tool/new_app.dart`), rotate only after a store release
  (Shorebird cannot change native files). Get the SPKI hashes from the server team.

### H-2 — HIGH — JWT in WebSocket URL query string
- **OWASP**: M5 Insecure Communication / M3 Insecure Authentication · MASVS-NETWORK-1
- **Code**: `socket_mixin.dart:172` `…order/$boId/?token=$token&individual_id=$deviceId`, `:194`
  `report_cash/…?token=`, `position_controller.dart:210`, `order_summary_controller.dart:51`.
- **Risk**: query strings are written to load-balancer, proxy and server access logs and crash reports;
  anyone with log access can replay the token.
- **Fix** (needs backend support): send it as a header.
  ```dart
  import 'package:web_socket_channel/io.dart';

  WebSocketChannel connectWithToken(Uri uri, String token) =>
      IOWebSocketChannel.connect(uri, headers: {'Authorization': 'Bearer $token'});
  ```
  Or a short-lived one-time ticket from REST (`?ticket=` valid 30 s, single use).

### M-1 — MEDIUM — PII in plaintext GetStorage
- **OWASP**: M9 · MASVS-STORAGE-1
- **Code**: same `userInfo` map — `email`, `username`, `investor_name`, `investor_code`, `bo_id`.
- **Risk**: account identifiers usable for social engineering / targeted phishing if the device is compromised.
- **Fix**: after C-1, store `userInfo` in the secure store too (add `StorageConstants.userInfo` handling via
  `secureStore.write(key, jsonEncode(map))`, keep an in-memory copy like the tokens), or keep only the fields
  the UI needs before login (e.g. remembered username).

### M-2 — MEDIUM — No screenshot / app-switcher protection
- **OWASP**: M9 / M8 · MASVS-PLATFORM-3
- **Code**: `apps/*/android/.../MainActivity.kt` is `class MainActivity: FlutterFragmentActivity()`; no iOS cover.
- **Risk**: balances, positions, BO id and OTP visible in the recent-apps thumbnail and in screen recordings /
  malicious screen-capture apps.
- **Fix** (visible change — product OK needed: users can no longer screenshot):
  ```kotlin
  class MainActivity : FlutterFragmentActivity() {
      override fun onCreate(savedInstanceState: Bundle?) {
          super.onCreate(savedInstanceState)
          window.setFlags(WindowManager.LayoutParams.FLAG_SECURE,
                          WindowManager.LayoutParams.FLAG_SECURE)
      }
  }
  ```
  ```swift
  // AppDelegate.swift: cover the app in the switcher
  private var cover: UIView?
  override func applicationWillResignActive(_ application: UIApplication) {
      let v = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
      v.frame = window?.bounds ?? .zero; window?.addSubview(v); cover = v
  }
  override func applicationDidBecomeActive(_ application: UIApplication) {
      cover?.removeFromSuperview(); cover = nil
  }
  ```

### M-3 — MEDIUM — One Firebase project for all five broker houses
- **OWASP**: M8 Security Misconfiguration (tenant isolation) · MASVS-PRIVACY
- **Code**: `apps/{arena,benemoy,cssl,fakhrul,tkshares}/lib/firebase_options.dart` — all `projectId: 'benemoy-c5dae'`
  (each house has its own app id inside it; FCM topics are not used).
- **Risk**: anyone with access to that project (or its FCM server credentials) can push notifications to every
  broker's customers and read every broker's Crashlytics data (device info, stack traces). A broker house
  leaving the platform cannot take "its" data.
- **Fix**: one Firebase project per house (`flutterfire configure --project=<house>-oms` in `apps/<house>/`),
  or at least least-privilege IAM per house. Restrict each API key in Google Cloud to its package / bundle id + SHA.

### M-4 — MEDIUM — Minimal runtime protection, no attestation
- **OWASP**: M7 Insufficient Binary Protections · MASVS-RESILIENCE-1..4
- **Code**: `data/services/device_integrity.dart` (`safe_device`, used only to disable biometrics).
- **Risk**: repackaged / hooked apps (Frida) can drive the order socket with a stolen session; the server cannot tell.
- **Fix**: Play Integrity (Android) + App Attest (iOS), token verified by the backend on login and order-socket
  connect; optionally freeRASP reporting (not blocking) for root, hooks, debugger, emulator.

### M-5 — MEDIUM (backend) — Step-up auth is client-side only
- **OWASP**: M3 Insecure Authentication/Authorization · MASVS-AUTH-2/3
- **Code**: withdrawal biometric confirm (`withdrawal_request_controller.dart`) is a local gate; the server gets no proof.
- **Fix**: server-issued nonce signed by a Keystore / Secure Enclave key (or server-checked OTP/PIN) for
  withdrawals and limit changes. Not verifiable client-side.

### L-1 — LOW — Orders with quantity 0 / empty price are still sent
- **OWASP**: M4 Insufficient Input/Output Validation · MASVS-CODE-4
- **Code**: `trade_mixin.dart:188-190` `int.tryParse(qtyTextEditField.text) ?? 0` (also listed in gotchas as a
  known behaviour question).
- **Fix** (behaviour change — needs product OK):
  ```dart
  if (qty <= 0 || (selectOrderType?.toUpperCase() == 'LIMIT' && price <= 0)) {
    _endOrderConfirmLoading();
    _showOrderAlert('Order not sent', 'Enter a quantity and price above 0.');
    return;
  }
  ```
  Backend must still reject them (authority).

### L-2 — LOW — Legacy storage permissions
- **OWASP**: M8 · MASVS-PLATFORM-1
- **Code**: `AndroidManifest.xml:10-11` `READ_EXTERNAL_STORAGE`, `WRITE_EXTERNAL_STORAGE` (all houses).
- **Fix**: `image_picker` uses the system photo picker (no permission on API 33+). Remove both, or
  `android:maxSdkVersion="32"` if an old-device flow needs them.

### L-3 — LOW — Sensitive data in debug logs
- **OWASP**: M9 (debug builds only) · MASVS-STORAGE-2
- **Code**: `auth_controller.dart:113,177` `printLog(res.data)`; `auth_repository.dart:28` `printLog('${res.body}')`
  (login response incl. tokens). Stripped in release (`kDebugMode`), but QA/UAT debug builds and shared logs leak them.
- **Fix**: remove these three lines or log only `res.data?.username`.

### L-4 — LOW — Fakhrul website over HTTP
- **OWASP**: M5 · **Code**: `apps/fakhrul/lib/src/house_profile.dart:13` `websiteUrl: 'http://www.fisbd.com/'`
  (opened in the browser only). **Fix**: `https://www.fisbd.com/` if the site supports it.

### L-5 — LOW — No foreground idle timeout
- **OWASP**: M3 · MASVS-AUTH-2 — background timeout exists (`session_timeout_service.dart`, 5 min), foreground none.
- **Fix**: reset a 15-minute timer on pointer events at the app root (`Listener(onPointerDown:)`), log out on expiry.

## Sections with no issue
- **Hardcoded secrets**: none in Dart / config. Firebase `apiKey`s in `firebase_options.dart` are public client ids
  (restrict them — see M-3). `uat.json` / `prod.json` git-ignored; no keystores or service accounts tracked.
- **WebView / XSS / SQL injection**: no WebView, no SQLite/drift, no raw SQL. `launchUrl` only for tel/mailto/https/maps.
- **Backup / debuggable / exported**: `allowBackup="false"` + data-extraction rules; no `debuggable`; only the
  launcher activity is exported.
- **Release logging, obfuscation, ATS, cleartext**: fixed (table above).
- **Dependencies**: not re-run today; 2026-12-01 found no advisories, several majors behind (Firebase, notifications,
  syncfusion). Keep `dart pub outdated` monthly + Dependabot.

## Priority
1. C-1 (small change, high impact) — before the next release.
2. H-1 pinning (needs SPKI hashes from the server team), H-2 (needs backend).
3. M-2 (product OK), M-3 (Firebase per house), M-4/M-5 (backend).
4. L-1 (product OK), L-2, L-3, L-4, L-5.
