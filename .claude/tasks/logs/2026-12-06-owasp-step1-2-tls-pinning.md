# OWASP Critical/High — Steps 1 + 2 (secrets/tenant isolation, network) — 2026-12-06

Branch **`fix/search-security-tests`** (continues the 12-05 security work). User asked for the
Critical + High fixes in 4 steps; Steps 1–2 done here. **Wait for the user's OK before Steps 3–4**
(storage/logging/screen privacy, RASP/build hardening).
`make check` green: 0 analyzer issues (10 packages), broker_config 21 tests, oms_shared 450 tests, 5 apps valid.

## Already done before today (verified, no change)
- C-1 tokens out of `userInfo` (`f66aa82`), tokens in Keychain/Keystore, ATS on, `usesCleartextTraffic="false"`,
  `allowBackup="false"`, obfuscation, release logs gated. No secrets in Dart or tracked config.

## Done today
| Area | Change |
|---|---|
| H-1 pinning | `broker_config/lib/src/tls_pinning.dart` (new): `TlsPinningMode`, `PinnedCertificateAuthorities` (ISRG X1/X2 = `isrg`, GTS R1–R4 = `gts`; PEMs exported from the macOS system trust store, SHA-256 in comments). `oms_shared/lib/app/data/api/tls_pinning.dart` (new): `TlsPinning.pin(Dio)`, `TlsPinning.connect(Uri)`. Applied to BaseProvider, HomeProvider public client, CompaniesController (2), LiveIndexController, LimitRequestController, WebSocketService default connector (covers every socket incl. order/balance/CSE). |
| Opt-in per house | env keys `OMS_TLS_PINNING` (off default / enforce), `OMS_TLS_PINNED_CAS` (default `isrg,gts`) in `BrokerHouseConfig`, `validate_apps.dart`, every `example.json`. No local `uat.json`/`prod.json` changed → every house still off. |
| Tool | `make check-pins [APP=x]` → `broker_config/tool/check_pins.dart`: each host of each env, system trust vs pinned; exit 1 on a pin failure. Today: 0 failures, 20 hosts SKIP (no DNS / expired cert). |
| HTTPS/WSS | API URLs https only, sockets wss only, in `BrokerHouseConfig._validate` and `make validate` (contract URL may stay http — Fakhrul's site has a self-signed cert on https). |
| Tenant isolation | `OMS_HOUSE_ID` no longer falls back to `benemoy`: missing → startup error. |
| Docs | `docs/new-app.md` (TLS pinning rollout), CLAUDE.md dev command, decisions + gotchas. |

## Proof
- Prototype against real servers: right CA → OK, wrong CA only → HandshakeException, WSS through pinned client OK.
- Tests: `broker_config/test/tls_pinning_test.dart` (parse, defaults, bad ids, roots parse, http/ws refused,
  missing house id), `oms_shared/test/data/api/tls_pinning_test.dart` (off = adapter untouched; enforce = pinned
  adapter). Mutations (`if (true)` / `if (false)` in `pin`) each caught.

## Not done (needs others)
- H-2 JWT in WebSocket URL → backend must accept a header / one-time ticket first.
- M-3 one Firebase project per house → Firebase console (user/devops).
- Device test with `enforce` (Android + iOS) — not run yet; Mac dart:io ≠ phone TLS stack.

## Found, report to devops / user
- `uat-itch.skytrade.us` cert **expired 2026-11-25** → Benemoy UAT market/index/depth sockets fail today. (`uat-api-admin` renewed to 2027-02-24.)
- `uat-itch-chart.skytrade.us` expired 2026-08-11 (known).
- arena + cssl `prod.json`: `OMS_CSE_SOCKET_*` point at `cse-uat-firstservice.fistradebd.com` (UAT in prod).
- No DNS yet: cssl prod hosts, tkshares prod hosts, `itch.arenastock.com.bd`, `uat-itch.arenastock.com.bd`, `uat-itch.csstradexpert.com`, `cse-uat-itch(-chart).tksharesbd.com`.
- Benemoy `prod.json` `OMS_CONTRACT_URL` is `www.example.com`.

## Next
- [ ] User OK → Step 3 (M-1 userInfo PII to secure store, M-2 FLAG_SECURE/iOS cover, L-3 debug logs) and Step 4 (RASP/attestation, L-2 storage permissions)
- [ ] Device test enforce on UAT once a house's UAT hosts are all OK (today only `fakhrul/prod` is fully OK;
      every UAT has a SKIP — expired `uat-itch-chart` / `uat-itch` certs or missing DNS)

