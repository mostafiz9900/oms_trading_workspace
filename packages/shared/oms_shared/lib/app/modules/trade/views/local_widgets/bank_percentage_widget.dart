import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/extensions/market_model_extensions.dart';
import '../../../../core/utils/helpers/formatter_helper.dart';
import '../../../../core/values/colors.dart';
import '../../../global_search/controllers/global_search_controller.dart';
import '../../../home/controllers/home_controller.dart';
import '../../../quote/views/local_widgets/quote_ui_helper.dart';

import 'package:material_ui/material_ui.dart';

/// Ultra-compact live instrument strip on the Trade page (~72px tall) designed
/// to preserve maximum vertical space for Market Depth and the Buy/Sell form:
/// - Line 1 (tappable): Company name, Category/Market pills, quick-switch icon | Live LTP + % change
/// - Line 2: Open | High | Max (Circuit High)
/// - Line 3: Prev | Low  | Min (Circuit Low)
/// - Line 4: Vol  | Val  | Trd
class BankPercentageWidget extends StatelessWidget {
  const BankPercentageWidget({super.key, required this.homeController});

  final HomeController homeController;

  static const Key switchInstrumentKey = Key('trade_switch_instrument_tap');

  String _formatPrice(double? value) {
    if (value == null || !value.isFinite || value <= 0) return '--';
    return NumberFormatter.bdFormat(value);
  }

  Color _categoryColor(BuildContext context, String category) {
    switch (category.toUpperCase()) {
      case 'A':
        return QuoteUIHelper.positiveColor(context);
      case 'B':
        return const Color(0xFF2563EB);
      case 'N':
        return const Color(0xFF7C3AED);
      case 'Z':
        return QuoteUIHelper.negativeColor(context);
      default:
        return QuoteUIHelper.labelColor(context);
    }
  }

