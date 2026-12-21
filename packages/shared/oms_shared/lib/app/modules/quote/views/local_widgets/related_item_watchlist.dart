import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/extensions/market_model_extensions.dart';
import '../../../../core/utils/helpers/formatter_helper.dart';
import '../../../../core/values/colors.dart';
import '../../../../data/models/response/market_model.dart';
import '../../../home/controllers/home_controller.dart';
import 'quote_ui_helper.dart';

/// Compact horizontal strip of trending sector peers ("Trending Similar") shown
/// on the Quote Details screen. Each card is softly tinted by live gain/loss
/// percentage and displays symbol, real % change, and live LTP.
class RelatedItemWatchlist extends StatelessWidget {
  final List<MarketModel> relatedMarketList;
  final HomeController controller;

  const RelatedItemWatchlist({
    super.key,
    required this.relatedMarketList,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    if (relatedMarketList.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final labelColor = QuoteUIHelper.labelColor(context);
    final sector = controller.marketData.sector?.trim() ?? '';
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    final double stripHeight = (56.0 * textScale.clamp(1.0, 1.5)).clamp(
      56.0,
      82.0,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
          child: Row(
            children: [
              Container(
                width: 3,
                height: 12,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary,
                  borderRadius: BorderRadius.circular(1.5),
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  'Trending Similar',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                    color: context.textColor,
                  ),
                ),
              ),
              if (sector.isNotEmpty) ...[
                const SizedBox(width: 6),
                Flexible(
                  flex: 0,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1.5,
                    ),
                    decoration: BoxDecoration(
                      color: labelColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      sector,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 9.8,
                        fontWeight: FontWeight.w600,
                        color: labelColor,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        SizedBox(
          height: stripHeight,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 10),
            itemCount: relatedMarketList.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final item = relatedMarketList[index];
              return _TrendingSimilarCard(
                item: item,
                onTap: () {
                  if (item.orderBook != null) {
                    FocusManager.instance.primaryFocus?.unfocus();
                    controller.goBottomNabBarPage(
                      1,
                      item.orderBook!,
                      selectedMarket: item,
                    );
                  }
                },
              );
            },
          ),
        ),
        const SizedBox(height: 4),
      ],
    );
  }
}

class _TrendingSimilarCard extends StatelessWidget {
  final MarketModel item;
  final VoidCallback onTap;

  const _TrendingSimilarCard({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final labelColor = QuoteUIHelper.labelColor(context);

    final double pct = item.percentageChange;
    final double price = item.activePrice;

    final Color accentColor = item.isGainer
        ? QuoteUIHelper.positiveColor(context)
        : (item.isLoser
              ? QuoteUIHelper.negativeColor(context)
              : ColorConstants.unchangedColor);

    final Color cardBg = accentColor.withValues(alpha: isDark ? 0.14 : 0.08);
    final Color cardBorder = accentColor.withValues(
      alpha: isDark ? 0.28 : 0.18,
    );

    final String sign = pct > 0 ? '+' : '';
    final String pctText = '$sign${pct.toStringAsFixed(2)}%';
    final String ltpText = price > 0 ? NumberFormatter.bdFormat(price) : '--';
    final String symbol = item.shortName?.trim().isNotEmpty == true
        ? item.shortName!.trim()
        : '--';

    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 124, maxWidth: 196),
      child: Material(
        color: cardBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: cardBorder, width: 0.7),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: Text(
                        symbol,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: context.textColor,
                          height: 1.15,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      pctText,
                      maxLines: 1,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: accentColor,
                        height: 1.15,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text.rich(
                  TextSpan(
                    text: 'LTP: ',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: labelColor,
                      height: 1.15,
                    ),
                    children: [
                      TextSpan(
                        text: ltpText,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11.2,
                          fontWeight: FontWeight.w600,
                          color: context.textColor,
                          height: 1.15,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
