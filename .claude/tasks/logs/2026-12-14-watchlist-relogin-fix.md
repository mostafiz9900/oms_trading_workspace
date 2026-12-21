# 2026-12-14 Watchlist tap does nothing after re-login

Symptom: fresh app start OK; after logout + login, tapping a watchlist row did
not open Details, no error.

Cause: WatchListController is put by WatchListWidget.build, outside HomeBinding,
so getxify keeps it when the Home route goes. Its `final homeCon =
Get.find<HomeController>()` kept the closed HomeController; navigation went to it.

Fix:
- `HomeController.live` (static): live instance or null, never instantiates the
  fenix lazy factory (no Home/sockets created on Login).
- Getter following `live` (fallback: last one) in WatchListController,
  PositionController, SearchWatchListController, LimitRequestController,
  OrderSummaryController, HistoricalVolumeController.
- `PositionController.clearForLogout()` (socket closed + holdings dropped), called
  from manual logout (account_mixin `_clearLocal`) and session expiry
  (token_controller `_clearSession`, was `closeWebSocket()`).
- Tests: watchlist_relogin_test.dart (3, fails on old code); search_watch_list
  fake gets `isClosed`. Full oms_shared: 633 pass, analyze 0 issues.
