# Feature roadmap: page by page (2026-12-14)

View: a senior DSE/CSE market analyst looking at what a retail investor needs
at each step: see the market → pick a share → judge it → trade → track.
Plan only: nothing here is built. Live real-money app: every item needs the
user's OK before it changes UI or logic.

Effort: S ≈ 1–2 days · M ≈ 3–5 days · L ≈ 1–2 weeks.
API: ✅ data already in the app · 🟡 small backend change · 🔴 new backend data.

## What the app already has (not repeated below)
- Home/Market: DSEX/DS30/DSES index chart, treemap, sentiment ratio, top sectors
  (gainer, category), sector list, activity chart, marquee.
- Details: price chart + candles, VWAP, 52W range, EPS/NAV/dividend (Financials),
  market depth, Price Table, T&S Main/Business, news, related stocks.
- Watchlist / Favourites: groups, sort/filter, target-price alerts, notes,
  swipe to trade, pulse summary, news sheet.
- Trade: order form, depth, ID/Bal/Pos, step-by-step guide + info tips.
- Orders: list, summary, details, modify/cancel. Portfolio: positions,
  account summary. Funds: limit request, withdrawal request. Global search.

---

## 1. Home / Market (first screen: "what is the market doing?")
| # | Feature | Why it matters | Effort | API |
|---|---------|----------------|--------|-----|
| 1.1 | **Market status bar**: Pre-open / Open / Closed / Holiday + countdown to open/close | Most "order not executed" complaints come from trading when the market is shut | S | ✅ (session in feed) / 🟡 holiday list |
| 1.2 | **Market breadth strip**: Advance · Decline · Unchanged counts + turnover vs yesterday | The fastest read of market mood | S | ✅ |
| 1.3 | **Circuit hits**: shares at upper or lower circuit today (tap → Details) | DSE traders watch circuit stocks closely | S | ✅ (LTP vs Max/Min) |
| 1.4 | **Unusual volume**: today's volume ≥ 3× the 20-day average | Early signal of news / interest | M | 🟡 (20-day avg) |
| 1.5 | **52-week high / low today** list | Momentum and value hunters use it | S | ✅ (52W in data) |
| 1.6 | **My portfolio today** mini card (today's P/L, total value) for logged-in users | Personal first, market second | S | ✅ |
| 1.7 | Block trade list | Big-money moves | M | 🔴 |

## 2. Details (Quote): "is this share worth it?"
| # | Feature | Why | Effort | API |
|---|---------|-----|--------|-----|
| 2.1 | **Circuit range bar**: Min ◀ LTP ▶ Max with % to each limit | Shows instantly whether the price can still move | S | ✅ |
| 2.2 | **Category & settlement badge**: A/B/G/N/Z + "settles T+2 / Z: T+3", Spot market warning | Z and Spot rules surprise new investors (money/shares are blocked longer) | S | ✅ (category, market type) |
| 2.3 | **Your holding card**: qty, avg cost, unrealised P/L, saleable now | Decide using your own position | S | ✅ |
| 2.4 | **Valuation snapshot**: P/E vs sector P/E, P/NAV, dividend yield, with a plain colour hint (cheap / fair / expensive vs sector) | Turns raw numbers into a quick judgement (information, not advice) | M | ✅ / 🟡 sector P/E |
| 2.5 | **Depth imbalance meter**: total bid qty vs ask qty (buy / sell pressure %) | Reads the depth for the user | S | ✅ |
| 2.6 | **Corporate actions**: record date, AGM, dividend declared, with a reminder | Missing the record date is a common loss | M | 🔴 (or from news parsing 🟡) |
| 2.7 | **Price / % / volume alert** from Details (one tap) | Favourites have target alerts; make them reachable here | S | ✅ (local) |
| 2.8 | Compare two shares (price, P/E, EPS, dividend side by side) | Common question before buying | M | ✅ |

## 3. Watchlist / Favourites
| # | Feature | Why | Effort | API |
|---|---------|-----|--------|-----|
| 3.1 | **Columns of your choice**: LTP, %chg, volume, 52W position, P/E | Every trader reads a list differently | M | ✅ |
| 3.2 | **Tags in rows**: "near circuit", "volume spike", "record date soon" | Spot what needs attention without opening each share | M | ✅ / 🟡 |
| 3.3 | **% move and volume alerts** (not only target price) | "Tell me when GP moves 3%" | M | ✅ local / 🟡 push |
| 3.4 | Server-side alerts (fire even when the app is closed) | Local alerts stop when the OS kills the app | L | 🔴 |

## 4. Trade
| # | Feature | Why | Effort | API |
|---|---------|-----|--------|-----|
| 4.1 | **Pre-trade checks before Buy/Sell**: price outside Min–Max, amount > balance, qty > saleable, tick size, Z/Spot warning, shown in red under the field | Stops bad orders before they reach the exchange; today errors come after submit | M | ✅ |
| 4.2 | **Fee and net amount**: "Order 25,000 + fee ≈ 75 = 25,075 BDT" | New users don't know about commission and charges | S | 🟡 (rate per house in broker_config) |
| 4.3 | **Quick quantity**: 25% / 50% / Max of balance (Buy), All saleable (Sell) | The most common manual calculation | S | ✅ |
| 4.4 | **Price shortcuts**: Best Bid · LTP · Best Ask buttons | Faster than typing or scrolling the depth | S | ✅ |
| 4.5 | **Recent orders → trade again** (same share, price, qty) | Repeat traders do this daily | S | ✅ |
| 4.6 | Biometric confirm for large orders (setting) | Trust and safety for a real-money app | M | ✅ |

## 5. Orders
| # | Feature | Why | Effort | API |
|---|---------|-----|--------|-----|
| 5.1 | **Status filters**: Open · Partially filled · Filled · Cancelled · Rejected | Long lists are hard to scan | S | ✅ |
| 5.2 | **Status timeline** in details: Placed → Accepted → Partial → Filled | Shows exactly where the order is | M | ✅ / 🟡 |
| 5.3 | **Plain reject reasons** ("Price above circuit limit" instead of codes) | Users can fix and retry | S | ✅ (map codes) |
| 5.4 | Daily trade summary / contract note (PDF share) | Users ask brokers for this every day | M | 🔴 |

## 6. Portfolio
| # | Feature | Why | Effort | API |
|---|---------|-----|--------|-----|
| 6.1 | **Today's P/L vs total P/L** on top | The two numbers everyone wants first | S | ✅ |
| 6.2 | **Sector allocation** chart + concentration warning (e.g. > 40% in one sector) | Basic risk awareness | M | ✅ |
| 6.3 | **Saleable vs total explained**: "200 shares, 150 saleable, 50 unlocking on <date> (T+2)" | The most common Portfolio confusion | M | ✅ / 🟡 (matured dates) |
| 6.4 | Portfolio vs DSEX (% return since a date) | "Am I beating the market?" | M | 🟡 |
| 6.5 | Realised P/L and dividend income | Year-end and tax view | L | 🔴 |
| 6.6 | Portfolio statement PDF (share / save) | pdf package is already in the app | M | ✅ |

## 7. Search
| 7.1 | Filters by category (A/B/G/N/Z), sector, gainer/loser | Find shares by type, not only by name | S | ✅ |
| 7.2 | **Screener**: P/E < x, dividend yield > y, near 52W low, volume spike | The biggest analysis feature missing | L | ✅ / 🟡 |

## 8. Funds, account, notifications
| 8.1 | Limit / withdrawal request **status tracking** + history | Users call the broker to ask "is it done?" | M | 🟡 |
| 8.2 | Deposit info: broker bank accounts / MFS, copy button | Money in is step one | S | 🟡 (per house config) |
| 8.3 | Notifications: categories (order, alert, news, system), unread badge, tap → the share or order | Notifications become actions | M | ✅ / 🟡 |
| 8.4 | In-app **account deletion** request | Google Play / App Store requirement | S | 🟡 |
| 8.5 | Bangla for Trade, Orders and Portfolio (localization package exists) | Wider reach | M | ✅ |

## 9. Education and compliance
| 9.1 | Glossary (LTP, circuit, T+2, IOC/FOK, category) linked from info icons | Reuse the Trade guide pattern | S | ✅ |
| 9.2 | Market holiday calendar | Plan trades and withdrawals | S | 🟡 |
| 9.3 | BSEC risk disclosure on first trade | Regulatory hygiene | S | ✅ |

## Quick fixes found during the review
- Tab typos: "Account Summery" / "Order Summery" → "Summary" (Portfolio).
- `watch_list_widget.dart` is on the old version (1d8bcde); decide whether to restore HEAD.

---

## Suggested order
**Phase 1: 2–3 weeks, no backend** (biggest value per day)
1.1 market status · 2.1 circuit bar · 4.1 pre-trade checks · 4.3 quick qty ·
4.4 price shortcuts · 2.3 holding card · 5.1 order filters · 5.3 plain reject
reasons · 6.1 today vs total P/L · typo fixes.

**Phase 2: 3–4 weeks, small backend / config**
4.2 fees (rate per house) · 1.2/1.3/1.5 market lists · 2.2 category/settlement ·
6.3 saleable explained · 8.1 request tracking · 8.3 notification deep links ·
8.4 account deletion · 8.5 Bangla.

**Phase 3: analytics (needs data from the backend)**
7.2 screener · 2.4 valuation · 2.6 corporate actions · 3.4 server alerts ·
6.4/6.5 benchmark and realised P/L · 5.4 contract note.

## Rules for building any of this
- Exchange-aware (DSE / CSE / both) via `AppConfig.hasDse/hasCse`, never the house id.
- Analysis is information, not advice: neutral wording, no "buy/sell" calls.
- Pre-trade checks warn; the exchange stays the final judge (don't block orders the
  server would accept unless the user agrees).
- Tests per feature (widget + controller), 0 analyzer issues, 320 px / 1.5x font.
