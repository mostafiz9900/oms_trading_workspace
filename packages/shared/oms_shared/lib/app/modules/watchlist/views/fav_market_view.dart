import '../../../core/utils/helpers/app_helper.dart';
import '../../../core/utils/helpers/log_helper.dart';
import '../../../core/values/colors.dart';
import '../../../core/values/storage.dart';
// Only for the long-press Buy/Sell dialog (turned off); restore with it.
// import '../../../global_widgets/common_market_logic.dart';
import '../../../global_widgets/common_widget.dart';
import '../../../global_widgets/custom_app_bar.dart';
import '../../../global_widgets/custom_drawer.dart';
import '../../../global_widgets/shared_market_components.dart';
import '../../home/controllers/home_controller.dart';

import 'package:material_ui/material_ui.dart';
import 'package:getxify/getxify.dart';
import 'package:flutter_speed_dial/flutter_speed_dial.dart';

import '../../../global_widgets/empty_widget.dart';
import '../../../global_widgets/appbar_right_search_tap.dart';
import '../../../global_widgets/loaders/watchlist_loader.dart';
import '../../../global_widgets/exchange/exchange_switcher.dart';
import '../../../global_widgets/visible_get_builder.dart';
import '../../../core/utils/extensions/market_model_extensions.dart';
import '../../../data/enums/app_enum.dart';
import '../../../data/models/response/market_model.dart';
import '../../../data/services/cse_market_service.dart';
import '../../../data/services/exchange_service.dart';
import '../../../data/services/socket_db_service.dart';
import '../../../data/services/storage_service.dart';
import '../../global_search/controllers/global_search_controller.dart';
import '../../portfolio/controllers/position_controller.dart';
import '../data/fav_target_alert_service.dart';
import '../data/fav_target_note_store.dart';
import 'local_widgets/fav_sort_filter_bar.dart';
import 'local_widgets/fav_swipe_trade_tile.dart';
import 'local_widgets/fav_target_alerts_sheet.dart';
import 'local_widgets/fav_trader_meta_strip.dart';
import 'local_widgets/favourite_bottom_sheet.dart';
import 'local_widgets/watchlist_pulse_summary_card.dart';

// আপনার MarketModelExtensions ইম্পোর্ট করে নিবেন

class FavMarketView extends StatefulWidget {
  const FavMarketView({super.key});

  @override
  State<FavMarketView> createState() => _FavMarketViewState();
}

class _FavMarketViewState extends State<FavMarketView> {
  // Made once: a new key on every build threw the whole tab (drawer,
  // inner tabs, scroll) away and rebuilt it on every Home update.
  final GlobalKey<ScaffoldState> scaffoldKey = GlobalKey<ScaffoldState>();
  final ScrollController _scrollController = ScrollController();

