import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/extensions/app_context.dart';
import '../../../core/values/app_config.dart';
import '../../../data/models/market_identifier.dart';
import '../../../data/models/response/market_model.dart';
import '../../../data/models/response/news_model.dart';
import '../../../data/services/cse_market_service.dart';
import '../../../global_widgets/custom_app_bar.dart';
import '../../../global_widgets/empty_widget.dart';
import '../../home/controllers/home_controller.dart';
import '../../portfolio/controllers/position_controller.dart';
import '../../quote/views/local_widgets/news_item_widget.dart';
import '../../watchlist/views/local_widgets/fav_watchlist_news_sheet.dart';

enum _NewsFilterScope {
  all('All'),
  holdings('My Holdings'),
  watchlist('My Watchlist');

  const _NewsFilterScope(this.label);
  final String label;
}

class NotificationView extends StatefulWidget {
  const NotificationView({super.key});

  @override
  State<NotificationView> createState() => _NotificationViewState();
}

class _NotificationViewState extends State<NotificationView> {
  final TextEditingController _searchController = TextEditingController();
  _NewsFilterScope _scope = _NewsFilterScope.all;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<MarketModel> _allAvailableMarkets(HomeController homeCon) {
    return [
      ...homeCon.marketList,
      if (Get.isRegistered<CseMarketService>())
        ...Get.find<CseMarketService>().quotes,
    ];
  }

  List<MarketModel> _heldMarkets(List<MarketModel> allMarkets) {
    if (!Get.isRegistered<PositionController>()) return const [];
    final posCon = Get.find<PositionController>();
    return allMarkets
        .where((m) => posCon.saleableQtyFor(m) > 0)
        .toList(growable: false);
  }

  List<MarketModel> _watchlistMarkets(
    HomeController homeCon,
    List<MarketModel> allMarkets,
  ) {
    if (homeCon.favMarketParseList.isNotEmpty) {
      return homeCon.favMarketParseList;
    }
    if (homeCon.favAllMarketData.isEmpty) return const [];
    final favOrderBooks = homeCon.favAllMarketData
        .map((e) => marketIdentifierFromJson(e.oderBook))
        .whereType<MarketIdentifier>()
        .toSet();
    return allMarkets
        .where((m) => m.orderBook != null && favOrderBooks.contains(m.orderBook))
        .toList(growable: false);
  }

