# Task: Trade page stock-name search on another exchange did not update Trade
**Added By**: mostafiz9900 (reported in session, no todo file)
**Date Added**: 2026-11-22
**Priority**: 🔴 High (live trading screen)
**Module**: home (navigation_mixin, quote_mixin, socket_mixin, market_depth_mixin), trade, watchlist, market, top_share, portfolio, global_widgets
**Assigned To**: mostafiz9900
**Completed By**: mostafiz9900
**Completed Date**: 2026-11-22
**Commits**: `4512b65` (watchlist `selectedMarket`, biometric v2), `1d8bcde` (this fix)

## Acceptance Criteria
- [x] Trade on DSE, search page on CSE, CSE stock picked from the Trade stock-name search → Trade shows that stock (not the previous stock's CSE listing)
- [x] A pick during a market-socket refresh (feed list empty for a moment) still switches Trade / Details
- [x] Plain DSE/CSE switch on Details/Trade (no pick) behaves as before
- [x] Every jump to Details/Trade passes the tapped stock (`selectedMarket`)
- [x] Tests reproduce both causes and fail without the fix; `make analyze` 0 issues
- [ ] Checked on a phone (TK Shares, dual-listed stock e.g. GP / BATBC) — UAT

## Summary
- Cause 1: the exchange-switch listener (GetX `ever`) runs after the pick. It cleared the pick and
  re-selected the previous stock's listing on the new exchange (same ISIN). Fixed with explicit-pick
  tracking: `_markExplicitQuoteSelection` in `goBottomNabBarPage`, `_switchIsPartOfPick` in
  `reloadMarketForExchange` (skip reset + re-selection), `_quoteSelectionEpoch` aborts background
  re-selections that started before the pick.
- Cause 2: `_resetMarketState` empties `marketList` on a market-socket refresh, so `markerInfo` could not
  find the stock. All entry points pass `selectedMarket`; the Trade path now forwards it.
- Also: stale `recent_search_service_test` fixed (used the Details/Trade scope instead of the search scope).
- Tests: `trade_search_selection_test.dart` 9/9 (incl. "switch re-selection never overrides the picked
  stock": Expected 8 / Actual 9 before the fix). Suite: 373 pass, 9 pre-existing failures (were 12).

## Follow-ups (not part of this task)
- 9 pre-existing test failures: `trade_mixin_test` CSE order requests (5), `clickable_marquee_text_list_test`
  (2), `dse_kept_on_switch_test` Favourites redraw (1), `trade_input_stress_test` (1).
