import 'package:material_ui/material_ui.dart';

import '../../../quote/views/local_widgets/quote_ui_helper.dart';
import 'trade_guide_content.dart';
import 'trade_guide_sheet.dart';

/// Small ⓘ next to a Trade label: tap for a short tip about [topic], with a
/// link to the full "How to trade" guide. The tap area is larger than the
/// icon so it is easy to hit.
class TradeInfoIcon extends StatelessWidget {
  const TradeInfoIcon({super.key, required this.topic, this.size = 14});

  final TradeGuideTopic topic;
  final double size;

  /// Key for tests: `TradeInfoIcon.keyFor(TradeGuideTopic.price)`.
  static Key keyFor(TradeGuideTopic topic) => Key('trade_info_${topic.name}');

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Help: ${TradeGuideContent.of(topic).titleEn}',
      child: GestureDetector(
        key: keyFor(topic),
        behavior: HitTestBehavior.opaque,
        onTap: () => TradeGuideSheet.openTip(topic),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
          child: Icon(
            Icons.info_outline_rounded,
            size: size,
            color: QuoteUIHelper.labelColor(context),
          ),
        ),
      ),
    );
  }
}
