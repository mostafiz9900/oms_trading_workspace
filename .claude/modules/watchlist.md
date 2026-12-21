# Watchlist

## Data and navigation
- `WatchListController` filters the active watchlist exchange feed.
- Tapping a listing opens Details on that page's exchange and passes the tapped
  `MarketModel` through Home navigation. This avoids losing the selection while
  the quote feed is refreshing; other navigation callers may resolve by ID.

## Changelog
- 2026-11-22: Preserve the tapped listing when opening Details during feed refresh.
- 2026-12-14: Fix: after logout + login, tapping a watchlist row did nothing (no
  error). `WatchListController` (put by the view, so not deleted with the Home
  route) kept the closed HomeController. `homeCon` now follows
  `HomeController.live`. Test: `test/modules/watchlist/controllers/watchlist_relogin_test.dart`.
- 2026-12-14: Long-press Buy/Sell dialog commented out (user request) in Watchlist
  list + grid, Favourites (and its now-unused common_market_logic import) and
  Top Share. `MarketDialogHelper.showBuySellDialog` kept; uncomment to restore.
