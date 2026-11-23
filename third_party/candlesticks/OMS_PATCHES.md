# candlesticks 3.0.1 — OMS patched copy (BSD-3-Clause, see LICENSE)

Vendored from pub.dev `candlesticks 3.0.1` for the Details chart. Changes (search "OMS patch"):
1. `lib/src/utils/helper_functions.dart` `priceToString`: always 2 decimals (was 3–7 depending on size).
2. `lib/src/widgets/axis/time_axis.dart` `_candleDuration`: smallest gap among the newest 50 candles
   (the first gap alone could span a weekend / quiet hour).
3. `lib/src/widgets/axis/time_axis.dart`: no time labels right of the latest candle (showed future
   dates, e.g. next month).

Upgrading: copy the new version over this folder and re-apply the three patches.
