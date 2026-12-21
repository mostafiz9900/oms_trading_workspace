import 'dart:math';

import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/extensions/date_time_extensions.dart';
import '../../../../core/utils/helpers/app_helper.dart';
import '../../../../data/models/market_identifier.dart';
import '../../../../data/models/response/market_model.dart';
import '../../../../data/models/response/news_model.dart';
import '../../../../global_widgets/visible_get_builder.dart';
import '../../../home/controllers/home_controller.dart';
import '../../../quote/views/local_widgets/quote_ui_helper.dart';

typedef MatchedWatchlistNews = ({NewsModel news, MarketModel stock});

/// Pure matcher that filters market-wide news down to entries belonging to the
/// stocks in a user's favourite watchlist.
abstract final class FavWatchlistNewsMatcher {
  static final _random = Random();

  /// Subscribes to the market-wide `news` channel on [home] so [home.news]
  /// populates even if the user has not opened Drawer -> News yet.
  static void requestNewsFeed(HomeController home) {
    final tid = '${100000 + _random.nextInt(899999)}';
    home.subscribeTimeAndSalesNews('news', tid);
  }

  static List<MatchedWatchlistNews> filterForItems(
    List<NewsModel> allNews,
    List<MarketModel> favItems,
  ) {
    if (allNews.isEmpty || favItems.isEmpty) return const [];

    final byOrderBook = <int, MarketModel>{};
    final bySymbol = <String, MarketModel>{};

    for (final item in favItems) {
      final obInt = cseOrderBookIdToInt(item.orderBook);
      if (obInt != null && obInt > 0) {
        byOrderBook.putIfAbsent(obInt, () => item);
      }
      for (final raw in [item.shortName, item.filterName, item.ticker]) {
        final sym = (raw ?? '').trim().toUpperCase();
        if (sym.length >= 2) {
          bySymbol.putIfAbsent(sym, () => item);
        }
      }
    }

    final matched = <MatchedWatchlistNews>[];
    for (final item in allNews) {
      if ((item.tl ?? '').trim().isEmpty && (item.nt ?? '').trim().isEmpty) {
        continue;
      }
      MarketModel? stock;
      if (item.ob != null && item.ob! > 0) {
        stock = byOrderBook[item.ob];
      }
      stock ??= _matchWholeWordInText(item.tl, bySymbol);
      stock ??= _matchLeadingSymbol(item.nt, bySymbol);
      if (stock != null) {
        matched.add((news: item, stock: stock));
      }
    }
    return matched;
  }

  /// Matches any whole-word ticker token in [text] (e.g. `"GP: Dividend"` or
  /// `"Board Meeting of GP"`) without partial false positives like `GPFINANCE`.
  static MarketModel? _matchWholeWordInText(
    String? text,
    Map<String, MarketModel> bySymbol,
  ) {
    if (text == null || bySymbol.isEmpty) return null;
    final upper = text.trim().toUpperCase();
    if (upper.isEmpty) return null;
    for (final match in RegExp(r'[A-Z0-9][A-Z0-9&\-\.]*').allMatches(upper)) {
      final token = match.group(0);
      if (token == null) continue;
      final hit = bySymbol[token];
      if (hit != null) return hit;
    }
    return null;
  }

  /// Matches a leading ticker prefix in news body text (e.g. `"MATINSPINN: ..."`).
  static MarketModel? _matchLeadingSymbol(
    String? body,
    Map<String, MarketModel> bySymbol,
  ) {
    if (body == null || bySymbol.isEmpty) return null;
    final upper = body.trim().toUpperCase();
    if (upper.isEmpty) return null;
    final match = RegExp(r'^([A-Z0-9][A-Z0-9&\-\.]*)(?:[\s:,\-\(\/]|$)')
        .firstMatch(upper);
    if (match == null) return null;
    return bySymbol[match.group(1)];
  }
}

/// Compact toolbar pill showing the live count of news items matching the
/// active Favourites list.
class FavNewsPillButton extends StatelessWidget {
  const FavNewsPillButton({
    super.key,
    required this.favItems,
    required this.onTap,
  });

  final List<MarketModel> favItems;
  final VoidCallback onTap;

  static const Key buttonKey = Key('fav_watchlist_news_button');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final muted = QuoteUIHelper.labelColor(context);