## Step 3/4 — items with no visible change (user "ok", 2026-12-06)
| Item | Change |
|---|---|
| 3a M-1 | `userInfo` (email, BO id, investor code…) now in Keychain/Keystore as JSON (`StorageService.secureMapKeys`), in-memory copy keeps `getMap` sync. Upgrade moves the plain copy; fresh install wipes a stale Keychain copy; a failed secure write keeps a plain copy (never the token) so orders never lose BO id / trader codes; logout deletes both (queued). |
| 3c | already done (release logs off) |
| 3d L-3 | `printLog` / `printWrapped` mask JWTs, `token=` / `access=` / `refresh=` URL params and passwords (`redactSecrets`, debug builds only). Covered: login body logs, order/balance/position/order-summary socket URLs, reset-password request. |
| 4a | already done, incl. Shorebird release + patch (`$(OBFUSCATE)`) |
| 4b | already done (`allowBackup="false"`) |
| 4c L-2 | `READ_EXTERNAL_STORAGE` maxSdk 32, `WRITE_` maxSdk 28 in all 5 manifests; `make validate` requires the cap. Benemoy debug APK builds; merged manifest keeps the caps. |
Tests: `storage_service_secure_test.dart` (+6), `log_redaction_test.dart` (4); mutations caught. `make check`: 0 issues, 21 + 460 tests.

## Still waiting for the user
- 3e FLAG_SECURE / iOS cover: which screens (recommended: Trade, Order confirm, Portfolio, OTP, Withdrawal) or whole app / per house
- 4d root / emulator / hook: report-only + biometric & withdrawal off (recommended) vs warn vs block
- 4e Play Integrity / App Attest: only with backend verification
- L-5 foreground idle timeout: yes / no
- Not committed (not mine, left in the tree): `order_summary_controller.dart`, `portfolio_widget.dart`

## Step 3/4 — visible items (user choices 2026-12-06)
User picked: screenshot block on sensitive screens only; RASP "report + limit"; 15-min idle timeout; no Play Integrity/App Attest.
| Item | Change |
|---|---|
| 3e M-2 | New plugin `packages/core/screen_privacy` (Android FLAG_SECURE, iOS blur in app switcher + while recording). `ScreenPrivacyService` (ref-counted) + `global_widgets/secure_screen.dart`. On: Trade + Portfolio tabs, order confirm, OTP, withdrawal. Android debug APK + iOS simulator build checked (Swift plugin compiled + registered). |
| 4d M-4 | `DeviceIntegrity`: + emulator (safe_device `isRealDevice`), + Frida (`/proc/self/maps`, port 27042). Rooted/hooked → fingerprint off (as root before); emulator report only; one non-fatal Crashlytics report per run (`runOmsApp` sets the reporter, check starts after runApp). Never blocks. |
| L-5 | 15 min foreground idle → logout (`SessionTimeoutService`, global pointer route; restart on resume/login). |
Tests: secure_screen_test (3), device_integrity_test (6), session_timeout idle (4); mutations caught.
`make check`: all green except `tab_scaffold_kept_test` "Portfolio…", caused by the user's uncommitted debug edit in `portfolio_widget.dart` (`Get.find<OrderSummaryController>()`); passes without it.

## Open
- [ ] User: block withdrawal on rooted/hooked phones? (today allowed, fingerprint skipped) — I mis-described this as "already blocked" in the question; not changed.
- [ ] Device test: FLAG_SECURE (screenshot black on Trade/Portfolio, normal on Market), iOS app-switcher blur, idle logout, CSE switch
- [ ] Play Integrity / App Attest: user said no for now

## Order summary socket (user request, 2026-12-06)
- Probed `wss://uat-api-admin.skytrade.us/order_summary/BENTRDR001/all/` with the user's UAT token: first message
  `{message_type: order_summary, data: {client_orders: [...2 clients...], summary: [SELL, TOTAL, BUY]}, table_id: all}`
  → `OrderSummaryModel` already matches every field; no model change.
