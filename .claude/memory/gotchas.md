# Gotchas
> ⚠️ PROJECT SCOPED: This file lives in .claude/memory/ only.
> Run /r-memory-scan to auto-fill from codebase.

#### Trade — Market BUY sends the typed price (open question)
- **What Happens**: `orderConfirmSubmitted` computes `sendPrice` (market price for non-LIMIT BUY) but `_buildReqBody` uses `tradPriceTextEditField`.
- **Why**: `sendPrice` is passed but unused.
- **How to Avoid**: do not "fix" without the user and the backend team; locked by `trade_mixin_test.dart`.
- **Discovered**: 2026-10-11

#### Trade — Empty quantity fails silently (open question)
- **What Happens**: `int.parse('')` throws inside the try; button unlocks, no message.
- **How to Avoid**: needs a user-approved message; locked by a test.
- **Discovered**: 2026-10-11

#### Market — Sector gainer/loser counts grow with repeated ticks (open question)
- **What Happens**: `MarketStatisticsAggregator.processGainerTick` counts every tick, no per-stock de-dupe (share-type counts do de-dupe).
- **Discovered**: 2026-10-11

#### Routing — New screens must be registered in every app
- **What Happens**: `get create page` writes `oms_shared/lib/app/routes/app_pages.dart`, which no app uses; each app has its own `apps/<house>/lib/src/routing/app_pages.dart`.
- **How to Avoid**: add the GetPage to every app's app_pages.dart (or move AppPages into oms_shared — proposed, not done).
- **Discovered**: 2026-10-11

#### Drawer — context is gone after Get.back()
- **What Happens**: the drawer closes before awaits, so its BuildContext is unmounted; a `context.mounted` guard would silently skip biometric toggle/logout.
- **How to Avoid**: don't pass widget contexts into controller flows (enableDisableBiometric/logout take none).
- **Discovered**: 2026-10-11

#### Tests — HomeController and GetStorage
- **What Happens**: HomeController's form fields are created in `onInit` (which also opens sockets); GetStorage needs path_provider.
- **How to Avoid**: construct HomeController directly and create the fields in the test; call `initTestStorage()` in `setUpAll`; `AppConfig.initializeForTesting` via `initTestAppConfig()`.
- **Discovered**: 2026-10-11

#### Tests — GetX snackbars leak between tests
- **What Happens**: snackbar animations from one test crash the next test's first frame.
- **How to Avoid**: pump in 100 ms steps; end with `Get.closeAllSnackbars(); await tester.pumpAndSettle();`.
- **Discovered**: 2026-10-11

#### CI/CD — release.yml and branches
- **What Happens**: release runs on push to `prod` only if `release.yml` exists on `prod`; the Actions "Run workflow" button needs it on the default branch `main`. The `production` environment allows only `prod`.
- **How to Avoid**: promote dev → uat → prod; set all 13 secrets before the first prod merge (see docs/release.md).
- **Discovered**: 2026-10-12

#### Android — two settings files
- **What Happens**: `android/settings.gradle` (used) and `settings.gradle.kts` / `build.gradle.kts` (unused leftovers, older versions) both exist; editing the .kts has no effect.
- **Discovered**: 2026-10-12

#### Tooling — `get` CLI and FVM
- **What Happens**: `get` fails with "dart: command not found" because Flutter comes from FVM.
- **How to Avoid**: put `~/fvm/versions/3.50.0/bin` on PATH before running `get`.
- **Discovered**: 2026-10-11

