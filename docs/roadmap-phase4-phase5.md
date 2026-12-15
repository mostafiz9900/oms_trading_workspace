# Stock Market Pro Roadmap — Deferred Phase 4 & Phase 5 Handoff

> **Status Snapshot (2026-12-15, branch `phase2`)**
> - **Phase 1 — Live Quality & Quick Wins:** ✅ Completed & pushed
> - **Phase 2 — Trade Execution Superpowers:** ✅ Completed & verified (`%` allocation chips, Sell P&L / Buy Avg-Down preview, Intraday + Open Orders strip, Confirm impact, AppBar `?` guide)
> - **Phase 3 — Portfolio & Orders Pro:** ✅ Completed & verified (Position search/sort/sector bar, Order List status/side filters & compact `Exec X/Y` progress bar, Modify `qty > filledQty` enforcement for BUY & SELL, Account Summary Net Worth + Day/Realized P&L, Order Summary search/sort/tap-to-Details, Order Details Hero + rejection banner + missing fields)
> - **Phase 4 — Market & Top Share Scanners:** ⏸️ Deferred — ready to start anytime (100% Frontend-Only)
> - **Phase 5 — Quote Details Decision Desk:** ⏸️ Deferred — ready to start anytime (100% Frontend-Only)
> - **Phase 6 — Backend Collaboration:** ⏸️ Future backlog (needs OMS backend / FCM)

---

## How to Resume Later

In any future session, simply say:
> **"Read `docs/roadmap-phase4-phase5.md` and start Phase 4 step by step."**
> *(or `"Start Phase 5 step by step."`)*

---

## Live-App Guardrails & User Preferences to Preserve

1. **Multi-Exchange Safety (`ExchangeMode.dseOnly`, `ExchangeMode.dseAndCse`, `ExchangeMode.cseOnly`)**:
   - Scope every Market / Top Share / Quote view to its `ExchangeScope` (`market`, `topShare`, `quoteTrade`, `portfolio`).
   - Hide exchange badges/rows when `!AppConfig.hasBothExchanges`.
   - Always pass explicit `sourceScope` and `selectedMarket` when navigating to Quote/Details (`goBottomNabBarPage(1, ...)`).
2. **Balance & Order Invariants**:
   - `userBalanceData.amount` **already includes** `intradayAmount` when intraday (`WIB`) is enabled — never add `intradayAmount` on top.
   - Order Modify (`order_form_dialog.dart` & `order_list_mixin.dart`): prefills total `sentQty` and enforces `qty > filledQty` (e.g. `400` filled → minimum allowed `401+`) for both BUY and SELL.
   - Never alter order JSON payloads or `apps/*/env/prod.json`; never commit `apps/.DS_Store`.
3. **UI Style & Intentionally Disabled Toggles (Easy to Re-Enable Later)**:
   - Keep cards compact, tight vertical gaps, Dark & Light theme-safe, zero overflow at `320px` width.
   - **Order Details Quick Actions** (`Modify`, `Cancel`, `Duplicate`, `Open Quote`) in `packages/shared/oms_shared/lib/app/modules/orders/views/order_details_view.dart` — intentionally commented out for now.
   - **Position Tab Invested / Day P&L / Realized strip** in `packages/shared/oms_shared/lib/app/modules/portfolio/views/local_widgets/position_tab_widget.dart` — intentionally commented out for now (Account Summary still displays Day P&L & Realized P&L).
   - **Order List Progress Bar** in `order_history_widget.dart` — displays `Exec X/Y` only (no duplicate `%` since `order.execution` already shows `%` above it).
   - **Trade Client Code** (`trade_client_code_widget.dart`) — keeps user's clean numeric format on `Bal:` / `Intra:` (no `'BDT '` prefix).
4. **Workflow Preference**:
   - Implement **one step at a time**, verify with `fvm flutter analyze` + targeted tests, and wait for `"next"` between steps.

---

