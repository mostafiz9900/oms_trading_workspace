# Watchlist Details Navigation

- **Issue**: Tapping a watchlist item opened the Details tab but could leave its selected instrument blank during an exchange/feed refresh.
- **Cause**: Details re-resolved the order-book ID from the currently displayed quote list, which may be stale or temporarily empty.
- **Fix**: Pass the tapped `MarketModel` through watchlist navigation and use it as the immediate Details selection; ID lookup remains the fallback for other callers.
- **Validation**: `fvm flutter test test/modules/home/controllers/trade_search_selection_test.dart test/global_widgets/common_market_logic_test.dart` and targeted `fvm dart analyze` both passed from `packages/shared/oms_shared`.