#### Exchange — only Market, Watch List, Top Share, Quote, Trade, Orders, Global Search, Favourites and Sector details follow the DSE/CSE switch (so far)
- **What Happens**: `ExchangeService.selected` reloads the market + index sockets (MarketWidget, Top Stocks feed). Everything else (index names DSEX…, boards, sessions, quote/trade/watchlist/orders) is still DSE-hardcoded.
- **Why**: delivered step by step (plan: .claude/tasks/plans/2026-10-18-dse-cse-exchange-support.md, "User decisions 2026-10-19").
- **Model B (2026-10-31)**: CSE has its own `CseMarketService`; screens read `HomeController.shownMarket`; the DSE feed is never cleared or reconnected on a switch. New screens must read `shownMarket`, not `marketList`.
- **How to Avoid**: CSE uses the DSE socket URLs until `OMS_CSE_SOCKET_MARKET_URL` / `OMS_CSE_SOCKET_INDEX_URL` / `OMS_CSE_SOCKET_MARKET_DEPTH_URL` / `OMS_CSE_SOCKET_NEWS_TIME_SALES_URL` are set (all optional, in env JSON); order book ids can be the same on both exchanges, so always clear per-exchange caches on switch. Quote re-selects by **symbol**, not order book; `marketData` is shared with Trade, so never blank it during a switch. Every order request now carries `exchange` (`DSE`/`CSE`) and `cse_trader_code` (null on DSE) like the web trader (user 2026-11-09; DSE JSON changed on purpose). CSE trading is open (user 2026-11-09): new orders go to the selected exchange; modify/cancel/duplicate/status only while the order's exchange (`UserOrder.exchange`, missing = house default = DSE) is selected (`HomeState.canActOnOrder`), stock looked up in that exchange's feed. CSE orders need `user_detail.cse_trader_code` (else blocked). If the backend never sends `exchange` on orders, CSE orders look like DSE ones — confirm with the first real CSE order. CSE index list = only CASPI, CSE30, CSCX, CSE50, CSI (user 2026-11-09; the CSE feed also sends sectors, test and DSE names); DSE still lists every index it gets.
- **Discovered**: 2026-10-19

#### Tests — `return Get.put(x)` inside an async function
- **What Happens**: the generic is inferred from the return context as `FutureOr<X>`, so GetX registers the instance under `"FutureOr<X>"`; `Get.isRegistered<X>()` / `Get.find<X>()` then fail (looked like the controller vanished).
- **How to Avoid**: write `Get.put<X>(x)` (or assign to a local first) in async helpers.
- **Discovered**: 2026-10-31

#### Tooling — `dart format` reflows whole files
- **What Happens**: many oms_shared files are not in `dart format` style (longer lines); formatting a folder rewrote 14 files (+583/−203) for a 25-line change.
- **How to Avoid**: format only files you create; for edits in existing files, keep their style and don't run `dart format` on the folder.
- **Discovered**: 2026-10-31

#### Portfolio — `total_cost` drops after an intraday sell, `initial_quantity` does not
- **What Happens**: Position header Market Value = (initial_quantity + intraday_buy) × LTP, but Gain used Σ `total_cost`, which is only for `total_qty` (after the sell). Benemoy 2026-11-01: 20,000 sold → Gain +9.70 % shown, real −0.32 %.
- **How to Avoid**: value and cost must use the same quantity. Header only (user, 2026-11-01): `summaryCost` = initial × avg_price + intraday_buy × intraday_buy_price_avg (`avg_price` excludes intraday buys). `totalInvestment` / Account Summary and rows still use `total_cost` on purpose — user wants only `_TopSummaryDashboard` changed.
- **Discovered**: 2026-11-01

#### Tooling — mutation loops in zsh
- **What Happens**: `for f in $FILES` does not split a string in zsh, so per-file backups silently failed and mutations stayed in the code.
- **How to Avoid**: list the paths literally in the `for`, check the backup count, and grep the diff for mutation residue before committing.
- **Discovered**: 2026-11-06

#### Tests — a HomeController without onInit
- **What Happens**: `Get.put(HomeController(...))` runs onInit: it opens every socket, may navigate to `/login` and leaves timers pending (test fails after it ends).
- **How to Avoid**: when only HomeController state is needed (e.g. another controller does `Get.find<HomeController>()`), register a subclass with empty `onInit` / `onReady` (`test/modules/orders/controllers/order_summary_controller_test.dart`).
- **Discovered**: 2026-11-09

#### Performance — bare update() on HomeController rebuilds all six tabs
- **What Happens**: `home_view.dart` wraps the whole `IndexedStack` (Market, Quote, Watchlist, Favourites, Portfolio, Trade) in an id-less `GetBuilder<HomeController>`; every bare `update()` rebuilds all of them, hidden tabs too: 100–190 ms per frame on a Samsung SM A075F (profile). The DSE/CSE switch did this on the switch and on every CSE flush for 5 s → laggy switch.
- **How to Avoid**: in hot paths (sockets, switch, timers) use `update([id])`; the switch now redraws Favourites only while that tab is open (`FavMarketMixin._redrawFavIfShown`). Measure on a low-end phone in `--profile` (debug is several times slower).
- **Discovered**: 2026-11-09

