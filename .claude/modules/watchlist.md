# Watchlist

## Data and navigation
- `WatchListController` filters the active watchlist exchange feed.
- Tapping a listing opens Details on that page's exchange and passes the tapped
  `MarketModel` through Home navigation. This avoids losing the selection while
  the quote feed is refreshing; other navigation callers may resolve by ID.

## Changelog
- 2026-11-22: Preserve the tapped listing when opening Details during feed refresh.