  Future<void> _openStockSearch() async {
    final result = await SearchHelper.open();
    if (result != null &&
        result.orderBook != null &&
        result.shortName != null) {
      homeController.goBottomNabBarPage(
        5,
        result.orderBook!,
        selectedMarket: result,
      );
      homeController.setInitialPrice(result.activePrice);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final mData = homeController.marketData;

    final labelColor = QuoteUIHelper.labelColor(context);
    final upColor = QuoteUIHelper.positiveColor(context);
    final downColor = QuoteUIHelper.negativeColor(context);
    final neutralAccent = ColorConstants.unchangedColor;

    final ltp = mData.activePrice;
    final prevClose = mData.previousClose;
    final chgPct = mData.percentageChange;

    final Color priceColor = mData.isGainer
        ? upColor
        : (mData.isLoser ? downColor : neutralAccent);

    final String pctSign = chgPct > 0 ? '+' : '';
    final String pctText = '$pctSign${chgPct.toStringAsFixed(2)}%';

    final String titleText = (mData.fullName?.trim().isNotEmpty ?? false)
        ? mData.fullName!.trim()
        : (mData.shortName?.trim().isNotEmpty ?? false)
        ? mData.shortName!.trim()
        : '--';
    final String shareType = mData.shareType?.trim() ?? '';
    final String marketType = mData.marketType?.trim() ?? '';
    final bool isSpot = marketType.toUpperCase().contains('SPOT');

    Color? vsPrevColor(double? price) {
      if (price == null || price <= 0 || prevClose <= 0) return null;
      if (price > prevClose) return upColor;
      if (price < prevClose) return downColor;
      return null;
    }

    final dividerColor = context.dividerColor.withValues(alpha: 0.45);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Container(
        padding: const EdgeInsets.fromLTRB(9, 5, 9, 5),
        decoration: BoxDecoration(
          color: isDark
              ? theme.colorScheme.surfaceContainerHigh.withValues(alpha: 0.5)
              : theme.colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            width: 0.8,
            color: context.borderSideColor.withValues(alpha: 0.65),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Line 1: Tappable Stock Header + Inline LTP & % Badge ────────
            Material(
              type: MaterialType.transparency,
              child: InkWell(
                key: switchInstrumentKey,
                borderRadius: BorderRadius.circular(5),
                onTap: _openStockSearch,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      flex: 12,
                      child: Row(
                        children: [
                          Flexible(
                            flex: 8,
                            child: Text(
                              titleText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: context.textColor,
                                height: 1.15,
                              ),
                            ),
                          ),
                          if (shareType.isNotEmpty) ...[
                            const SizedBox(width: 4),
                            _MiniTag(
                              text: shareType,
                              color: _categoryColor(context, shareType),
                            ),
                          ],
                          if (marketType.isNotEmpty) ...[
                            const SizedBox(width: 3),
                            Flexible(
                              flex: 2,
                              child: _MiniTag(
                                text: marketType,
                                color: isSpot
                                    ? const Color(0xFFD97706)
                                    : labelColor,
                              ),
                            ),
                          ],
                          const SizedBox(width: 2),
                          Icon(
                            Icons.unfold_more_rounded,
                            size: 13.5,
                            color: theme.colorScheme.primary,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      flex: 4,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _formatPrice(ltp),
                                maxLines: 1,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: priceColor,
                                  height: 1.15,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: priceColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  pctText,
                                  maxLines: 1,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                    color: priceColor,
                                    height: 1.1,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 3.5),
            Divider(height: 1, thickness: 0.6, color: dividerColor),
            const SizedBox(height: 3.5),

            // ── Line 2: Open | High | Max (Circuit High) ────────────────────
            Row(
              children: [
                Expanded(
                  child: _InlineStat(
                    label: 'Open',
                    value: _formatPrice(mData.open),
                    labelColor: labelColor,
                    valueColor: vsPrevColor(mData.open),
                    align: TextAlign.start,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _InlineStat(
                    label: 'High',
                    value: _formatPrice(mData.high),
                    labelColor: labelColor,
                    valueColor: (mData.high ?? 0) > 0 ? upColor : null,
                    align: TextAlign.center,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _InlineStat(
                    label: 'Max',
                    value: _formatPrice(mData.dh),
                    labelColor: labelColor,
                    valueColor: (mData.dh ?? 0) > 0 ? upColor : null,
                    align: TextAlign.end,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2.5),

            // ── Line 3: Prev | Low | Min (Circuit Low) ──────────────────────
            Row(
              children: [
                Expanded(
                  child: _InlineStat(
                    label: 'Prev',
                    value: _formatPrice(prevClose),
                    labelColor: labelColor,
                    align: TextAlign.start,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _InlineStat(
                    label: 'Low',
                    value: _formatPrice(mData.low),
                    labelColor: labelColor,
                    valueColor: (mData.low ?? 0) > 0 ? downColor : null,
                    align: TextAlign.center,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _InlineStat(
                    label: 'Min',
                    value: _formatPrice(mData.dl),
                    labelColor: labelColor,
                    valueColor: (mData.dl ?? 0) > 0 ? downColor : null,
                    align: TextAlign.end,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 3.5),
            Divider(height: 1, thickness: 0.6, color: dividerColor),
            const SizedBox(height: 3),

            // ── Line 4: Vol | Val | Trd ─────────────────────────────────────
            Row(
              children: [
                Expanded(
                  child: _InlineStat(
                    label: 'Vol',
                    value: NumberFormatter.bdFormat(
                      mData.volume ?? 0,
                      decimalPlaces: 0,
                    ),
                    labelColor: labelColor,
                    align: TextAlign.start,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _InlineStat(
                    label: 'Val',
                    value: NumberFormatter.smartMarketFormat(mData.val ?? 0),
                    labelColor: labelColor,
                    align: TextAlign.center,
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _InlineStat(
                    label: 'Trd',
                    value: NumberFormatter.bdFormat(
                      mData.trades ?? 0,
                      decimalPlaces: 0,
                    ),
                    labelColor: labelColor,
                    align: TextAlign.end,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(3.5),
        border: Border.all(width: 0.5, color: color.withValues(alpha: 0.28)),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          fontSize: 8.8,
          fontWeight: FontWeight.w700,
          color: color,
          height: 1.15,
        ),
      ),
    );
  }
}

class _InlineStat extends StatelessWidget {
  const _InlineStat({
    required this.label,
    required this.value,
    required this.labelColor,
    required this.align,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color labelColor;
  final Color? valueColor;
  final TextAlign align;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text.rich(
      TextSpan(
        text: '$label ',
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: 10,
          fontWeight: FontWeight.w500,
          color: labelColor,
          height: 1.15,
        ),
        children: [
          TextSpan(
            text: value,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 10.8,
              fontWeight: FontWeight.w700,
              color: valueColor ?? context.textColor,
              height: 1.15,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
      textAlign: align,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}