#### DSE/CSE — scoped Details/Trade navigation must preserve exchange and listing
- **What Happens**: each page has its own exchange (`ExchangeScope.market/watchlist/favorites/portfolio/topShare/search`); Details and Trade share `quoteTrade`. A call without `sourceScope` can open a CSE order-book id on DSE. Also, a watchlist tap can coincide with a quote-feed refresh: resolving only by id against the active feed can leave Details empty or select a different listing.
- **How to Avoid**: pass `sourceScope: ExchangeScope.<page>` on every tap *and* long-press from a scoped page; on watchlist taps, pass the tapped `MarketModel` as `selectedMarket` so Details does not depend on the feed flush. Search results need no scope (`SearchHelper.open` copies it to `quoteTrade`). Calls inside Quote/Trade keep the default.
- **Discovered**: 2026-11-22

#### Performance — the six Home tabs are const: a bare update() no longer redraws whole pages
- **What Happens**: `home_view.dart` builds the IndexedStack tabs `const` (2026-11-22). A bare `HomeController.update()` now redraws only HomeView's scaffold/nav bar and the *id-less* `GetBuilder<HomeController>`s inside tabs; a tab's top-level build and id'd builders no longer re-run.
- **How to Avoid**: a page that shows HomeController state must read it inside its own GetBuilder. Watch List is a `WatchListController` page: its rows read `HomeController.isFav()`, so `getFavoriteAllMarketData` also calls `WatchListController.update(['watchListUI'])` — do the same for any new HomeController state shown there.
- **Discovered**: 2026-11-22

#### Network — `NetworkUtil.checkInternetConnection()` is a connectivity check, not a DNS probe
- **What Happens**: until 2026-11-22 it resolved example.com before every favourites/account/login request (extra round trip per tap; false "no internet" where blocked). It now reads connectivity_plus (`isConnected()`); connected-without-internet surfaces the request's own error.
- **How to Avoid**: don't reintroduce a per-tap DNS/HTTP probe. In tests use `setTestNetwork('wifi'|'none')`.
- **Discovered**: 2026-11-22

#### Auth — repositories throw Errors on timeout; catch all in controllers
- **What Happens**: BaseProvider returns a response with a null body on timeout/no connection; `res.body["message"]` then throws `NoSuchMethodError` (an Error). `on Exception catch` missed it and every auth button spun forever.
- **How to Avoid**: auth controller handlers use `catch (e)` + "Server not responding" snackbar; keep that for new handlers (locked by `auth_controller_loading_test.dart`).
- **Discovered**: 2026-11-22

#### Biometric — two flows behind `BiometricConfig.secureMultiAccount`; Android needs FlutterFragmentActivity
- **What Happens**: local_auth / Keystore prompts need the manifest's `.MainActivity` to extend `FlutterFragmentActivity` (`make validate` checks it). The server logs a key into the account that registered it **last**, so a key may never be shared by two accounts.
- **Secure flow (flag true)**: per-account key in Keystore/Keychain (`BiometricKeyStore`), records in GetStorage `biometric_accounts_v2` (BO id, random slot, email), max 3, chooser `BiometricAccountSheet`. Read/write = one fingerprint prompt each; cancel shows nothing. Key gone (new fingerprint enrolled / reinstall) → record removed + message. iOS wipes Keychain on first run of an install (marker `biometric_v2_installed`). Old plain key moved on first use, then deleted. Password change/reset removes that account's entry.
- **Previous flow (flag false)**: unchanged code paths (drawer `enableDisableBiometric`, login `loginWithBiometric`).
- **Tests**: a controller created in `setUp` of a widget test can leave futures that never complete inside the fake clock → pre-save `biometric_v2_installed` or create controllers in the test body. Drain snackbars (100 ms pumps) before teardown, or the next test hangs.
- **Rooted / jailbroken** (`DeviceIntegrity`, safe_device): fingerprint login + confirm off, one dialog per install (`device_integrity_warned`). safe_device declares location permissions: every app manifest removes them (`tools:node="remove"`, checked by `make validate`); keep `mockLocationCheckEnabled: false`.
- **Withdrawal request**: `BiometricController.confirmSensitive` (fingerprint, then 5 min free; no biometrics/rooted → not asked). Cleared on logout.
- **Deps**: `share_plus` must stay 13.0.0 (13.1+ Kotlin compile error); flutter_secure_storage 11 needs win32 6 → don't re-add packages pinning win32 5 (new_version_plus was removed for this).
- **Open**: backend does not revoke keys on password change; no challenge-response.
- **Discovered**: 2026-11-22