  FavFilter _activeFilter = FavFilter.all;
  FavSortField _sortField = FavSortField.defaultOrder;
  bool _sortAscending = true;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    FavTargetAlertService.ensureLoaded();
    // Ensure live holdings are loaded so the Held filter and Pos badges work
    // immediately even when Favourites is opened before Portfolio or Trade.
    if (StorageService.readSync<String>(StorageConstants.token) != null &&
        Get.isRegistered<WebSocketService>()) {
      final posCon = Get.isRegistered<PositionController>()
          ? Get.find<PositionController>()
          : Get.put(PositionController());
      if (!posCon.isInitialized) {
        posCon.initializePosition();
      }
    }
  }

  int _saleableQtyFor(MarketModel market) {
    if (!Get.isRegistered<PositionController>()) return 0;
    return Get.find<PositionController>().saleableQtyFor(market);
  }

  bool _isHeld(MarketModel market) => _saleableQtyFor(market) > 0;

  bool _isTargetHit(MarketModel market) {
    final note = FavTargetNoteStore.forMarket(market);
    return note != null && note.isAnyHit(market.activePrice);
  }

  Future<void> _quickAddStock(HomeController homeCon) async {
    if (homeCon.favCatList.isEmpty || homeCon.selectedTableId == 0) {
      showWatchlistNameSheet(context);
      return;
    }
    if (Get.isRegistered<ExchangeService>()) {
      final exchangeService = Get.find<ExchangeService>();
      exchangeService.select(
        exchangeService.exchangeFor(ExchangeScope.favorites),
        scope: ExchangeScope.search,
      );
    }
    final picked = await SearchHelper.open();
    if (!mounted || picked == null || picked.orderBook == null) return;
    FocusScope.of(context).unfocus();
    homeCon.goBottomNabBarPage(
      1,
      picked.orderBook!,
      sourceScope: ExchangeScope.search,
      selectedMarket: picked,
    );
    final symbol = picked.shortName?.trim() ?? '';
    if (symbol.isNotEmpty) {
      homeCon.loadComanyDividentEPS(symbol);
    }
  }

  Future<void> _editTargetNote(MarketModel item) async {
    final changed = await showFavTargetNoteSheet(
      context,
      market: item,
      initial: FavTargetNoteStore.forMarket(item),
    );
    if (changed && mounted) {
      setState(() {});
    }
  }

  void _onSortFieldChanged(FavSortField field) {
    setState(() {
      if (_sortField == field && field != FavSortField.defaultOrder) {
        _sortAscending = !_sortAscending;
      } else {
        _sortField = field;
        _sortAscending = field.defaultAscending;
      }
    });
  }

  void _onToggleDirection() {
    setState(() => _sortAscending = !_sortAscending);
  }

  void _onFilterSelected(FavFilter filter) {
    if (_activeFilter == filter) return;
    setState(() => _activeFilter = filter);
  }

  void _openStockDetails(HomeController homeCon, MarketModel item) {
    final orderBook = item.orderBook;
    if (orderBook == null) return;
    FocusScope.of(context).unfocus();
    homeCon.goBottomNabBarPage(
      1,
      orderBook,
      sourceScope: ExchangeScope.favorites,
      selectedMarket: item,
    );
    final symbol = item.shortName?.trim() ?? '';
    if (symbol.isNotEmpty) {
      homeCon.loadComanyDividentEPS(symbol);
    }
  }

  void _openQuickTrade(
    HomeController homeCon,
    MarketModel item,
    SideType2 side,
  ) {
    final orderBook = item.orderBook;
    if (orderBook == null) return;
    FocusScope.of(context).unfocus();
    homeCon.goBottomNabBarPage(
      5,
      orderBook,
      sourceScope: ExchangeScope.favorites,
      selectedMarket: item,
    );
    homeCon.setBuySellActive(side);
    final symbol = item.shortName?.trim() ?? '';
    if (symbol.isNotEmpty) {
      homeCon.loadComanyDividentEPS(symbol);
    }
  }

  @override
  Widget build(BuildContext context) {
    final homeController = Get.find<HomeController>();
    return Scaffold(
      key: scaffoldKey,
      drawer: CustomDrawer(),
      appBar: CustomAppBar(
        titleText: 'Favourites',
        backButtonOnClick: () {
          final state = scaffoldKey.currentState;
          if (state == null) return;

          if (state.isDrawerOpen) {
            state.openEndDrawer();
          } else {
            state.openDrawer();
          }
        },
        right: Row(
          children: [
            // DSE | CSE; shows only for houses on both exchanges.
            const ExchangeSwitcher(
              padding: EdgeInsets.only(right: 8),
              scope: ExchangeScope.favorites,
            ),
            CommonWidget.buySell(
              context: context,
              onTap: () => Get.find<HomeController>().changeCurrentIndex(5),
            ),
            AppbarRightSearchTapWidget(),
          ],
        ),
      ),
      body: VisibleGetBuilder<HomeController>(
        builder: (homeCon) {
          if (homeCon.isGetFavCat && homeCon.favCatList.isEmpty) {
            return const WatchlistLoader();
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CommonHorizontalTabList(
                items: homeCon.favCatList.map((e) => e.name ?? "").toList(),
                selectedItem:
                    homeCon.favCatList
                        .firstWhereOrNull(
                          (e) => e.id == homeCon.selectedTableId,
                        )
                        ?.name ??
                    "",
                onSelected: (val) {
                  final table = homeCon.favCatList.firstWhereOrNull(
                    (e) => e.name == val,
                  );
                  if (table != null) homeCon.selectTable(table.id ?? 0);
                },
              ),

              const Divider(height: 1),

              // Option A CustomScrollView:
              // - Watchlist tabs stay fixed above the scroll viewport.
              // - Toolbar (View / Alerts / Sort) + Mini Pulse Summary scroll
              //   away cleanly to maximize visible stock rows.
              // - Smart Filter chips stay pinned at top while scrolling.
              // Scoped to fav_market_list so 500ms ticks update Favourites
              // live without rebuilding all six HomeView tabs.
              Expanded(
                child: VisibleGetBuilder<HomeController>(
                  id: FavMarketMixin.favListUpdateId,
                  builder: (liveCon) {
                    Widget buildToolbar() => Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                          child: Row(
                            children: [
                              CommonMinimalDropdown(
                                currentValue: liveCon.favCurrentViewMode,
                                items: liveCon.viewModes,
                                onSelected: liveCon.updateFavViewMode,
                                widthDropdown: 96,
                              ),
                              const Spacer(),
                              FavAlertsPillButton(
                                onTap: () => showFavTargetAlertsSheet(
                                  context,
                                  availableMarkets: [
                                    ...liveCon.favMarketParseList,
                                    ...liveCon.marketList,
                                    if (Get.isRegistered<CseMarketService>())
                                      ...Get.find<CseMarketService>().quotes,
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              FavSortControls(
                                sortField: _sortField,
                                ascending: _sortAscending,
                                onSortFieldChanged: _onSortFieldChanged,
                                onToggleDirection: _onToggleDirection,
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                      ],
                    );

                    Widget buildListBody() {
                      if (liveCon.loadingFav) {
                        return const WatchlistLoader();
                      }
                      final allItems = liveCon.favMarketParseList;
                      if (allItems.isEmpty) {
                        final hasTable =
                            liveCon.favCatList.isNotEmpty &&
                            liveCon.selectedTableId != 0;
                        return CustomScrollView(
                          controller: _scrollController,
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          slivers: [
                            SliverToBoxAdapter(child: buildToolbar()),
                            SliverFillRemaining(
                              hasScrollBody: false,
                              child: Center(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const EmptyWidget(
                                      title: "No favorite items yet",
                                    ),
                                    const SizedBox(height: 8),
                                    ElevatedButton.icon(
                                      key: const Key(
                                        'fav_empty_add_stock_button',
                                      ),
                                      onPressed: () => _quickAddStock(liveCon),
                                      icon: Icon(
                                        hasTable
                                            ? Icons.playlist_add_rounded
                                            : Icons.add_rounded,
                                        size: 18,
                                      ),
                                      label: Text(
                                        hasTable
                                            ? 'Add Stock'
                                            : 'Create Watchlist',
                                        style: TextStyle(
                                          color: ColorConstants.white,
                                          fontSize: 16,
                                          letterSpacing: 1.5,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        );
                      }
                      final counts = FavListQuery.countByFilter(
                        allItems,
                        isHeld: _isHeld,
                        isTargetHit: _isTargetHit,
                      );
                      final visibleItems = FavListQuery.apply(
                        allItems,
                        filter: _activeFilter,
                        sortField: _sortField,
                        ascending: _sortAscending,
                        isHeld: _isHeld,
                        isTargetHit: _isTargetHit,
                      );
                      final filterHeaderHeight =
                          FavSmartFilterBar.preferredHeight(context) + 11.0;

                      return CustomScrollView(
                        key: const Key('fav_custom_scroll_view'),
                        controller: _scrollController,
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        slivers: [
                          SliverToBoxAdapter(child: buildToolbar()),
                          SliverToBoxAdapter(
                            child: WatchlistPulseSummaryCard(
                              items: allItems,
                              onItemTap: (item) =>
                                  _openStockDetails(liveCon, item),
                            ),
                          ),
                          SliverPersistentHeader(
                            pinned: true,
                            delegate: _PinnedFilterBarDelegate(
                              extent: filterHeaderHeight,
                              activeFilter: _activeFilter,
                              counts: counts,
                              onFilterSelected: _onFilterSelected,
                            ),
                          ),
                          if (visibleItems.isEmpty)
                            SliverFillRemaining(
                              hasScrollBody: false,
                              child: _FilteredEmptyState(
                                filterLabel: _activeFilter.label,
                                onReset: () => _onFilterSelected(FavFilter.all),
                              ),
                            )
                          else
                            SliverPadding(
                              padding: const EdgeInsets.fromLTRB(4, 4, 4, 84),
                              sliver: SliverList.builder(
                                itemCount: visibleItems.length,
                                itemBuilder: (context, index) {
                                  final item = visibleItems[index];
                                  return FavSwipeTradeTile(
                                    itemKey: ValueKey(
                                      'fav_swipe_${item.fvbId}_${item.orderBook}',
                                    ),
                                    symbol: item.shortName ?? '',
                                    onBuy: () => _openQuickTrade(
                                      liveCon,
                                      item,
                                      SideType2.BUY,
                                    ),
                                    onSell: () => _openQuickTrade(
                                      liveCon,
                                      item,
                                      SideType2.SELL,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        SharedMarketListItem(
                                          model: item,
                                          index: index,
                                          viewMode: liveCon.favCurrentViewMode,
                                          onTap: () => _openStockDetails(
                                            liveCon,
                                            item,
                                          ),
                                          // Long-press Buy/Sell dialog turned off (2026-12-14); swipe and Trade stay.
                                          // onLongPress: () =>
                                          //     MarketDialogHelper.showBuySellDialog(
                                          //       context: context,
                                          //       orderBookId: item.orderBook!,
                                          //       shortName: item.shortName ?? "",
                                          //       sourceScope:
                                          //           ExchangeScope.favorites,
                                          //       selectedMarket: item,
                                          //     ),
                                          onFavoriteTap: () {
                                            final fvbId = item.fvbId;
                                            if (fvbId == null) return;
                                            // 🚀 এখানে ফেভারিট রিমুভ করার লজিক
                                            Helpers.openCustomAlertDialog(() {
                                              liveCon.unfavoriteMarketData(
                                                fvbId,
                                              );
                                            }, title: 'Are You Sure Delete?');
                                          },
                                        ),
                                        FavTraderMetaStrip(
                                          market: item,
                                          saleableQty: _saleableQtyFor(item),
                                          targetNote:
                                              FavTargetNoteStore.forMarket(
                                                item,
                                              ),
                                          onEditTarget: () =>
                                              _editTargetNote(item),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                        ],
                      );
                    }

                    if (!Get.isRegistered<PositionController>()) {
                      return buildListBody();
                    }
                    return VisibleGetBuilder<PositionController>(
                      id: PositionController.saleableUpdateId,
                      builder: (_) => buildListBody(),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: FavMarketFAB(
        onAddStock: () => _quickAddStock(homeController),
        onCreate: () => showWatchlistNameSheet(context),
        onRename: () {
          final selectedItem = homeController.favCatList.firstWhereOrNull(
            (item) => item.id == homeController.selectedTableId,
          );
          if (selectedItem == null) return;
          showWatchlistNameSheet(
            context,
            isRename: true,
            initialName: selectedItem.name,
          );
        },
        onDelete: () {
          var tableId = homeController.selectedTableId;
          printLog('table id:$tableId');
          Helpers.openCustomAlertDialog(() {
            homeController.deleteFavTable();
          });
        },
        goTo: () {
          homeController.changeCurrentIndex(2);
        },
      ),
    );
  }
}

class _PinnedFilterBarDelegate extends SliverPersistentHeaderDelegate {
  const _PinnedFilterBarDelegate({
    required this.extent,
    required this.activeFilter,
    required this.counts,
    required this.onFilterSelected,
  });

  final double extent;
  final FavFilter activeFilter;
  final Map<FavFilter, int> counts;
  final ValueChanged<FavFilter> onFilterSelected;

  @override
  double get minExtent => extent;

  @override
  double get maxExtent => extent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final theme = Theme.of(context);
    final isPinnedElevated = overlapsContent || shrinkOffset > 0;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: theme.scaffoldBackgroundColor,
        border: Border(
          bottom: BorderSide(
            color: theme.dividerColor.withValues(
              alpha: isPinnedElevated ? 0.85 : 0.25,
            ),
            width: isPinnedElevated ? 0.9 : 0.5,
          ),
        ),
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: FavSmartFilterBar(
            activeFilter: activeFilter,
            counts: counts,
            onFilterSelected: onFilterSelected,
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _PinnedFilterBarDelegate oldDelegate) {
    if (extent != oldDelegate.extent ||
        activeFilter != oldDelegate.activeFilter ||
        counts.length != oldDelegate.counts.length) {
      return true;
    }
    for (final entry in counts.entries) {
      if (oldDelegate.counts[entry.key] != entry.value) return true;
    }
    return false;
  }
}

class _FilteredEmptyState extends StatelessWidget {
  const _FilteredEmptyState({required this.filterLabel, required this.onReset});

  final String filterLabel;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.filter_list_off_rounded,
              size: 34,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.55),
            ),
            const SizedBox(height: 8),
            Text(
              'No stocks match "$filterLabel"',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              key: const Key('fav_reset_filter_button'),
              onPressed: onReset,
              icon: const Icon(Icons.refresh_rounded, size: 16),
              label: const Text('Show All'),
            ),
          ],
        ),
      ),
    );
  }
}

class FavMarketFAB extends StatelessWidget {
  final void Function()? onAddStock;
  final void Function()? onCreate;
  final void Function()? onRename;
  final void Function()? onDelete;
  final void Function()? goTo;

  const FavMarketFAB({
    super.key,
    this.onAddStock,
    this.onCreate,
    this.onRename,
    this.onDelete,
    this.goTo,
  });

  @override
  Widget build(BuildContext context) {
    return SpeedDial(
      icon: Icons.add,
      activeIcon: Icons.close,
      backgroundColor: ColorConstants.secondaryColorLight,
      iconTheme: IconThemeData(color: Colors.white),
      children: [
        if (onAddStock != null)
          SpeedDialChild(
            child: const Icon(Icons.playlist_add_rounded),
            label: 'Add Stock',
            onTap: onAddStock,
          ),
        SpeedDialChild(
          child: const Icon(Icons.create),
          label: 'Create',
          onTap: onCreate,
        ),
        SpeedDialChild(
          child: const Icon(Icons.drive_file_rename_outline),
          label: 'Rename',
          onTap: onRename,
        ),
        SpeedDialChild(
          child: const Icon(Icons.delete),
          label: 'Delete',
          onTap: onDelete,
        ),
        SpeedDialChild(
          child: const Icon(Icons.list),
          label: 'Watch List',
          onTap: goTo,
        ),
      ],
    );
  }
}
