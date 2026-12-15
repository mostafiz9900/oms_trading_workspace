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

## Order price rule (2026-12-15, user decision)
- Not a Limit order (Market / Market At Based): **no price input** (the whole Price section is
  hidden, no price shown) and the order submits without a price (user, 2026-12-15).
  - BUY is sent at the **best buy price** (lowest ask), SELL at the **best sell price**
    (highest bid) from the market depth, **0 when the depth has none**. Web rule for BUY:
    `order_type !== 'LIMIT' && side === 'BUY' ? market_and_best_price : price`.
  - The reference-price version is kept commented in `orderConfirmSubmitted`.
  - `bestBuyPrice` / `bestSellPrice` getters sit above `orderConfirmSubmitted`; inside it
    `bestBuy` / `bestSell` are printed (`printLog`). With a confirm screen its price is
    sent (best price taken from this order's own depth when Buy / Sell was tapped, so a
    DSE↔CSE switch on the confirm screen cannot change it); without one, live best price.
  - Limit BUY and Limit SELL: price field shown, typed price sent (user, 2026-12-15: a
    short-lived "hide price on every Sell" was undone).
  - `autoOrderPrice` (double?) = same rule for the order value and the confirm screen;
    the order value follows live depth (`refreshMarketDepth` → `calculateTotal`).
  - Limit: price input shown, typed price sent (unchanged).
- Validity and Type are chosen and shown but NOT sent: `timeInForce: "0"` (Day)
  is hard-coded in trade_mixin and order_list_mixin (on hold, ask backend).
- Open-orders (Buy/Sell count) strip in the ID card is commented out (kept for later).

## Tests
- `test/modules/trade/views/trade_page_exchange_matrix_test.dart`: Trade page in
  dseOnly / cseOnly / dseAndCse (DSE and CSE): exact socket order JSON, ticks,
  depth, validation, non-Limit best-price rule, confirm-price snapshot, layouts (101). Mutation-checked.

## Changelog
- 2026-12-15: non-Limit orders: no price input; BUY best buy / SELL best sell from depth (0 if none); reference price commented out; best prices printed in `orderConfirmSubmitted`.
- 2026-12-15: Market BUY hides the price field and uses the reference price everywhere (form, total, confirm); exchange matrix tests (73); open-orders strip commented out.
- 2026-12-14: Trade user manual: info icons, EN/BN step-by-step guide (Bangla digits); texts proofread.
