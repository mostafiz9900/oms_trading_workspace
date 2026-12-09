import '../../../../global_widgets/info_tooltip_icon.dart';

import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/helpers/formatter_helper.dart';
import '../../../../core/utils/helpers/hex_color.dart';
import '../../../../core/values/space.dart';

// ==========================================
// ==========================================
class QuoteUIHelper {
  /// StockNow-style soft muted label color shared across Classic and Pro quote
  /// views (`#9BA0A5` light / `#AEAEB2` dark from app theme `labelSmall`).
  static Color labelColor(BuildContext context) =>
      Theme.of(context).textTheme.labelSmall?.color ??
      (context.isDark ? const Color(0xFFAEAEB2) : const Color(0xFF9BA0A5));

  /// Theme-aware trading green/red accents so both light & dark modes stay crisp.
  static Color positiveColor(BuildContext context) =>
      context.isDark ? const Color(0xFF22C55E) : const Color(0xFF16A34A);

  static Color negativeColor(BuildContext context) =>
      context.isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);

  static Widget buildSingleItem(
    BuildContext context,
    String period,
    String value,
    Color? color,
  ) {
    final textTheme = Theme.of(context).textTheme;
    return SizedBox(
      width: 50,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            period,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.labelSmall,
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodySmall?.copyWith(
              color: color ?? context.textColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }

  static Widget buildPerformanceItem(
    BuildContext context,
    String period,
    String value, {
    double? width = 62,
    Color? valueColor,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          period,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textTheme.labelSmall?.copyWith(color: labelColor(context)),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: textTheme.bodySmall?.copyWith(
            color: valueColor ?? context.textColor,
            fontWeight: FontWeight.w600,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
    if (width == null) return content;
    return SizedBox(width: width, child: content);
  }

  static Widget buildPerformanceItemWithTooltip(
    BuildContext context,
    String period,
    String value, {
    double? width = 62,
    required bool showInfo,
    required String infoText,
    bool formatAsCrore = true,
    Color? valueColor,
  }) {
    final textTheme = Theme.of(context).textTheme;
    final displayText = formatAsCrore
        ? NumberFormatter.croreFormat(value)
        : value;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          period,
          style: textTheme.labelSmall?.copyWith(color: labelColor(context)),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                displayText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.bodySmall?.copyWith(
                  color: valueColor ?? context.textColor,
                  fontWeight: FontWeight.w600,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
            if (showInfo) ...[
              const SizedBox(width: 2),
              Padding(
                padding: const EdgeInsets.only(bottom: 1),
                child: InfoTooltipIcon(
                  infoText: infoText,
                  size: 13,
                  color: Colors.blue,
                ),
              ),
            ],
          ],
        ),
      ],
    );
    if (width == null) return content;
    return SizedBox(width: width, child: content);
  }

  static Widget build4Item(
    BuildContext context,
    String period,
    String value,
    String value2, {
    Color? dotColor,
  }) {
    final textTheme = Theme.of(context).textTheme;
    return SizedBox(
      width: 62,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dotColor != null) ...[
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(
                  period,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodyMedium?.copyWith(
                    fontSize: 11,
                    color: HexColor('#9C9FA4'),
                  ),
                ),
              ),
            ],
          ),
          AppSpace.spaceH2,
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodyMedium?.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: context.textColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          AppSpace.spaceH2,
          Text(
            value2,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: textTheme.bodyMedium?.copyWith(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: context.textColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
