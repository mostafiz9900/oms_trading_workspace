import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/extensions/market_model_extensions.dart';
import '../../../../core/values/colors.dart';
import '../../../../data/models/response/market_model.dart';
import '../../../quote/views/local_widgets/quote_ui_helper.dart';

/// Pure aggregate metrics for a watchlist's live session pulse.
class WatchlistPulseStats {
  const WatchlistPulseStats({
    required this.total,
    required this.gainers,
    required this.losers,
    required this.unchanged,
    required this.avgChangePct,
    required this.topGainer,
    required this.topLoser,
  });

  final int total;
  final int gainers;
  final int losers;
  final int unchanged;
  final double avgChangePct;
  final MarketModel? topGainer;
  final MarketModel? topLoser;

  factory WatchlistPulseStats.fromItems(List<MarketModel> items) {
    if (items.isEmpty) {
      return const WatchlistPulseStats(
        total: 0,
        gainers: 0,
        losers: 0,
        unchanged: 0,
        avgChangePct: 0.0,
        topGainer: null,
        topLoser: null,
      );
    }

    var gainers = 0;
    var losers = 0;
    var unchanged = 0;
    var pctSum = 0.0;
    var pctCount = 0;
    MarketModel? best;
    var bestPct = 0.0;
    MarketModel? worst;
    var worstPct = 0.0;

    for (final item in items) {
      final pct = item.percentageChange;
      if (item.isGainer) {
        gainers++;
        if (best == null || pct > bestPct) {
          best = item;
          bestPct = pct;
        }
      } else if (item.isLoser) {
        losers++;
        if (worst == null || pct < worstPct) {
          worst = item;
          worstPct = pct;
        }
      } else {
        unchanged++;
      }

      if (item.activePrice > 0 && item.previousClose > 0 && pct.isFinite) {
        pctSum += pct;
        pctCount++;
      }
    }

    return WatchlistPulseStats(
      total: items.length,
      gainers: gainers,
      losers: losers,
      unchanged: unchanged,
      avgChangePct: pctCount > 0 ? pctSum / pctCount : 0.0,
      topGainer: best,
      topLoser: worst,
    );
  }
}

/// Compact live pulse strip shown at the top of a watchlist:
/// - Breadth counts (`▲ Up`, `▼ Down`, `• Flat`) + average % pill
/// - 3-segment market breadth bar
/// - Tappable Top Gainer & Top Loser quick-jump chips
class WatchlistPulseSummaryCard extends StatelessWidget {
  const WatchlistPulseSummaryCard({
    super.key,
    required this.items,
    this.onItemTap,
  });

  final List<MarketModel> items;
  final ValueChanged<MarketModel>? onItemTap;

  static const Key cardKey = Key('watchlist_pulse_summary_card');
  static const Key topGainerKey = Key('watchlist_pulse_top_gainer');
  static const Key topLoserKey = Key('watchlist_pulse_top_loser');

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();

    final stats = WatchlistPulseStats.fromItems(items);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final upColor = QuoteUIHelper.positiveColor(context);
    final downColor = QuoteUIHelper.negativeColor(context);
    final neutralColor = ColorConstants.unchangedColor;
    final mutedColor = QuoteUIHelper.labelColor(context);

