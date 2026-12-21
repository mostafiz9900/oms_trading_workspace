# Task: Search hang, OWASP C-1, test suite, Trade fast-tap and price-0 fixes
**Added By**: mostafiz9900 (reported in session, no todo file)
**Date Added**: 2026-12-05
**Priority**: 🔴 High (live order screens + security)
**Module**: global_search, auth/storage, home (trade_mixin, order_list_mixin, home_state), trade, orders, core/utils/helpers, tests
**Assigned To**: mostafiz9900
**Completed By**: mostafiz9900
**Completed Date**: 2026-12-05
**Branch**: `fix/search-security-tests` (pushed, not merged)
**Commits**: `777a704`, `f66aa82`, `deb68c4`, `bb9522f`, `56b27e1`, `84f4d69`, `4b8a01d`, `f18f284` (memory)

## Acceptance Criteria
- [x] Fast taps open one GlobalSearchScreen, no hang
- [x] Session tokens not stored inside `userInfo` (OWASP C-1); old copies scrubbed
- [x] No order sent with qty 0 (new, replace, duplicate)
- [x] Full test suite runs to the end with no failures and no hang
- [x] cseOnly house sends orders with the CSE feed/session
- [x] Fast Buy taps open one Confirm screen; success returns to the one Home; Back does not hang
- [x] Repeated errors do not queue one alert per tap
- [x] Price 0 / 0.0 / 0.00 stops a new order; a digit typed into 0.00 replaces it
- [x] Tests fail without each fix (mutation-checked); `make check` green (0 issues, 447 tests)
- [ ] Checked on a phone (Benemoy UAT): double-tap Buy (success + error), price 0.00 typing and Buy
- [ ] PR to `dev`

## Summary
Full detail per commit, decisions and open items: `.claude/tasks/logs/2026-12-05-search-security-trade-fixes.md`.
- `SingleOpenGuard` (one open at a time) for search and the Trade Confirm screen.
- `_backToHome()`: `Get.until` the existing Home, else `offAllNamed` (old `offNamed` left a stale confirm behind Home).
- `Helpers.snackbarForErorr2`: same text within 3 s skipped, other text replaces the one on screen.
- Price: Buy button needs price > 0; `_orderPriceValid` in `orderConfirmSubmitted` (new orders only —
  replace/duplicate unchanged because Market orders can carry limit 0); `ZeroPriceInputFormatter` on
  the Trade and modify-dialog price fields.
- Test pitfalls logged in `.claude/memory/gotchas.md`; two-PC workflow in `.claude/memory/rules.md`.

## Follow-ups (not part of this task)
- Backend idempotent orders (client order id); TLS pinning; FLAG_SECURE; Firebase per house; WS token in header.