    return VisibleGetBuilder<HomeController>(
      id: 'news',
      builder: (homeCon) {
        final count = FavWatchlistNewsMatcher.filterForItems(
          homeCon.news,
          favItems,
        ).length;
        final hasNews = count > 0;
        final bgColor = hasNews
            ? primary.withValues(alpha: isDark ? 0.18 : 0.09)
            : (isDark
                  ? theme.colorScheme.surfaceContainerHigh.withValues(
                      alpha: 0.5,
                    )
                  : theme.colorScheme.surfaceContainerLowest);
        final borderColor = hasNews
            ? primary.withValues(alpha: 0.45)
            : context.borderSideColor.withValues(alpha: 0.65);

        return Material(
          color: bgColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(7),
            side: BorderSide(color: borderColor, width: 0.8),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: buttonKey,
            onTap: onTap,
            child: Container(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.newspaper_rounded,
                    size: 14,
                    color: hasNews ? primary : muted,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'News',
                    maxLines: 1,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: hasNews ? primary : context.textColor,
                    ),
                  ),
                  if (hasNews) ...[
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 0.5,
                      ),
                      decoration: BoxDecoration(
                        color: primary,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        count > 99 ? '99+' : '$count',
                        style: const TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Opens a Material 3 bottom sheet displaying only the news entries belonging
/// to [favItems].
Future<void> showFavWatchlistNewsSheet(
  BuildContext context, {
  required String listName,
  required List<MarketModel> favItems,
  ValueChanged<MarketModel>? onOpenStock,
}) {
  if (Get.isRegistered<HomeController>()) {
    final home = Get.find<HomeController>();
    if (home.news.isEmpty) {
      FavWatchlistNewsMatcher.requestNewsFeed(home);
    }
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _FavWatchlistNewsSheet(
      listName: listName,
      favItems: favItems,
      onOpenStock: onOpenStock,
    ),
  );
}

class _FavWatchlistNewsSheet extends StatelessWidget {
  const _FavWatchlistNewsSheet({
    required this.listName,
    required this.favItems,
    this.onOpenStock,
  });

  final String listName;
  final List<MarketModel> favItems;
  final ValueChanged<MarketModel>? onOpenStock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final muted = QuoteUIHelper.labelColor(context);
    final title = listName.trim().isNotEmpty
        ? '${listName.trim()} News'
        : 'Watchlist News';

    return FractionallySizedBox(
      heightFactor: 0.78,
      child: Container(
        key: const Key('fav_watchlist_news_sheet'),
        decoration: BoxDecoration(
          color: theme.scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
        ),
        child: GetBuilder<HomeController>(
          id: 'news',
          builder: (homeCon) {
            final entries = FavWatchlistNewsMatcher.filterForItems(
              homeCon.news,
              favItems,
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 10),
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: muted.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 8, 8),
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: primary.withValues(alpha: isDark ? 0.2 : 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          Icons.newspaper_rounded,
                          size: 17,
                          color: primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: context.textColor,
                              ),
                            ),
                            Text(
                              '${entries.length} update${entries.length == 1 ? '' : 's'} for ${favItems.length} favourite stock${favItems.length == 1 ? '' : 's'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 11,
                                color: muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: const Key('fav_watchlist_news_refresh'),
                        tooltip: 'Refresh news',
                        onPressed: () =>
                            FavWatchlistNewsMatcher.requestNewsFeed(homeCon),
                        icon: Icon(
                          Icons.refresh_rounded,
                          size: 19,
                          color: muted,
                        ),
                        visualDensity: VisualDensity.compact,
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(Icons.close_rounded, size: 20, color: muted),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: entries.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.article_outlined,
                                  size: 38,
                                  color: muted.withValues(alpha: 0.55),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'No news for your favourite stocks yet',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: context.textColor,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Breaking announcements for stocks in this list will appear here automatically.',
                                  textAlign: TextAlign.center,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
                          itemCount: entries.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final entry = entries[index];
                            return _WatchlistNewsCard(
                              entry: entry,
                              onStockTap: onOpenStock == null
                                  ? null
                                  : () {
                                      Navigator.of(context).pop();
                                      onOpenStock!(entry.stock);
                                    },
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _WatchlistNewsCard extends StatelessWidget {
  const _WatchlistNewsCard({required this.entry, this.onStockTap});

  final MatchedWatchlistNews entry;
  final VoidCallback? onStockTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final muted = QuoteUIHelper.labelColor(context);
    final news = entry.news;
    final symbol = entry.stock.shortName?.trim().isNotEmpty == true
        ? entry.stock.shortName!.trim()
        : '--';

    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: isDark
            ? theme.colorScheme.surfaceContainerHigh.withValues(alpha: 0.45)
            : theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: context.borderSideColor.withValues(alpha: 0.6),
          width: 0.8,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Material(
                color: primary.withValues(alpha: isDark ? 0.2 : 0.10),
                borderRadius: BorderRadius.circular(5),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onStockTap,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    child: Text(
                      symbol,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: primary,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              if (news.dt != null)
                Expanded(
                  child: Text(
                    '${Helpers.getTimeAgoFromDateTime('${news.dt}', '${news.t}')} • ${news.dt!.standardDate}',
                    textAlign: TextAlign.end,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10.5,
                      color: muted,
                    ),
                  ),
                ),
            ],
          ),
          if ((news.tl ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              news.tl!.trim(),
              style: theme.textTheme.titleSmall?.copyWith(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: context.textColor,
              ),
            ),
          ],
          if ((news.nt ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              news.nt!.trim(),
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 12.2,
                height: 1.4,
                color: context.textColor.withValues(alpha: 0.88),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
