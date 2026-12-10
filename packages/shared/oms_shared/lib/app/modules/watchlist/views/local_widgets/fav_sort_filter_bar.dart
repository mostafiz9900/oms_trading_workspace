import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/extensions/market_model_extensions.dart';
import '../../../../data/models/response/market_model.dart';
import '../../../quote/views/local_widgets/quote_ui_helper.dart';

/// Smart quick-filters for the Favourites watchlist.
enum FavFilter {
  all('All'),
  gainers('Gainers'),
  losers('Losers'),
  nearCircuit('Near Circuit'),
  targetHit('Target Hit'),
  held('Held');

  const FavFilter(this.label);
  final String label;
}

/// Sort fields for the Favourites watchlist.
enum FavSortField {
  defaultOrder('Default'),
  name('A–Z'),
  changePct('% Chg'),
  ltp('LTP'),
  volume('Volume'),
  value('Value');

  const FavSortField(this.label);
  final String label;

  /// Default direction when the user selects this sort field.
  bool get defaultAscending =>
      this == FavSortField.name || this == FavSortField.defaultOrder;
}

/// Pure, side-effect-free filtering & sorting helper for Favourites items.
abstract final class FavListQuery {
  /// True when [market]'s active price is within 1% of its upper (`dh`) or
  /// lower (`dl`) circuit breaker limit.
  static bool isNearCircuit(MarketModel market) {
    final ltp = market.activePrice;
    if (ltp <= 0) return false;
    final up = market.dh ?? 0.0;
    if (up > 0 && ltp >= up * 0.99) return true;
    final low = market.dl ?? 0.0;
    if (low > 0 && ltp <= low * 1.01) return true;
    return false;
  }

  /// Counts items matching each [FavFilter] in a single pass.
  static Map<FavFilter, int> countByFilter(
    List<MarketModel> items, {
    bool Function(MarketModel)? isHeld,
    bool Function(MarketModel)? isTargetHit,
  }) {
    var gainers = 0;
    var losers = 0;
    var nearCircuit = 0;
    var targetHit = 0;
    var held = 0;
    for (final item in items) {
      if (item.isGainer) gainers++;
      if (item.isLoser) losers++;
      if (isNearCircuit(item)) nearCircuit++;
      if (isTargetHit != null && isTargetHit(item)) targetHit++;
      if (isHeld != null && isHeld(item)) held++;
    }
    return {
      FavFilter.all: items.length,
      FavFilter.gainers: gainers,
      FavFilter.losers: losers,
      FavFilter.nearCircuit: nearCircuit,
      FavFilter.targetHit: targetHit,
      FavFilter.held: held,
    };
  }

  /// Applies [filter] and [sortField] + [ascending] to [items] without
  /// mutating the source list.
  static List<MarketModel> apply(
    List<MarketModel> items, {
    required FavFilter filter,
    required FavSortField sortField,
    required bool ascending,
    bool Function(MarketModel)? isHeld,
    bool Function(MarketModel)? isTargetHit,
  }) {
    final filtered = switch (filter) {
      FavFilter.all => List<MarketModel>.of(items),
      FavFilter.gainers => items.where((m) => m.isGainer).toList(),
      FavFilter.losers => items.where((m) => m.isLoser).toList(),
      FavFilter.nearCircuit => items.where(isNearCircuit).toList(),
      FavFilter.targetHit =>
        isTargetHit == null
            ? <MarketModel>[]
            : items.where(isTargetHit).toList(),
      FavFilter.held =>
        isHeld == null ? <MarketModel>[] : items.where(isHeld).toList(),
    };

    if (sortField == FavSortField.defaultOrder) {
      return filtered;
    }

    int compareByName(MarketModel a, MarketModel b) =>
        (a.shortName ?? '').toUpperCase().compareTo(
          (b.shortName ?? '').toUpperCase(),
        );

    filtered.sort((a, b) {
      final int cmp;
      switch (sortField) {
        case FavSortField.defaultOrder:
          cmp = 0;
        case FavSortField.name:
          cmp = compareByName(a, b);
        case FavSortField.changePct:
          cmp = a.percentageChange.compareTo(b.percentageChange);
        case FavSortField.ltp:
          cmp = a.activePrice.compareTo(b.activePrice);
        case FavSortField.volume:
          cmp = (a.volume ?? 0).compareTo(b.volume ?? 0);
        case FavSortField.value:
          cmp = (a.val ?? 0.0).compareTo(b.val ?? 0.0);
      }
      if (cmp != 0) return ascending ? cmp : -cmp;
      return compareByName(a, b);
    });

    return filtered;
  }
}

/// Compact sort dropdown + ascending/descending toggle pill meant to sit on
/// the same toolbar row as the View Mode selector.
class FavSortControls extends StatelessWidget {
  const FavSortControls({
    super.key,
    required this.sortField,
    required this.ascending,
    required this.onSortFieldChanged,
    required this.onToggleDirection,
  });

  final FavSortField sortField;
  final bool ascending;
  final ValueChanged<FavSortField> onSortFieldChanged;
  final VoidCallback onToggleDirection;

