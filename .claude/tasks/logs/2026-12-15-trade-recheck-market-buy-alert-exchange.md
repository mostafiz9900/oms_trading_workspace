# 2026-12-15 Trade page recheck, Market BUY price, order-alert exchange

Branch: phase2 (not committed yet)

## Done
- Trade page exchange matrix tests (73): dseOnly, cseOnly, dseAndCse on DSE and on CSE.
- #2 Market / Market At Based BUY: price field hidden, "Reference price X" shown,
  order value, confirm screen and sent price all use `marketBuyPrice` (reference).
  Guide text (EN/BN) gets one line about it. Sending logic unchanged.
- #5 Order alert → stock opens on its own exchange (`goBottomNabBarPage(targetExchange:)`),
  only on dseAndCse houses. Tests: test/modules/order_alert/order_alert_exchange_test.dart (mutation-checked).
- #3 DSE stale depth: proven by test, not fixed (see gotchas).
- #4 price reset on Trade tab entry: user says keep. #6, #7: on hold.

## Results
- oms_shared: 735 passed, 2 skipped; analyze --fatal-infos clean.

## Later the same day
- Market At Best (user: show + send): BUY best ask, SELL best bid from depth; dl..dh guard; live update; confirm price is sent.
- Send-price rule moved into `orderSendPrice` above `orderConfirmSubmitted` (same behaviour).
- Matrix 97 tests; full suite 759 passed, 2 skipped. trade_input_stress_test failed twice in full runs under load,
  not reproduced in 8 full + 9 solo/parallel runs.
- Correction (user): best prices only computed + printed in orderConfirmSubmitted; the depth-based
  show/send was undone. refreshMarketDepth back to HEAD. Matrix 81, full suite 743 passed, 2 skipped.
- Final (user): non-Limit BUY sends bestBuy (lowest ask) or 0; reference code commented. The editor had saved an
  old buffer over trade_mixin.dart; rebuilt on top of it (user's JS comment kept). Two old tests updated to the
  new rule. Matrix 85, full suite 748 passed, 2 skipped. Mutation-checked.
- Final 2 (user): non-Limit = no price input/display; SELL sends best sell (highest bid) or 0, BUY best buy or 0.
  Matrix 93, full suite 757 passed, 2 skipped.
- Final 3 (user): Limit BUY and SELL keep the typed price (the "hide price on every Sell" try was undone).
  Non-Limit sends the confirm-screen price (best price at Buy/Sell tap, own depth); safety test found that a
  live best price at send time could use the other exchange's depth after a DSE↔CSE switch.
  Full suite 765 passed, 2 skipped; mutation-checked.