#### Details/Trade — exchange switch re-selection vs the user's pick (race)
- **What Happens**: GetX `ever` listeners run *after* the code that changed the Rx. Picking a stock on another exchange (Trade on DSE, search page on CSE → `SearchHelper.open` switches `quoteTrade`) ran `reloadMarketForExchange` after the pick: `_resetQuoteForExchange` cleared it and `_pickQuoteAfterSwitch` re-selected the previous stock's listing on the new exchange (same ISIN, e.g. GP) → Trade "did not update". Also: the market socket refresh empties `marketList` for a moment, so `markerInfo` could not find a picked stock.
- **How to Avoid**: every jump to Details/Trade passes `selectedMarket:` (the tapped model). `goBottomNabBarPage` marks an explicit pick (`_markExplicitQuoteSelection`); the switch listener skips reset/re-selection when the switch belongs to that pick (`_switchIsPartOfPick`), and background re-selections abort if a pick happened while they awaited (`_quoteSelectionEpoch`). Locked by `trade_search_selection_test.dart` ("switch re-selection never overrides the picked stock").
- **Discovered**: 2026-11-22

#### Trade/Orders — fast repeated taps (confirm screen, order success, error alerts)
- **What Happens**: two quick Buy taps pushed two Confirm screens; on order success `Get.offNamed(HOME)` replaced only the top one, leaving `[confirm, home]` → Back opened a stale Confirm screen ("hang"). Each error reply queued its own snackbar, shown one after another.
- **How to Avoid**: open the Confirm screen only via `TradeConfirmOrders.open()` (SingleOpenGuard). On success `_backToHome()` pops to the existing Home (`Get.until`), else `offAllNamed`. Error messages go through `Helpers.snackbarForErorr2` / `_showOrderAlert`: same text within 3 s (real time) skipped, a different one replaces the one on screen.
- **Tests**: GetX drops a pushed page whose route name equals the current one — give test pages distinct `routeName:` or the stack never has two screens. The 3 s error memory is static: a test file showing the same message twice calls `Helpers.resetErrorSnackbar()` in setUp. Widgets mid-transition count as offstage — assert on `Get.rootController.rootDelegate.activePages`.
- **Open**: server-side duplicate protection (client order id) is still a backend suggestion.
- **Discovered**: 2026-12-05

#### Trade — price 0 / 0.00 (pre-filled at market open)
- **What Happens**: `activePrice` = close>0 ? close : last ?? reference, so with close 0 and last 0 the Trade price field is pre-filled "0.00". The Buy button only checked "not empty", so 0 went to the Confirm screen; typing into "0.00" appended to the zeros and the decimal filter cut it back (zeros had to be deleted first).
- **How to Avoid**: Buy button requires price > 0 ("Input price"); `orderConfirmSubmitted` also refuses price ≤ 0 (`_orderPriceValid`, `HomeState.zeroPriceMessage`). Price fields (Trade + modify dialog) put `ZeroPriceInputFormatter` before the digit filter: a digit typed into "0"/"0.0"/"0.00" replaces it; "0" + "." still gives "0.".
- **Not checked on purpose**: replace and duplicate paths — a Market order can carry limit 0 there. `activePrice` left unchanged (wide blast radius).
- **Discovered**: 2026-12-05

