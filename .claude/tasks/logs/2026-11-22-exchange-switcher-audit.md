# 2026-11-22 — ExchangeSwitcher audit + long-press Buy/Sell scope fix

## Audit (ExchangeSwitcher on every screen)
| Screen | Scope | Reads its own scope |
|---|---|---|
| Details (quote_widget) | quoteTrade | yes, `shownMarket` |
| Trade (trade_widget) | quoteTrade (shared with Details) | yes, `shownMarket`; order exchange = `ExchangeService.current` |
| Market + sector list | market | yes, `marketOverviewFeed`, LiveIndexController |
| Watchlist | watchlist | yes, `showsCse` + own CSE worker |
| Favourites | favorites | yes, `favoritesFeed` |
| Portfolio (+ order list filter) | portfolio | yes, `portfolioFeed`; orders follow the Portfolio switch |
| Top Share | topShare | yes, own CSE/feed workers |
| Global search | search | yes, `searchFeed`; selection copies search → quoteTrade |

Each scope has its own Rx and storage key (`selectedExchange_<scope>`); Quote/Trade switch validates the
listing exists on the other exchange first. CseMarketService stays connected while any scope is CSE.

## Bug fixed (user approved)
Long-press Buy/Sell in Watchlist (list + grid) and Top Share did not pass `sourceScope`, so Trade opened on
the Details/Trade exchange with the other exchange's order book id. Added `sourceScope` in
`watch_list_widget.dart` (2) and `top_share_view.dart` (1). DSE-only houses: unchanged (select of the same
exchange is a no-op, same as the tap path).

Test: `test/global_widgets/common_market_logic_test.dart` (7 cases, helper forwards scope + side).

## Pre-existing failures (not caused by this change; fail on HEAD too)
12 tests: recent_search_service_test (3), dse_kept_on_switch_test (1), trade_mixin_test (5),
clickable_marquee_text_list_test (2), trade_input_stress_test (1).

## Not changed (noted)
- `search_watch_list` (app-bar search on secondary screens) lists DSE `marketList` only and opens Market tab.
- `HomeController.showBuySellDialog` in trade_mixin.dart is unused.

## Trade page searches (user request, same day)
- Trade app-bar search icon now opens the pick in **Details** (`AppbarRightSearchTapWidget(targetIndex: 1)`);
  tapping the stock name (BankPercentageWidget) searches and stays on Trade (unchanged).
- Bug fixed: `goBottomNabBarPage(5, …)` subscribed only depth, so after a Trade-side pick Details showed the
  new header with the old stock's time & sales / history / news. Index 1 and 5 now share
  `_subscribeQuoteFeeds` (tsm, tsb, news_hist) in navigation_mixin.dart.
- DSE/CSE: Details and Trade share `quoteTrade`; a search pick copies the search scope to it.
- Test: `test/modules/home/controllers/trade_search_selection_test.dart` (5). Without the fix 3 fail
  (DSE name pick, CSE name pick, icon target); the 2 guards (back to DSE, Details search) pass both ways.

## Performance + loaders (user request, same day; behaviour fixes approved by user)
- home_view: IndexedStack tabs `const` → a bare HomeController update() no longer rebuilds all six pages.
  Watch List hearts: `getFavoriteAllMarketData` now also updates `watchListUI`.
- Favourites tab: shown at once, then categories load (was waiting for the network call).
- NetworkUtil.checkInternetConnection: connectivity check instead of DNS lookup of example.com (19 call sites).
- Stuck loaders fixed: auth (10 handlers: `catch (e)` + snackbar), favourites with no tables (`.first` crash),
  search_watch_list (no-match spinner → empty state; `.first` crashes removed).
- Not fixed (reported): watchlist shimmer forever if the feed never fills; order_summary / user balance
  flags without timeout (no visible effect today).
- Tests: auth_controller_loading_test (2), network_util_test (3), fav_and_search_loader_test (4); without the
  fixes 7 of them fail (network "wifi" and "unavailable" pass on the old code too).

## Biometric review + 3 bug fixes (user approved the bug fixes only)
- FlutterFragmentActivity for arena, cssl, tkshares, fakhrul + new_app template; validate_apps checks it
  (Arena debug APK built OK).
- Drawer toggle: if the server refuses (`biometricActive` false) nothing changes locally, no logout.
- Owner of the device key recorded; password login by another user turns biometric off and drops the key.
  Old installs (no owner) unchanged until their next biometric login records it.
- Tests: biometric_controller_test (5), biometric_toggle_test (2), auth_controller_loading_test +2.
  Mutations: toggle fix removed → 2 fail; login wiring removed → 1 fails.
- Reported, not done: UX (cancel shows error, double error, button always shown, forced logout, typo,
  reused loader flag, availability race) and security (plain storage + backup, no crypto binding/rotation,
  hardcoded secret).

## Biometric multi-account: backend answers + step 0 (same day)
- Backend: one phone can hold keys of several users; same key on two users logs into the LAST one (live
  wrong-account risk); disable with null does not touch other phones; username = BO id (unique);
  password change does not revoke keys.
- User decisions: step 0 now; keep other accounts on password login (forgetIfOtherUser removed); max 3;
  label = masked BO id; secure storage together with multi-account.
- Step 0 done: `Helpers.newBiometricKey` on every enable, saved only after the server accepts it.
  Tests: biometric_toggle_test (3), biometric_controller_test (3), login test now expects "stays on".
  Mutation (reuse the old key) → "enable accepted" fails.
- Next: plan steps 2–7 (model + migration, per-account toggle, chooser, secure storage, UAT).

