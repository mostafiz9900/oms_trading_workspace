# 2026-12-14 Trade page user manual

Request: step-by-step user manual on Trade with info icons in useful places, so
any user can learn to search, pick a share, set price / quantity, switch Buy/Sell.
User asked to put the entry in the ID / value card, not the app bar.

Done (branch phase2, not committed yet):
- New: trade_guide_content.dart, trade_guide_sheet.dart, trade_info_icon.dart.
- Changed: trade_client_code_widget.dart (Guide button / How to trade link),
  trade_order_form.dart (`_Labeled.info`), trade_order_bar.dart (Order value ⓘ),
  market_depth_sticky_delegate.dart (Bid ⓘ).
- No order logic touched; info taps keep every form value (tested).
- Tests: trade_guide_test.dart (10). Full oms_shared: 631 pass, analyze 0 issues.

Open: guide texts for Market At Based and Park/Unpark are generic; confirm
wording with the broker. Bangla shows with the phone's system font.

Proofread (same day): English/Bangla rewritten for accuracy (Prev is yesterday's
close, Bid/Ask wording, IOC/FOK, Park/Unpark), Bangla digits in step numbers,
"আগের ধাপ" for Back. User commented out the ID-card Guide button and widened
the price-card name (bank_percentage_widget flex 12/8); the "with balance"
guide test was dropped to match.
