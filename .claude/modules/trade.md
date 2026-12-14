# Trade

## Layout
- `TradeWidget` (tab 5): `TradeClientCodeWidget` (ID / Pos / Bal / Guide) →
  `BankPercentageWidget` (live price card; tap name = search and stay on Trade) →
  pinned `MarketDepthStickyDelegate` (tap row = price) → `TradeOrderForm`;
  `TradeOrderBar` (order value + Buy/Sell) is the bottom bar.
- App bar search icon opens the picked share in Details (index 1), not Trade.

## User manual (help only, no order logic)
- `trade_guide_content.dart`: `TradeGuideTopic` + 10 steps, English and Bangla.
  `TradeGuideContent.bangla` (ValueNotifier) keeps the language while the app runs.
- `TradeGuideSheet.open({start})`: step-by-step guide (Back / Next, progress, EN | বাংলা).
  `TradeGuideSheet.openTip(topic)`: one step + "full guide" button.
- `TradeInfoIcon(topic)`: ⓘ next to Order type, Price, Quantity, Disclosed qty,
  Validity, Type, Min qty, Order value and the depth "Bid" header.
- Entry points: every ⓘ tip has "See the full step-by-step guide". The "Guide"
  button in the ID card is commented out by the user (2026-12-14); while the
  balance has not loaded, a "How to trade" link shows in its place.
- Text about the market (validity, park/unpark, order types) must stay correct:
  check with the broker before changing it.
- Tests: `test/modules/trade/views/trade_guide_test.dart`.

## Changelog
- 2026-12-14: Trade user manual: info icons, EN/BN step-by-step guide (Bangla digits); texts proofread.
