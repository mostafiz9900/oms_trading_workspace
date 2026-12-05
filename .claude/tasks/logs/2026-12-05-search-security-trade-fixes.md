# Search, security, tests and Trade fixes — 2026-12-05

Branch **`fix/search-security-tests`** (from `feature/flutter-3.50-migration` @ `7f54393`), pushed to
origin. Not merged anywhere yet; next step is a PR to `dev` (offered, not asked yet).
Final state: `make check` green — 0 analyzer issues in 10 packages, 447 tests pass (~21 s).

## Commits (oldest first)
| Commit | What | User request |
|---|---|---|
| `777a704` | Global search: `SingleOpenGuard` — fast taps open one search screen; no repeated full-list work | "GlobalSearchScreen fast click e slow/hang" |
| `f66aa82` | OWASP C-1: `token` stripped from `userInfo` before GetStorage, old copies scrubbed in `initSecure()`; orders never sent with qty 0 (new, replace, duplicate) | "C-1 fixed koro, qty 0 order jeno na hoy" |
| `deb68c4` | Test suite repaired: no hang (static secure-write `_queue` nullable, reset to null), 63 failures → 0 | "2 number: hanging + failing tests" |
| `bb9522f` | Lint: removed unused `_formatDate` / `_dateField` | "use na hole muche deo" |
| `56b27e1` | cseOnly house: orders use the CSE feed/session (`_cseFeedApart` check) — latent bug | "ok" |
| `84f4d69` | Fast taps on Trade: one Confirm screen (`TradeConfirmOrders.open`), success pops back to the existing Home (`_backToHome`), error snackbars not queued (same text 3 s skipped, other text replaces) | live report: many alerts / hang on back after 2 taps |
| `4b8a01d` | Price 0 / 0.0 / 0.00: Buy button says "Input price", `orderConfirmSubmitted` refuses (new orders only); `ZeroPriceInputFormatter` — a digit typed into 0.00 replaces it | user report |

Details and test pitfalls for the last two: `.claude/memory/gotchas.md`
("fast repeated taps", "price 0 / 0.00"). Audit reports: `2026-12-01-owasp-mobile-security-audit.md`,
`2026-12-05-owasp-recheck.md`.

## Decisions made with the user
- Price 0 is blocked for **new** orders of every type (Limit, Market, Market At Based); **not** in
  replace / duplicate (a Market order can carry limit 0 there). Ask before changing that.
- `activePrice` (close → last → reference) left as is; it is why the field can be pre-filled 0.00.

## Open / next
- [ ] Check on a real device (UAT): double-tap Buy (success and error), price 0.00 typing and Buy
- [ ] PR `fix/search-security-tests` → `dev` (only when the user asks)
- [ ] Backend suggestion: idempotent orders (client order id) — the only full duplicate guard
- [ ] Not started, need input: TLS pinning (SPKI hashes), FLAG_SECURE (product decision),
      Firebase project per house, WS token in header (backend)
- Never commit: `.DS_Store`, the deleted `.idea/runConfigurations/*.xml`, `apps/*/env/*.json`