- `BENTRDR001` = trader code; its summary lists all of that trader's clients. User chose "trader login: trader_code".
  Investors also carry their dealer's `trader_code`, so `OrderSummaryController.summaryCodeFor` puts the
  **investor code first** (investor login → own summary), trader code only when there is no investor code.
- Tests: summaryCodeFor (3) + UAT message parsing; mutation (trader first) caught.
- Open: confirm with backend that a trader login has no `investor_code` (no role field in the login profile).
- `portfolio_widget.dart` (user's `Get.find<OrderSummaryController>()` debug edit) still uncommitted.

## Order Summary tab UI (user request, 2026-12-06)
- `orders/views/order_summary_tab_widget.dart`: total card (executed value, orders, qty, filled %, buy/sell value bar,
  Live / Reconnecting badge), Buy and Sell cards (value, qty · orders, filled % bar), client-wise list (symbol,
  client code, B/S qty @ avg, net cash ±). Loading shimmer, error + Retry, empty state, pull to refresh, max width 600,
  app theme colours (cardColor, textColor, upColor/downColor), dark + light.
- Portfolio gets a 4th tab "Order Summery" (user's wiring; label spelling as the user wrote it, like "Account Summery").
- Tests: `test/modules/orders/views/order_summary_tab_widget_test.dart` (5: UAT data, 320 px dark no overflow,
  error/Retry, reconnecting keeps data, empty). Overflow at 390 px found by the test and fixed. Mutations caught.
- NOT committed: user's local hard-coded UAT URL + token in `order_summary_controller.dart` (testing only),
  commented printLog in `order_list_mixin.dart`.

## Order Summary PDF + single-user section (user request, 2026-12-06)
- `data/services/order_summary_pdf.dart` (`OrderSummaryPdf.build`, pure-Dart `pdf` package): A4, house brand-colour
  header with the house app icon (initials if none), house name, trading date and generated time; account box
  (name, client code, BO ID masked to last 4, executions); Buy/Sell/Total table; executions table "by stock"
  (one client) or "by client" (adds Client column, trader login); totals row; disclaimer (not a contract note);
  footer with app name, time, page x of y. File name `<House>_Order_Summary_yyyyMMdd_HHmm.pdf`.
- `data/services/order_summary_pdf_export.dart`: loads `AppConfig.house.appIconAsset`, writes to temp dir, opens
  the share sheet (save to Files/Downloads or send). No storage permission. Controller untouched.
- New brand asset `apps/<house>/assets/brand/app_icon.png` for all 5 houses (copied from the xxxhdpi launcher icon);
  `validate_apps` requires it; docs/new-app.md step 4 lists it.
- View: "Download PDF" button + "Today, as of hh:mm"; one client → "Executions by stock" + "Client code X" once, no
  per-row chip; several clients → "Executions by client", "N clients", chip per row. Rows sorted by symbol.
- Deps: `pdf ^3.13.1`, `path_provider ^2.1.6` in oms_shared.
- Known limit: standard PDF fonts (Helvetica) = Latin only; a Bangla investor name would not print correctly.
- Tests: pdf (3: file name, one client with icon + masked BO, several clients without icon), widget (+1 single client).
  make check green (486 + 21 tests, 0 issues, 5 apps valid).
- Follow-up (user: "only share, no download"): user chose "Save + Share sheet". "Download PDF" now opens a bottom
  sheet: **Save to device** (`flutter_file_dialog` ^3.3.6 system save picker: Android Downloads by default via SAF,
  iOS Files; no permission) or **Share**. `OrderSummaryPdfExport.build/save/share`. Debug APK builds (plugin gets the
  same KGP warning as firebase/share_plus). Widget test for the sheet; make check green (487 + 21).

## Search Watch List: tap did not open Details (user report, UAT, 2026-12-06)
- `SearchWatchListView` = default search of every `CustomAppBar` without `right:` (notifications, order details,
  contact, limit request...). Row tap called `goBottomNabBarPage(0, orderBook!)` → tab 0 = **Market**, never Details;
  and a row without an order-book id threw on `!` (tap did nothing). Index read from `filteredItems` at tap time.
- Fix: `SearchWatchListController.openDetails(item)`: no order book → log + stay; else `Get.back()` then
  `goBottomNabBarPage(1, orderBook, selectedMarket: item)` (same as global search). Row captures its item at build.
- Tests: `test/modules/search_watch_list/search_watch_list_view_test.dart` (3); mutation (index 0) caught. make check
  green (490 + 21).
- Not changed: the search copies `marketList` once on open; if the market feed is still empty (e.g. UAT itch cert
  expired) it spins until reopened.

## Trade page: order form redesign + Advanced options (user request, UI only, 2026-12-06)
- New `trade/views/local_widgets/trade_order_form.dart` (`TradeOrderForm`), used by `trade_widget.dart` in place of
  the old form section (header, client code, ticker, sticky depth unchanged).
- Layout: Buy/Sell segmented switch; Order type chips (Limit / Market / Market At Based); labelled price stepper
  (− value +); Quantity + Disclosed qty (optional) fields; quick chips "+2 … +1K" (updateQuantity adds, as before);
  **Advanced options** card (Validity chips Day/FOK/IOC/Session, Type chips Placed/Park/Unpark, Min qty optional),
  header shows "Day · Placed · Min N"; Order value card; button "Buy GP" / "Sell GP". Accent = house
  `colorScheme.primary`; buy/sell colours unchanged (#22C665 / #F70042).
- Same controller calls (changeOrderType/changeType/changeValidity/setBuySellActive/updateQuantity/
  increment/decrementTradValue/onChanged), same price formatters + focus node, same submit checks/messages and
  `OrderConfirmHolder`; GetBuilder ids unchanged. Option lists from the existing Riverpod providers (read only).
- Advanced opens by itself when Type or Validity is null (the modify dialog's Cancel nulls `selectValidity` on the
  shared HomeController) and on a "Select type/validity" refusal.
- `custom_dropdown.dart` untouched (modify dialog still uses it).
- Tests: `trade_order_form_test.dart` (5; `TRADE_SHOT_DIR` + `FLUTTER_ROOT` write Roboto screenshots),
  `trade_input_stress_test.dart` finders updated (price key, "+100", "+1K", Icons.remove). Mutation (no auto-open)
  caught. make check green (495 + 21). Header title ellipsizes (overflowed at 320 px with a wide font).
- Follow-up (user): Order type back to the old dropdown (`OrderTypeDropdownListWidget`, same callback), labelled
  "Order type", rounded corners; Validity and Type stay as chips in Advanced options.
- Follow-up (user: "select color theme theke"): selected chips + focused fields use the house accent
  `ColorConstants.secondaryColorLight` (`OMS_BRAND_ACCENT_COLOR`, Benemoy #177DFF). The app theme's
  `colorScheme.primary` is black (light) / Flutter default (dark), so it is not the brand. Missing-choice summary uses
  `ColorConstants.error`. Advanced header: summary moved under the title (title was cut to "Advanced opti…" at 320 px).
- Follow-up (user): Order value + Buy/Sell button moved to a fixed bottom bar (`local_widgets/trade_order_bar.dart`,
  `TradeOrderBar`, Scaffold `bottomNavigationBar` of TradeWidget, shown only with a stock; stays above the keyboard).
  Submit code moved there unchanged. `TradeWidget` is now Stateful only to own the `advancedOpen` notifier shared by
  form and bar. Tighter form: fields 42 px, labels 11.5 / 4 px gap, section gaps 6–10 px, chips 36, quick chips 30.
- Follow-up (user): Order type back to one-tap chips (house accent). Responsive: form and bottom bar at most 600 px
  wide, centred (`TradeOrderForm.maxWidth`; tablets / landscape); number + price fields take their height from the
  font (min 42 px) instead of a fixed height; − / + stretch to the price field (IntrinsicHeight). Tests: 320 px with
  1.5x font (no overflow, − as tall as price), 1000 px tablet (≤ 600 px, centred). make check green (497 + 21).
  Not changed: header / ticker / market depth above the form stay full width.

## 2026-12-13 — Perf fixes 1-3 (startup, font, depth throttle)
Branch `perf/phase1-runtime-optimizations`.
1. **Startup not blocked by notifications**: `NotificationService.initialize` now sets up handlers (foreground/background/opened/token refresh) right away and returns the future of the rest (local-notification setup, permission prompt, FCM token incl. iOS APNS retry up to ~5 s); `bootstrap.dart` `unawaited`s it. Errors logged with printLog. `LocalNotificationService.initialize` memoizes an in-flight setup (concurrent callers share one; retried after failure). fcmToken is only stored (not read anywhere), so deferring it is safe. Visible change: the permission prompt can appear over the splash instead of before it.
2. **IBM Plex Sans bundled**: `oms_shared/assets/fonts/IBMPlexSans-{Light,Regular,Medium,SemiBold,Bold,Italic,MediumItalic}.ttf` + OFL.txt (same files google_fonts downloads, SHA-256 checked); `- assets/fonts/` in pubspec. google_fonts finds them by file name, so no network fetch; other weights still fetch at runtime as before. Verified with `allowRuntimeFetching = false` (loads with the asset, hangs without it).
3. **Market depth redraw throttled (DSE + CSE)**: `_marketDepthThrottle` (250 ms leading + trailing) in HomeState; `HomeController.refreshMarketDepth()` used by the DSE depth handler and `CseMarketService.onDepthMessage`. `UpdateThrottle.clear()` added; called on stock change (`manageMarketDepth`, quote reset) so a new stock's first tick draws at once. Cancelled in onClose. Toggle / reset updates stay immediate.
Tests: `market_depth_throttle_test.dart` (dseOnly, dseAndCse, cseOnly on Home depth socket; dseAndCse CSE feed; new stock immediate) + throttle `clear` test; mutation-checked. `make check`: 0 analyzer issues, 26 + 600 tests pass, validate OK.

## 2026-12-13 — Details page live update + scroll tests (no app code change)
`test/modules/quote/details_page_live_scroll_test.dart` (14 tests) renders the whole Details tab (`QuoteTabWidget`) on fake sockets for dseOnly, cseOnly (Home sockets on CSE URLs), dseAndCse on DSE and dseAndCse on CSE (CseMarketService feed):
- live tick updates LTP in the header; depth panel shows the book
- scrolled down: Market Depth/News/Chart tab bar pinned; a burst of price + depth ticks does not move the page; scrolling back shows the latest price
- depth list scroll kept across live depth ticks and News → Market Depth round trip (PageStorageKey); depth that arrived while on News is drawn
- 320px @1.5x text and 800px tablet: scroll + live ticks, no overflow
Mutation-checked (pinned:false, PageStorageKey → ValueKey both fail). Gotcha: a depth book that fits the screen has max scroll 0 — use ≥30 levels to test depth scrolling.

## 2026-12-13 — Force-update check (Fakhrul) + pro "Update required" dialog
Check (no code change): Play Store live version of `com.fisbd.oms.app` is 1.0.0 (updated Nov 10 2026); app code is 1.0.1+2 → no prompt now, everyone on 1.0.0 is forced once 1.0.1 is live. iOS not uploaded (iTunes lookup 0 results, appStoreId TODO) → no prompt on iOS. flutter_in_store_app_version_checker 3.0.1: its first Play regex `,[[["x"]],` no longer matches the page (`"141":[[["1.0.0"]]`); the fallback (first quoted x.y.z on the page) gives the right version today but is fragile. A staged rollout would force users Play cannot update yet.
UI (approved by user): new `home/views/local_widgets/force_update_dialog.dart` (`ForceUpdateDialog`): house icon + update badge, title, house name, Installed → Latest version pills, "nothing is lost" note, full-width "Update on Google Play / App Store" button (house button color, theme font), footnote; card max 400 px, scrolls on big text; light/dark. HomeView keeps the same rules (PopScope canPop false, barrierDismissible false, same launchUrl). `UpdateController.currentVersion` stored for the dialog. Tests: force_update_dialog_test.dart (6, optional PNGs via UPDATE_SHOT_DIR) + update_controller_test. make check: 0 issues, 26 + 620 tests.