  static const Key sortMenuKey = Key('fav_sort_menu_button');
  static const Key sortDirectionKey = Key('fav_sort_direction_button');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isSorted = sortField != FavSortField.defaultOrder;
    final primary = theme.colorScheme.primary;
    final muted = QuoteUIHelper.labelColor(context);

    final bgColor = isSorted
        ? primary.withValues(alpha: isDark ? 0.18 : 0.09)
        : (isDark
              ? theme.colorScheme.surfaceContainerHigh.withValues(alpha: 0.5)
              : theme.colorScheme.surfaceContainerLowest);
    final borderColor = isSorted
        ? primary.withValues(alpha: 0.45)
        : context.borderSideColor.withValues(alpha: 0.65);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        PopupMenuButton<FavSortField>(
          key: sortMenuKey,
          initialValue: sortField,
          tooltip: 'Sort favourites',
          padding: EdgeInsets.zero,
          onSelected: onSortFieldChanged,
          itemBuilder: (_) => [
            for (final field in FavSortField.values)
              PopupMenuItem<FavSortField>(
                key: ValueKey('fav_sort_${field.name}'),
                value: field,
                height: 38,
                child: Row(
                  children: [
                    Icon(
                      field == sortField
                          ? Icons.check_rounded
                          : Icons.sort_rounded,
                      size: 16,
                      color: field == sortField ? primary : muted,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      field.label,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: field == sortField
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: field == sortField ? primary : context.textColor,
                      ),
                    ),
                  ],
                ),
              ),
          ],
          child: Container(
            height: 30,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: borderColor, width: 0.8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.swap_vert_rounded,
                  size: 14,
                  color: isSorted ? primary : muted,
                ),
                const SizedBox(width: 4),
                Text(
                  isSorted ? sortField.label : 'Sort',
                  maxLines: 1,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: isSorted ? primary : context.textColor,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 14,
                  color: isSorted ? primary : muted,
                ),
              ],
            ),
          ),
        ),
        if (isSorted) ...[
          const SizedBox(width: 4),
          Material(
            color: bgColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(7),
              side: BorderSide(color: borderColor, width: 0.8),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: sortDirectionKey,
              onTap: onToggleDirection,
              child: SizedBox(
                width: 30,
                height: 30,
                child: Icon(
                  ascending
                      ? Icons.arrow_upward_rounded
                      : Icons.arrow_downward_rounded,
                  size: 15,
                  color: primary,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Horizontally scrollable strip of compact smart filter chips with live counts.
class FavSmartFilterBar extends StatelessWidget {
  const FavSmartFilterBar({
    super.key,
    required this.activeFilter,
    required this.counts,
    required this.onFilterSelected,
  });

  final FavFilter activeFilter;
  final Map<FavFilter, int> counts;
  final ValueChanged<FavFilter> onFilterSelected;

  static Key chipKey(FavFilter filter) => ValueKey('fav_filter_${filter.name}');

  /// Responsive height of the filter strip, matching [build] across 1.0x–1.5x
  /// system text scaling (used by pinned `SliverPersistentHeader` delegates).
  static double preferredHeight(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context).scale(1.0);
    return (30.0 * textScale.clamp(1.0, 1.5)).clamp(30.0, 44.0);
  }

  Color _accentFor(BuildContext context, FavFilter filter) {
    switch (filter) {
      case FavFilter.all:
        return Theme.of(context).colorScheme.primary;
      case FavFilter.gainers:
        return QuoteUIHelper.positiveColor(context);
      case FavFilter.losers:
        return QuoteUIHelper.negativeColor(context);
      case FavFilter.nearCircuit:
        return const Color(0xFFD97706);
      case FavFilter.targetHit:
        return const Color(0xFF0D9488);
      case FavFilter.held:
        return Theme.of(context).colorScheme.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final muted = QuoteUIHelper.labelColor(context);
    final barHeight = preferredHeight(context);

    return SizedBox(
      height: barHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        itemCount: FavFilter.values.length,
        separatorBuilder: (_, _) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          final filter = FavFilter.values[index];
          final selected = filter == activeFilter;
          final count = counts[filter] ?? 0;
          final accent = _accentFor(context, filter);

          final bgColor = selected
              ? accent.withValues(alpha: isDark ? 0.22 : 0.12)
              : (isDark
                    ? theme.colorScheme.surfaceContainerHigh.withValues(
                        alpha: 0.4,
                      )
                    : theme.colorScheme.surfaceContainerLowest);
          final borderColor = selected
              ? accent.withValues(alpha: 0.55)
              : context.borderSideColor.withValues(alpha: 0.55);

          return Material(
            color: bgColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: borderColor, width: selected ? 1.0 : 0.7),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: chipKey(filter),
              onTap: () => onFilterSelected(filter),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      filter.label,
                      maxLines: 1,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 11,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: selected ? accent : context.textColor,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '$count',
                      maxLines: 1,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: selected ? accent : muted,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
