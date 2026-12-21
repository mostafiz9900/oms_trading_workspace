---
name: oms-multi-exchange-trading
description: >-
  Domain rules and safety invariants for DSE-only, DSE+CSE, and CSE-only broker
  modes across Trade, Orders, Quote/Details, Watchlist, Search, and Market
  Depth in oms_trading_workspace. Use whenever editing order entry, order
  confirm/modify/cancel, exchange switching, market feeds, or stock navigation.
---

# OMS Multi-Exchange Trading & Order Safety

Every broker app configures its exchange mode in `apps/<house>/lib/src/house_profile.dart` via `ExchangeMode`:

| Mode | `AppConfig.hasBothExchanges` | `AppConfig.defaultExchange` | Market Feed Architecture |
| :--- | :--- | :--- | :--- |
| `ExchangeMode.dseOnly` | `false` | `StockExchange.dse` | `HomeController` own feed only (`CseMarketService` inactive) |
| `ExchangeMode.dseAndCse` | `true` | `StockExchange.dse` | DSE on `HomeController`; CSE on separate `CseMarketService` (Model B) |
| `ExchangeMode.cseOnly` | `false` | `StockExchange.cse` | `HomeController` own feed only (`CseMarketService` inactive) |

Always branch on `AppConfig.hasDse`, `AppConfig.hasCse`, `AppConfig.hasBothExchanges`, and `ExchangeService.currentFor(scope)` — **never** on house ID.

## 1. DSE Stability & Model B Feed Rules

- **DSE is live**: CSE-only logic must never run on `dseOnly` houses or alter DSE behavior when DSE is selected.
- **Feed access**:
  - Quote & Trade share `ExchangeScope.quoteTrade` (`HomeController.shownMarket`).
  - Independent screens read their own scope via `HomeController.marketFeedFor(ExchangeScope.<page>)`: `market`, `watchlist`, `favorites`, `portfolio`, `topShare`, `search`.
- **Scoped navigation to Details (index 1) or Trade (index 5)**:
  - Always pass `sourceScope: ExchangeScope.<page>` on both tap and long-press.
  - Always pass `selectedMarket: model` so Details/Trade render immediately without depending on a feed flush or `StorageService.read` race.
  - In `HomeNavigationMixin.goBottomNabBarPage`, call `_markExplicitQuoteSelection(targetExchange: targetExchange)` **before** `ExchangeService.select(..., scope: ExchangeScope.quoteTrade)` so a synchronous `ever` listener never runs `_resetQuoteForExchange()` and wipes the picked stock.
- **Company fundamentals (Details page)**:
  - Keep fetching non-blocking in the background (`loadCompany`), clear stale `company = null` immediately when switching to a different stock, track `isCompanyLoading`, and use a sequence counter (`_companyLoadSeq`) so slow responses never overwrite a newer stock.

## 2. Order Entry, Confirmation & Modification Invariants

- **Confirm screen snapshot immutability**:
  - Open `TradeConfirmOrders` only through `TradeConfirmOrders.open(...)` (`SingleOpenGuard` prevents stacked confirm pages on fast double-taps).
  - `OrderConfirmHolder` must snapshot `marketData`, `price`, `qty`, `disclosedQty`, `minQty`, `orderType`, `validity`, `sideType`, `exchange`, and `session`.
  - `TradeConfirmOrders` passes `confirmData: orderConfirm` into `orderConfirmSubmitted(...)` so live ticks, form edits, or exchange switches while the confirm screen is open cannot alter the submitted order. Keep `confirmData` optional for backward compatibility with direct callers/tests.
  - `TradeConfirmOrders` shows the `Exchange` row only when `AppConfig.hasBothExchanges` is `true` (hidden on `dseOnly` and `cseOnly`).
- **Pre-submit & controller validation (all 3 modes)**:
  - `marketData.orderBook != null`, `selectOrderType != null`, `selectType != null`, `selectValidity != null`.
  - `qty > 0`, `price > 0` (for new orders; replace/duplicate allow Market limit `0`), `qty <= 999,999,999` (`LengthLimitingTextInputFormatter(9)` + integer clamping in `updateQuantity`).
  - Reject `disclosedQty > 0 && qty < disclosedQty` and `minQty > 0 && minQty > qty`.
  - On CSE (`cseOnly` or `dseAndCse` with CSE active), require non-empty `userInfo.userDetail?.cseTraderCode`; otherwise block with `HomeState.cseTraderCodeMissingMessage`.
  - Order actions (`modify`, `cancel`, `duplicate`, `status`) must check `HomeState.canActOnOrder(order, scope: ...)` so cross-exchange actions are blocked on `dseAndCse`.
- **Single-flight order socket guard**:
  - Set `isOrderConfirmLoading = true` synchronously **before** any `await`.
  - Check network (`_orderNetworkAvailable()`), reconnect socket (wait <= 3s), send once, start 15s timeout, and **never** auto-resend on timeout.
- **Locked legacy behavior**:
  - Do **not** alter the non-LIMIT BUY `sendPrice` vs `tradPriceTextEditField` behavior without explicit user + backend approval (locked by `trade_mixin_test.dart`).
  - Keep `ZeroPriceInputFormatter` before the price digit filter on Trade and Modify price fields.

## 3. Trade & Market Depth UI Guidelines

- Do not use `ListView.builder(shrinkWrap: true)` inside `MarketDepthStickyDelegate`; render rows in a plain `Column` and cap expanded sticky height (`maxExpandedVisibleRows`) with an internal `SingleChildScrollView` only when rows exceed the cap.
- Keep `BankPercentageWidget` labels aligned with the rest of the app: `Vol:` -> `bdFormat(volume)`, `Val:` -> `croreFormat(val)`, `Trd:` -> `trades ?? 0`, and stock-picker price fill via `setInitialPrice(result.activePrice)`.
- Protect compact header rows (`TradeClientCodeWidget`, `_DividendInfo`) with `Flexible` + `TextOverflow.ellipsis` so 320px screens at 1.5x font scale never overflow.