## Phase 4 — Market & Top Share Scanners (100% Frontend-Only)

**Goal:** Turn the Home Market Overview and Top Share screens into an instant DSE/CSE discovery & morning-scan desk using live `MarketModel` and `IndexModel` fields already in memory.

### Step 4.1 — Market Scanners Strip (`market_widget.dart`)
- **Files:** `packages/shared/oms_shared/lib/app/modules/market/views/market_widget.dart` + pure helper service/calculator.
- **Features (computed from active `ExchangeScope.market` `marketList`):**
  - **Upper Circuit (`UC`)** & **Lower Circuit (`LC`)**: stocks at or near `dh` / `dl` circuit limits.
  - **Volume Spike (`RVOL > 2x`)**: `volume / month1AvgVol >= 2.0` (with `month1AvgVol > 0`).
  - **52W High / 52W Low Breakout**: `last >= wk52High` or `last <= wk52Low`.
- **UX:** Compact horizontal scanner pills showing live counts (`UC (4)`, `LC (2)`, `Vol 2x+ (7)`, `52W High (3)`). Tapping a pill opens a clean bottom sheet or navigates to the matching Top Share scanner tab.

### Step 4.2 — Uncomment & Polish `ProSectorHorizontalList`
- **Files:** `packages/shared/oms_shared/lib/app/modules/market/views/market_widget.dart`, `sector_horizontal_list.dart`, `sector_details_view.dart`.
- **Features:** Re-enable the existing `ProSectorHorizontalList` (already backed by `SectorDataModel` 1D/1W/1M/6M/1Y & drill-down `SectorDetailsView`), tighten vertical spacing, verify Dark/Light contrast, 320px width, and multi-exchange scoping (`dseOnly` / `dseAndCse` / `cseOnly`).

### Step 4.3 — Clickable Marquee → Jump to Stock Details
- **Files:** Market marquee widget used in `market_widget.dart`.
- **Features:** Tapping a ticker on the marquee opens that stock's Quote/Details page via `goBottomNabBarPage(1, ob, sourceScope: ExchangeScope.market, selectedMarket: stock)` instead of only pausing scroll.

### Step 4.4 — Live Market Session Status + Not-Traded (`nt`) Count + Live Alert Badge
- **Files:** `market_widget.dart`, `market_index_controller.dart`.
- **Features:**
  - Surface `IndexModel.nt` (Not-Traded count) alongside `Adv / Dec / Unch`.
  - Add a compact live session status pill (`Market Open` / `Pre-Open` / `Closed` with countdown during open hours, timezone-safe for `Asia/Dhaka` / UTC+6).
  - Verify top notification bell badge reflects live unread count from `HomeController.orderAlertsList` instead of hardcoded `0`.

### Step 4.5 — Top Share Pro Scanners & Filters (`top_share_view.dart`)
- **Files:** `packages/shared/oms_shared/lib/app/modules/top_share/views/top_share_view.dart` (and controller/helper).
- **Features:**
  - New scanner tabs (100% from `MarketModel`):
    - **Volume Spike** (`volume / month1AvgVol`)
    - **Upper Circuit** (`last >= dh`)
    - **Lower Circuit** (`last <= dl`)
    - **52W High** & **52W Low**
    - **High Buy Pressure** (`buyPending > sellPending`)
  - Compact filter chips: **Board (`All / Main / SME`)** and **Category (`A / B / N / Z`)**.
  - Inline quick search + rubber-band swipe Buy/Sell (`FavSwipeTradeTile` if desired).
  - Verify `customAbsoluteChange` (`ch1w/ch2w/ch1m/ch6m/ch1y`) matches non-Daily periods.

### Phase 4 Verification
- `cd packages/shared/oms_shared && fvm flutter analyze` (0 issues)
- Unit + widget tests for scanner calculations, multi-exchange switching (`dseOnly` / `dseAndCse` / `cseOnly`), 320px Dark & Light rendering, and full `fvm flutter test`.