## Secure multi-account biometric (user: "best way without backend", keep old flow behind a flag)
- Flag `BiometricConfig.secureMultiAccount` (true). False = previous flow, code untouched.
- New: biometric_config.dart, models/biometric_account.dart, services/biometric_key_store.dart,
  auth/views/local_widgets/biometric_account_sheet.dart. Changed: biometric_controller, auth_controller,
  password_reset_controller, account_mixin (toggleSecureBiometric), custom_drawer, login_view,
  5 AndroidManifests (+ res/xml/data_extraction_rules.xml), validate_apps, pubspec (flutter_secure_storage
  ^10.0.0 → 10.3.4; 11.x blocked by new_version_plus/win32).
- Verified: analyze 0, validate 5/5, Arena debug APK builds; 45 new tests (key store 11, controller 16,
  toggle 6, login 8, sheet 4); mutations caught. Suite: same 12 pre-existing failures.
- Not verified: real Keystore/Keychain on phones (UAT step 7).

## /r-done (2026-11-22, mostafiz9900) — no task file in tasks/inprogress; work summarised here
Committed by the user as 4512b65 "biomatrice update only local" (all of the above). After that commit:
- Done: per-operation biometric prompts (fss 11.2), new_version_plus removed (UpdateController keeps the
  same force-update rule, tested), share_plus pinned 13.0.0, rooted/jailbroken handling (safe_device,
  location permissions removed, validate check), fingerprint before withdrawal request (5 min window).
- Watchlist → Details sometimes empty (user log, TK Shares): feed list empty during a market-socket
  reconnect made markerInfo clear the stock. Fixed in 4512b65 by passing the tapped `selectedMarket`
  (watchlist only). Same risk remains for Favourites / Top Share / Market / Search taps (not changed).
- Verified: analyze 0, validate 5/5, Arena Android debug APK + iOS (no codesign) build, merged manifest
  has no location permission and allowBackup=false; new tests: integrity/confirm 12, update 5, withdrawal 3
  (+ mutations). Suite: same 12 pre-existing failures.
- Uncommitted after 4512b65: withdrawal test fixes, docs, arena iOS Podfile.lock/pbxproj (pods), user's
  login hint text.

## Trade page: stock-name search on another exchange did not update Trade (user report)
- Cause 1 (the one the user hit): Trade on DSE, search page on CSE. The exchange-switch listener ran after
  the pick, cleared it and re-selected the previous stock's CSE listing (same ISIN) → old stock shown.
  Reproduced in a test (Expected 8, Actual 9). Fixed with explicit-pick tracking (navigation_mixin,
  quote_mixin, socket_mixin): switch that belongs to a pick keeps it; background re-selection aborts.
- Cause 2: market socket refresh empties marketList → pick not found. Every entry point now passes
  `selectedMarket` (Trade name search, search icon, Market search/treemap/sector, Favourites, Top Share,
  related items, portfolio, Buy/Sell dialog); the Trade path forwards it (it did not before).
- Fixed stale recent_search_service_test (used the Details/Trade scope instead of the search scope).
- Verified: analyze 0; trade_search_selection 9/9; mutations fail; suite 373 pass, 9 pre-existing fail.

## 2026-11-23 Details → Chart: candlesticks 3.0.1 (user request)
- New `ProCandlestickChart` (quote/views/local_widgets/pro_candlestick_chart.dart) replaces the Syncfusion
  `CandleSeriesChartsWidget` in the Chart tab (old file kept for revert). Timeframes 1m/5m/15m/30m/1H (live
  from time & sales) and 1D (daily history); zoom in/out, jump to latest; package crosshair/OHLC/volume.
- `CandleBuilder` (core/utils/helpers/candle_builder.dart): OHLCV buckets newest-first; skips trades with
  no price / other day (old chart drew 0-price candles).
- Package asserts with exactly 1 candle → shows that candle's OHLC instead (first trade / first hour).
- Fixed height inside a scroll view (Details header collapses on scroll).
- User saw "RenderFlex overflowed by 226 / 29 px" while scrolling Details: NOT reproduced from the chart
  (chart passes at 120/240/600 px); likely another Details widget → need the full first error block.
- Tests: candle_builder_test 6, pro_candlestick_chart_test 5. Suite before the last chart edits: 382 pass, 9 pre-existing.
- 2026-11-23 (cont.): Depth/News/Chart tabs no longer swipe (TabBarView NeverScrollableScrollPhysics) so
  the chart pans; price header (last, change %, H/L, timeframe); timeframe remembered (GetStorage
  `details_chart_timeframe`); "latest" animates. GetBuilders autoRemove:false (defensive; the earlier
  "controller deleted" was a test-harness effect of disposing GetMaterialApp, not a real bug).
  pro_candlestick_chart_test 7/7. Old Syncfusion chart file kept (not used).
- 2026-11-23 (cont.): candlesticks vendored at `third_party/candlesticks` (outside the workspace globs, so
  not a workspace member / not strict-analyzed) with 3 patches (OMS_PATCHES.md): prices always 2 decimals;
  candle duration = smallest recent gap; no time labels right of the latest candle (showed future months,
  e.g. December). Default timeframe 1m. Chart test 8/8 incl. axis label check (fails without the patch).
- 2026-11-23 (cont.): chart UX: floating "Latest" pill when scrolled into history (animates back),
  "Reset view" (default zoom + latest), LIVE dot + newest candle time on intraday, haptic on timeframe,
  header row shrinks (no overflow on narrow phones). Test 9/9 incl. drag → pill → back.