  Map<NewsModel, MarketModel> _buildStockLookup(
    List<NewsModel> news,
    List<MarketModel> markets,
  ) {
    final map = <NewsModel, MarketModel>{};
    for (final entry in FavWatchlistNewsMatcher.filterForItems(news, markets)) {
      map.putIfAbsent(entry.news, () => entry.stock);
    }
    return map;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = context.isDark;
    final primary = theme.colorScheme.primary;

    return Scaffold(
      appBar: CustomAppBar(
        titleText: 'Market News',
        isBackButtonIcon: true,
        backButtonOnClick: () => Get.back(),
        right: const SizedBox(),
      ),
      body: GetBuilder<HomeController>(
        id: AppConfig.newsTimeSalesSocketId,
        builder: (controller) {
          final validNews = controller.news
              .where(
                (n) =>
                    (n.tl ?? '').trim().isNotEmpty ||
                    (n.nt ?? '').trim().isNotEmpty,
              )
              .toList(growable: false);

          final allMarkets = _allAvailableMarkets(controller);
          final heldList = _heldMarkets(allMarkets);
          final watchList = _watchlistMarkets(controller, allMarkets);

          final heldMatches = FavWatchlistNewsMatcher.filterForItems(
            validNews,
            heldList,
          );
          final watchMatches = FavWatchlistNewsMatcher.filterForItems(
            validNews,
            watchList,
          );

          final List<NewsModel> scopedNews;
          final Map<NewsModel, MarketModel> stockByNews;
          switch (_scope) {
            case _NewsFilterScope.holdings:
              scopedNews = heldMatches.map((e) => e.news).toList();
              stockByNews = {for (final e in heldMatches) e.news: e.stock};
              break;
            case _NewsFilterScope.watchlist:
              scopedNews = watchMatches.map((e) => e.news).toList();
              stockByNews = {for (final e in watchMatches) e.news: e.stock};
              break;
            case _NewsFilterScope.all:
              scopedNews = validNews;
              stockByNews = _buildStockLookup(validNews, allMarkets);
              break;
          }

          final q = _query.trim().toLowerCase();
          final visibleNews = q.isEmpty
              ? scopedNews
              : scopedNews
                    .where((n) {
                      final stockName =
                          stockByNews[n]?.shortName?.toLowerCase() ?? '';
                      return (n.tl?.toLowerCase().contains(q) ?? false) ||
                          (n.nt?.toLowerCase().contains(q) ?? false) ||
                          stockName.contains(q);
                    })
                    .toList(growable: false);

          int countFor(_NewsFilterScope scope) {
            switch (scope) {
              case _NewsFilterScope.all:
                return validNews.length;
              case _NewsFilterScope.holdings:
                return heldMatches.length;
              case _NewsFilterScope.watchlist:
                return watchMatches.length;
            }
          }

          return Column(
            children: [
              // Search bar
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                child: TextField(
                  key: const Key('market_news_search_field'),
                  controller: _searchController,
                  onChanged: (value) => setState(() => _query = value),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontSize: 13,
                    color: context.textColor,
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: isDark
                        ? theme.colorScheme.surfaceContainerHigh.withValues(
                            alpha: 0.45,
                          )
                        : context.tapBg,
                    hintText: 'Search news by stock or keyword...',
                    hintStyle: TextStyle(
                      fontSize: 12.5,
                      color: context.textColor.withValues(alpha: 0.5),
                    ),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      size: 18,
                      color: context.textColor.withValues(alpha: 0.55),
                    ),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _query = '');
                            },
                            icon: Icon(
                              Icons.close_rounded,
                              size: 16,
                              color: context.textColor.withValues(alpha: 0.6),
                            ),
                          )
                        : null,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 9,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                        color: context.borderSideColor.withValues(alpha: 0.6),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(
                        color: context.borderSideColor.withValues(alpha: 0.6),
                      ),
                    ),
                  ),
                ),
              ),

              // Filter chips: All / My Holdings / My Watchlist
              SizedBox(
                height: 34,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: _NewsFilterScope.values.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (context, index) {
                    final scope = _NewsFilterScope.values[index];
                    final selected = _scope == scope;
                    final count = countFor(scope);
                    return ChoiceChip(
                      key: ValueKey('news_filter_${scope.name}'),
                      label: Text('${scope.label} ($count)'),
                      selected: selected,
                      showCheckmark: false,
                      visualDensity: const VisualDensity(
                        horizontal: -2,
                        vertical: -2,
                      ),
                      selectedColor: primary.withValues(
                        alpha: isDark ? 0.24 : 0.14,
                      ),
                      backgroundColor: isDark
                          ? theme.colorScheme.surfaceContainerHigh.withValues(
                              alpha: 0.35,
                            )
                          : theme.colorScheme.surfaceContainerLowest,
                      side: BorderSide(
                        color: selected
                            ? primary.withValues(alpha: 0.6)
                            : context.borderSideColor.withValues(alpha: 0.55),
                      ),
                      labelStyle: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 11.5,
                        fontWeight: selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: selected ? primary : context.textColor,
                      ),
                      onSelected: (_) => setState(() => _scope = scope),
                    );
                  },
                ),
              ),
              const SizedBox(height: 6),
              Divider(height: 1, color: context.dividerColor),

              Expanded(
                child: RefreshIndicator(
                  onRefresh: () async {
                    FavWatchlistNewsMatcher.requestNewsFeed(controller);
                  },
                  child: visibleNews.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            SizedBox(
                              height: 260,
                              child: Center(
                                child: EmptyWidget(
                                  title: _query.isNotEmpty
                                      ? 'No news matches "$_query"'
                                      : (_scope == _NewsFilterScope.all
                                            ? 'No news yet'
                                            : 'No news for ${_scope.label.toLowerCase()}'),
                                ),
                              ),
                            ),
                          ],
                        )
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          itemCount: visibleNews.length,
                          separatorBuilder: (_, _) =>
                              Divider(height: 1, color: context.dividerColor),
                          padding: EdgeInsets.zero,
                          itemBuilder: (context, index) {
                            final model = visibleNews[index];
                            return NewsItemWidget(model: model);
                          },
                        ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