---

## Phase 5 — Quote Details Decision Desk (100% Frontend-Only)

**Goal:** Turn Stock Details / Quote into a complete trader decision desk combining live holdings, order flow, valuation, technical indicators, and price alerts.

### Step 5.1 — "My Position & Open Orders" Mini Card on Details
- **Files:** `packages/shared/oms_shared/lib/app/modules/quote/views/quote_widget.dart` / `quote_top_details_section.dart`.
- **Features:**
  - When logged in and holding the viewed stock (matching `PositionController` by ISIN/symbol on active `ExchangeScope.quoteTrade`), show a compact card: `Pos (Saleable)`, `Avg Cost`, `Unrealized P&L (৳ & %)`, and `Intraday Buy/Sell` (if non-zero).
  - If there are working open orders for this stock on the active exchange, show a compact `"Open Orders (N)"` row tapping into Orders / Modify.

### Step 5.2 — Price Target & Personal Note Shortcut on Details
- **Files:** `quote_top_details_section.dart`, reusing `FavTargetNoteStore`, `FavTargetNoteSheet`, and `FavTargetAlertService`.
- **Features:**
  - Re-enable the alert/target icon on Quote Details (with auth guard if logged out).
  - Allow setting/editing Buy Zone (`<=`), Target Sell (`>=`, default `LTP + 10`), and Personal Note directly from Stock Details, and show a subtle active target pill when set.

### Step 5.3 — VWAP, Bid-Ask Spread & Relative Volume (`RVOL`) Signal Strip
- **Files:** `quote_top_details_section.dart` + pure helper.
- **Features (all already on `MarketModel`):**
  - **VWAP Signal:** `"Above VWAP (+1.4%)"` / `"Below VWAP (-0.8%)"` when `vwap > 0`.
  - **Live Spread:** `ask - bid` (and `%` spread) when `bid > 0 && ask > 0`.
  - **Relative Volume (RVOL):** `volume / month1AvgVol` (e.g. `2.4x Avg`) when `month1AvgVol > 0`.

### Step 5.4 — Toggleable Technical Indicators on `ProCandlestickChart`
- **Files:** `packages/shared/oms_shared/lib/app/modules/quote/views/local_widgets/pro_candlestick_chart.dart` + pure math helper.
- **Features (computed client-side from existing OHLC candle list):**
  - Compact toggle chips above chart: `MA20`, `MA50`, `EMA9`, `BB` (Bollinger Bands 20, 2σ), `RSI(14)`.
  - Ensure smooth pan/zoom, zero lag on live ticks, clean legend values, and Dark/Light readability.

### Step 5.5 — Valuation Snapshot & Price Table `Change %` Column
- **Files:** `quote_top_details_section.dart`, `price_table_tab_widget.dart`.
- **Features:**
  - Surface **`P/NAV`** (`LTP / nav`) and **`P/E vs Sector Median`** (computed across `marketList` peers in same sector) alongside existing fundamentals & growth badges.
  - Add visible **`Change %`** column (`HistoricalVolume.priceChangePercent`, already on model!) to `PriceTableTabWidget`.

### Phase 5 Verification
- `cd packages/shared/oms_shared && fvm flutter analyze` (0 issues)
- Unit tests for VWAP/RVOL/Spread, MA/EMA/BB/RSI math, P/NAV & sector median P/E; widget tests for 320px Dark & Light modes and multi-exchange switching; full `fvm flutter test`.

---

## Phase 6 — Backend Collaboration Backlog (Needs Server API)
- Killed-app / background server-side Price Target push alerts (FCM + server alert table)
- Stop-Loss / Bracket / GTD order types (FIX gateway support)
- Server-persisted Watchlist drag-to-reorder (`FavMarketResponse.order`)
- Multi-month Realized P&L / Tax Ledger statement PDF & Corporate Action calendar
- DSE Block Market daily summary & FII/Institutional net flow feed