#### Network — Flutter ignores native TLS pin config; pinning is in Dart
- **What Happens**: dart:io (Dio, WebSocketChannel) does its own TLS: Android `network_security_config` `<pin-set>` and iOS `NSPinnedDomains` have no effect on it.
- **How to Avoid**: pin only through `TlsPinning` (`data/api/tls_pinning.dart`): every new Dio goes through `TlsPinning.pin(Dio(...))`, sockets through `WebSocketService` (default connector `TlsPinning.connect`). Before `OMS_TLS_PINNING: enforce` for a house: `make check-pins APP=<house>` all `OK`, then a device test (UAT first). Root certs are exported from the macOS system trust store, never typed.
- **Hosts today (2026-12-06)**: skytrade.us prod + all csstradexpert = Google Trust Services; skytrade UAT, arena, fakhrul, tksharesbd = Let's Encrypt. `uat-itch.skytrade.us` cert expired 2026-11-25 (Benemoy UAT market/index/depth sockets fail), `uat-itch-chart` expired 2026-08-11; cssl prod, tkshares prod, arena `itch.` hosts have no DNS. arena + cssl `prod.json` CSE feed points at a **UAT** host (`cse-uat-firstservice.fistradebd.com`).
- **Discovered**: 2026-12-06

#### Security — sensitive screens, device integrity, idle logout (2026-12-06)
- **Screen privacy**: Trade + Portfolio tabs (`HomeView._secureTabs = {4, 5}`: keep in step if tabs move), order confirm, OTP, withdrawal are wrapped in `SecureScreen`; a new sensitive screen = wrap its build (`build => SecureScreen(child: _page(context))`). Native side is the in-repo plugin `packages/core/screen_privacy` (Android FLAG_SECURE; iOS blur in the app switcher / while recording; iOS cannot block screenshots). Every app gets it through oms_shared, no per-app native code.
- **Device integrity** (`DeviceIntegrity.report()`, started in `runOmsApp`): rooted/jailbroken or Frida → fingerprint login + confirm off; emulator → report only; each finding reported once per run as a non-fatal `DeviceIntegrityFinding` (Crashlytics in release). Never blocks the app. Withdrawal on a rooted phone is still allowed (fingerprint skipped) — blocking it needs the user.
- **Idle logout**: 15 min in the foreground without a touch (`SessionTimeoutConfig.foregroundIdleTimeout`, global pointer route). Soft-keyboard typing is not a pointer event; a user only watching the market is logged out after 15 min.
- **Tests**: `SessionTimeoutService` is closed by GetX on dispose — don't call `onClose()` in tests (it was not idempotent before 2026-12-06). `ScreenPrivacyService.reset()` + a fake `setSecure` in widget tests that show secure screens.
- **Discovered**: 2026-12-06

## Template
#### [Module] — [Title]
- **What Happens**:
- **Why**:
- **How to Avoid**:
- **Discovered**:

## Controllers put by views outlive logout (2026-12-14)
getxify deletes only what a route's binding registered. Controllers put from a
view's `build` / `initState` (WatchListController, PositionController, ...) stay
after logout, while HomeController (HomeBinding) is deleted and login builds a
new one. Never cache `Get.find<HomeController>()` in a field of such a
controller: use `HomeController.live` (never creates one) with the last one as
fallback. PositionController must be cleared on logout (`clearForLogout()`), or
the next account could see the old holdings.

## DSE market depth can show the previous stock (2026-12-15, not fixed)
- `MarketDepthMixin._handleMarketDepthMessage` takes every key (no orderbook
  filter) and `manageMarketDepth` does not clear `buys`/`sells` on a stock change
  (only `_clearSelectedInstrument` does). Proven by test: after GP → BEXIMCO the
  panel shows GP's depth until BEXIMCO's first tick, and a late GP tick still
  overwrites it. A row tap then puts GP's price on BEXIMCO. CSE already filters
  by key and clears. Fix proposed (clear on change + key filter), waiting for OK.
- A probe needs `selectedMarket:` (or the stock in the list), or markerInfo
  clears the depth and hides the problem.
- Order alerts: `_openAlertSymbol` now passes `targetExchange` (DSE list match →
  DSE, CSE feed match → CSE) on dseAndCse houses; before, it used page scopes and
  could open a CSE stock on DSE.