    final avgColor = stats.avgChangePct > 0.005
        ? upColor
        : (stats.avgChangePct < -0.005 ? downColor : neutralColor);
    final avgSign = stats.avgChangePct > 0.005 ? '+' : '';
    final avgText = 'Avg $avgSign${stats.avgChangePct.toStringAsFixed(2)}%';

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
      child: Container(
        key: cardKey,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: isDark
              ? theme.colorScheme.surfaceContainerHigh.withValues(alpha: 0.5)
              : theme.colorScheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            width: 0.8,
            color: context.borderSideColor.withValues(alpha: 0.65),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Row 1: Breadth counts + Average % badge
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _CountChip(
                        icon: '▲',
                        count: stats.gainers,
                        color: upColor,
                      ),
                      _CountChip(
                        icon: '▼',
                        count: stats.losers,
                        color: downColor,
                      ),
                      _CountChip(
                        icon: '•',
                        count: stats.unchanged,
                        color: neutralColor,
                      ),
                      Text(
                        '${stats.total} stocks',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10.5,
                          color: mutedColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: avgColor.withValues(alpha: isDark ? 0.18 : 0.10),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    avgText,
                    maxLines: 1,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: avgColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),

            // Row 2: 3-segment proportional breadth bar
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: SizedBox(
                height: 4,
                child: Row(
                  children: [
                    if (stats.gainers > 0)
                      Expanded(
                        flex: stats.gainers,
                        child: ColoredBox(color: upColor),
                      ),
                    if (stats.unchanged > 0)
                      Expanded(
                        flex: stats.unchanged,
                        child: ColoredBox(
                          color: neutralColor.withValues(alpha: 0.45),
                        ),
                      ),
                    if (stats.losers > 0)
                      Expanded(
                        flex: stats.losers,
                        child: ColoredBox(color: downColor),
                      ),
                  ],
                ),
              ),
            ),

            // Row 3: Top Gainer & Top Loser quick-jump pills
            if (stats.topGainer != null || stats.topLoser != null) ...[
              const SizedBox(height: 6),
              LayoutBuilder(
                builder: (context, constraints) {
                  final textScale = MediaQuery.textScalerOf(context).scale(1.0);
                  final stackVertically =
                      stats.topGainer != null &&
                      stats.topLoser != null &&
                      constraints.maxWidth < 340 &&
                      textScale >= 1.3;
                  final topPill = stats.topGainer == null
                      ? null
                      : _MoverPill(
                          key: topGainerKey,
                          prefix: 'Top',
                          item: stats.topGainer!,
                          accent: upColor,
                          muted: mutedColor,
                          isDark: isDark,
                          onTap: onItemTap == null
                              ? null
                              : () => onItemTap!(stats.topGainer!),
                        );
                  final lowPill = stats.topLoser == null
                      ? null
                      : _MoverPill(
                          key: topLoserKey,
                          prefix: 'Low',
                          item: stats.topLoser!,
                          accent: downColor,
                          muted: mutedColor,
                          isDark: isDark,
                          onTap: onItemTap == null
                              ? null
                              : () => onItemTap!(stats.topLoser!),
                        );
                  if (stackVertically) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        topPill!,
                        const SizedBox(height: 4),
                        lowPill!,
                      ],
                    );
                  }
                  return Row(
                    children: [
                      if (topPill != null) Expanded(child: topPill),
                      if (topPill != null && lowPill != null)
                        const SizedBox(width: 6),
                      if (lowPill != null) Expanded(child: lowPill),
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CountChip extends StatelessWidget {
  const _CountChip({
    required this.icon,
    required this.count,
    required this.color,
  });

  final String icon;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Text(
      '$icon$count',
      maxLines: 1,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: color,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

class _MoverPill extends StatelessWidget {
  const _MoverPill({
    super.key,
    required this.prefix,
    required this.item,
    required this.accent,
    required this.muted,
    required this.isDark,
    required this.onTap,
  });

  final String prefix;
  final MarketModel item;
  final Color accent;
  final Color muted;
  final bool isDark;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pct = item.percentageChange;
    final sign = pct > 0 ? '+' : '';
    final symbol = item.shortName?.trim().isNotEmpty == true
        ? item.shortName!.trim()
        : '--';

    return Material(
      color: accent.withValues(alpha: isDark ? 0.12 : 0.07),
      borderRadius: BorderRadius.circular(6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
          child: Row(
            children: [
              Text(
                '$prefix ',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w500,
                  color: muted,
                ),
              ),
              Expanded(
                child: Text(
                  symbol,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: context.textColor,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '$sign${pct.toStringAsFixed(2)}%',
                maxLines: 1,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: accent,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
