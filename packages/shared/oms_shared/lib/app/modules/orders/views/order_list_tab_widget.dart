import 'package:broker_config/broker_config.dart' show StockExchange;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/extensions/app_context.dart';
import '../../../core/values/app_config.dart';
import '../../../core/values/assets.dart';
import '../../../core/values/colors.dart';
import '../../../core/values/constants.dart';
import '../../../core/values/space.dart';
import '../../../data/models/response/user_order.dart';
import '../../../data/services/exchange_service.dart';
import '../../../global_widgets/loaders/order_list_loader.dart';
import '../../../global_widgets/visible_get_builder.dart';
import '../../home/controllers/home_controller.dart';
import '../../quote/views/local_widgets/quote_ui_helper.dart';
import 'local_widgets/order_history_widget.dart';
import 'local_widgets/title_and_sub_title_column_widget.dart';

// ----------------------------------------------------------------------
//  Main Tab Widget (Stateful & KeepAlive to prevent view reset)
// ----------------------------------------------------------------------
class OrderListTabWidget extends StatefulWidget {
  const OrderListTabWidget({super.key});

  @override
  State<OrderListTabWidget> createState() => _OrderListTabWidgetState();
}

class _OrderListTabWidgetState extends State<OrderListTabWidget>
    with AutomaticKeepAliveClientMixin {
  bool isActionViewExpanded = true;
  final ScrollController _scrollController = ScrollController();
  final OrderListViewCache _orderCache = OrderListViewCache();
  StockExchange? _lastExchange;
  OrderStatusFilter _statusFilter = OrderStatusFilter.all;
  OrderSideFilter _sideFilter = OrderSideFilter.all;

  @override
  bool get wantKeepAlive => true; // 👈 Prevents state reset when clicking Modify or switching tabs

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void toggleView() {
    setState(() {
      isActionViewExpanded = !isActionViewExpanded;
    });
  }

  void _scrollToTop() {
    if (!_scrollController.hasClients || _scrollController.offset <= 0) return;
    _scrollController.animateTo(
      0,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final textScale = MediaQuery.textScalerOf(context)
        .scale(1.0)
        .clamp(1.0, 1.8);

    // The portfolio's DSE/CSE switch changes an Rx value. Observe it here so
    // this kept-alive tab filters again even when its controller isn't updated.
    return Obx(() {
      final selectedExchange = ExchangeService.currentFor(
        ExchangeScope.portfolio,
      );
      if (_lastExchange != null && _lastExchange != selectedExchange) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _scrollToTop();
        });
      }
      _lastExchange = selectedExchange;

      return VisibleGetBuilder<HomeController>(
        id: AppConstants.orderList,
        builder: (homeCotByOrder) {
          final isLoading = homeCotByOrder.isLoadingUserOrder;
          final isAsc = homeCotByOrder.isAscendingOrderList;
          final rawOrders = homeCotByOrder.userOrder.data;
          final items = isLoading
              ? const <OrderRowViewModel>[]
              : _orderCache.resolve(
                  rawOrders: rawOrders,
                  selectedExchange: selectedExchange,
                  selectedInstrument: homeCotByOrder.selectedInstrument,
                  isAsc: isAsc,
                  exchangeOfOrder: homeCotByOrder.exchangeOfOrder,
                  statusFilter: _statusFilter,
                  sideFilter: _sideFilter,
                );

          final baseExchangeOrders = isLoading || rawOrders == null
              ? const <UserOrder>[]
              : rawOrders.where((o) {
                  if (AppConfig.hasBothExchanges &&
                      homeCotByOrder.exchangeOfOrder(o) != selectedExchange) {
                    return false;
                  }
                  if (homeCotByOrder.selectedInstrument != 'All' &&
                      (o.name ?? '').trim() !=
                          homeCotByOrder.selectedInstrument.trim()) {
                    return false;
                  }
                  return true;
                }).toList();
          final sideFilteredOrders = _sideFilter == OrderSideFilter.all
              ? baseExchangeOrders
              : baseExchangeOrders
                    .where(
                      (o) => OrderListViewCache.matchesSide(o, _sideFilter),
                    )
                    .toList();
          final hasActiveFilter =
              _statusFilter != OrderStatusFilter.all ||
              _sideFilter != OrderSideFilter.all;

          final titleExtent = (22.0 + 54.0 * textScale).ceilToDouble();
          final toolbarExtent = isLoading
              ? 0.0
              : (12.0 + 28.0 * textScale).ceilToDouble();
          final stickyExtent = titleExtent + toolbarExtent;

          return RefreshIndicator(
            onRefresh: () async {
              homeCotByOrder.refreshUserOrderList();
            },
            child: CustomScrollView(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              scrollCacheExtent: const ScrollCacheExtent.pixels(600),
              slivers: [
                SliverToBoxAdapter(
                  child: _ClientCodeWidget(
                    homeCotByOrder: homeCotByOrder,
                    selectedExchange: selectedExchange,
                    onInstrumentChanged: _scrollToTop,
                  ),
                ),
                if (!isLoading &&
                    (baseExchangeOrders.isNotEmpty || hasActiveFilter))
                  SliverToBoxAdapter(
                    child: _OrderFilterStrip(
                      orders: sideFilteredOrders,
                      statusFilter: _statusFilter,
                      onStatusSelected: (next) {
                        if (_statusFilter == next) return;
                        setState(() => _statusFilter = next);
                        _scrollToTop();
                      },
                    ),
                  ),
                SliverToBoxAdapter(child: AppSpace.spaceH8),
                SliverPersistentHeader(
                  pinned: true,
                  delegate: _OrderListStickyHeaderDelegate(
                    extent: stickyExtent,
                    titleExtent: titleExtent,
                    isActionViewExpanded: isActionViewExpanded,
                    showSummaryBar: !isLoading,
                    showSideFilter:
                        baseExchangeOrders.isNotEmpty || hasActiveFilter,
                    sideFilter: _sideFilter,
                    orderCount: items.length,
                    isAsc: isAsc,
                    backgroundColor: theme.scaffoldBackgroundColor,
                    tapBgColor: context.tapBg,
                    buttonColor: context.buttonColor,
                    textColor: context.textColor,
                    onSideSelected: (next) {
                      setState(() {
                        _sideFilter = _sideFilter == next
                            ? OrderSideFilter.all
                            : next;
                      });
                      _scrollToTop();
                    },
                    onToggleView: toggleView,
                    onToggleSort: () {
                      homeCotByOrder.isAscendingOrderList =
                          !(homeCotByOrder.isAscendingOrderList);
                      homeCotByOrder.update([AppConstants.orderList]);
                      _scrollToTop();
                    },
                  ),
                ),
                if (isLoading)
                  const SliverFillRemaining(
                    hasScrollBody: true,
                    child: OrderListLoader(),
                  )
                else if (items.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            hasActiveFilter
                                ? 'No matching orders'
                                : 'No orders found',
                          ),
                          if (hasActiveFilter) ...[
                            const SizedBox(height: 8),
                            TextButton(
                              key: const Key('order_filter_reset'),
                              onPressed: () {
                                setState(() {
                                  _statusFilter = OrderStatusFilter.all;
                                  _sideFilter = OrderSideFilter.all;
                                });
                              },
                              child: const Text('Reset Filters'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                else
                  SliverList.builder(
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index];
                      return RepaintBoundary(
                        key: ValueKey(item.rowKey),
                        child: OrderHistoryRow(
                          order: item.order,
                          formattedTime: item.formattedTime,
                          homeCotByOrder: homeCotByOrder,
                          isActionViewExpanded: isActionViewExpanded,
                        ),
                      );
                    },
                  ),
                const SliverToBoxAdapter(child: SizedBox(height: 16)),
              ],
            ),
          );
        },
      );
    });
  }
}

// ----------------------------------------------------------------------
//  Pinned Sticky Header (Column Titles + Total Orders / View / Sort Bar)
// ----------------------------------------------------------------------
class _OrderListStickyHeaderDelegate extends SliverPersistentHeaderDelegate {
  const _OrderListStickyHeaderDelegate({
    required this.extent,
    required this.titleExtent,
    required this.isActionViewExpanded,
    required this.showSummaryBar,
    required this.showSideFilter,
    required this.sideFilter,
    required this.orderCount,
    required this.isAsc,
    required this.backgroundColor,
    required this.tapBgColor,
    required this.buttonColor,
    required this.textColor,
    required this.onSideSelected,
    required this.onToggleView,
    required this.onToggleSort,
  });

  final double extent;
  final double titleExtent;
  final bool isActionViewExpanded;
  final bool showSummaryBar;
  final bool showSideFilter;
  final OrderSideFilter sideFilter;
  final int orderCount;
  final bool isAsc;
  final Color backgroundColor;
  final Color tapBgColor;
  final Color buttonColor;
  final Color textColor;
  final ValueChanged<OrderSideFilter> onSideSelected;
  final VoidCallback onToggleView;
  final VoidCallback onToggleSort;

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
    final textTheme = Theme.of(context).textTheme;
    final isDark = context.isDark;
    final posColor = QuoteUIHelper.positiveColor(context);
    final negColor = QuoteUIHelper.negativeColor(context);
    final muted = QuoteUIHelper.labelColor(context);

    Widget buildSidePill({
      required Key key,
      required String label,
      required bool selected,
      required Color activeColor,
      required VoidCallback onTap,
    }) {
      return InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const .symmetric(horizontal: 7, vertical: 3.5),
          decoration: BoxDecoration(
            color: selected
                ? activeColor.withValues(alpha: isDark ? 0.25 : 0.14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: selected ? activeColor : hexToColor("#DFDFDF"),
              width: selected ? 1.0 : 0.8,
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: selected ? activeColor : muted,
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: extent,
      child: ColoredBox(
        color: backgroundColor,
        child: Column(
          mainAxisSize: MainAxisSize.max,
          children: [
            SizedBox(
              height: titleExtent,
              child: isActionViewExpanded
                  ? const _NewItemTitleWidget()
                  : const _OriginalItemTitleWidget(),
            ),
            if (showSummaryBar)
              Expanded(
                child: Padding(
                  padding: const .symmetric(horizontal: 10, vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Text(
                          'Total Orders: $orderCount',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (showSideFilter) ...[
                            buildSidePill(
                              key: const ValueKey('order_side_buy'),
                              label: 'BUY',
                              selected: sideFilter == OrderSideFilter.buy,
                              activeColor: posColor,
                              onTap: () => onSideSelected(OrderSideFilter.buy),
                            ),
                            const SizedBox(width: 4),
                            buildSidePill(
                              key: const ValueKey('order_side_sell'),
                              label: 'SELL',
                              selected: sideFilter == OrderSideFilter.sell,
                              activeColor: negColor,
                              onTap: () => onSideSelected(OrderSideFilter.sell),
                            ),
                            const SizedBox(width: 6),
                          ],
                          // 👈 View Toggle Button
                          InkWell(
                            onTap: onToggleView,
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const .symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: hexToColor("#DFDFDF"),
                                ),
                                borderRadius: BorderRadius.circular(6),
                                color: isActionViewExpanded
                                    ? buttonColor.withAlpha(26)
                                    : Colors.transparent,
                              ),
                              child: Icon(
                                isActionViewExpanded
                                    ? Icons.splitscreen
                                    : Icons.menu_open,
                                size: 16,
                                color: isActionViewExpanded
                                    ? buttonColor
                                    : textColor,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          // 👈 Sort Button
                          InkWell(
                            onTap: onToggleSort,
                            borderRadius: BorderRadius.circular(6),
                            child: Container(
                              padding: const .symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: hexToColor("#DFDFDF"),
                                ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.sort, size: 14, color: textColor),
                                  const SizedBox(width: 4),
                                  Text(
                                    isAsc ? 'Asc' : 'Des',
                                    style: textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w400,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _OrderListStickyHeaderDelegate oldDelegate) {
    return oldDelegate.extent != extent ||
        oldDelegate.titleExtent != titleExtent ||
        oldDelegate.isActionViewExpanded != isActionViewExpanded ||
        oldDelegate.showSummaryBar != showSummaryBar ||
        oldDelegate.showSideFilter != showSideFilter ||
        oldDelegate.sideFilter != sideFilter ||
        oldDelegate.orderCount != orderCount ||
        oldDelegate.isAsc != isAsc ||
        oldDelegate.backgroundColor != backgroundColor ||
        oldDelegate.tapBgColor != tapBgColor ||
        oldDelegate.buttonColor != buttonColor ||
        oldDelegate.textColor != textColor;
  }
}

// ----------------------------------------------------------------------
// ----------------------------------------------------------------------
class _OriginalItemTitleWidget extends StatelessWidget {
  const _OriginalItemTitleWidget();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const .symmetric(vertical: 8, horizontal: 12),
      decoration: BoxDecoration(color: context.tapBg),
      child: const Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          TitleAndSubTitleColumWidget(
            titleText: 'Symbol',
            subTitle: 'Time',
            subTitle2: 'Side',
            crossAxisAlignment: .start, // 👈 Start
          ),
          TitleAndSubTitleColumWidget(
            titleText: 'Quantity',
            subTitle: 'Price',
            subTitle2: 'Remaining Qty',
            crossAxisAlignment: .center, // 👈 Center
          ),
          TitleAndSubTitleColumWidget(
            titleText: 'Status',
            subTitle: 'Order Status',
            subTitle2: "",
            crossAxisAlignment: .end, // 👈 End
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------
// ----------------------------------------------------------------------
class _NewItemTitleWidget extends StatelessWidget {
  const _NewItemTitleWidget();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const .symmetric(vertical: 8, horizontal: 12),
      decoration: BoxDecoration(color: context.tapBg),
      child: Row(
        crossAxisAlignment: .center,
        children: [
          const Expanded(
            flex: 4,
            child: TitleAndSubTitleColumWidget(
              titleText: 'Symbol',
              subTitle: 'Time',
              subTitle2: 'Side',
              crossAxisAlignment: .start, // 👈 Start
            ),
          ),
          AppSpace.spaceW6,
          const Expanded(
            flex: 3,
            child: TitleAndSubTitleColumWidget(
              titleText: 'Quantity',
              subTitle: 'Price',
              subTitle2: 'Remaining Qty',
              crossAxisAlignment: .center, // 👈 Center
            ),
          ),
          AppSpace.spaceW6,
          const Expanded(
            flex: 3,
            child: TitleAndSubTitleColumWidget(
              titleText: 'Status',
              subTitle: 'Order Status',
              subTitle2: "Execution%",
              crossAxisAlignment: .end, // 👈 End
            ),
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------
//  Client Code & Instrument Dropdown
// ----------------------------------------------------------------------
class _ClientCodeWidget extends StatelessWidget {
  const _ClientCodeWidget({
    required this.homeCotByOrder,
    required this.selectedExchange,
    required this.onInstrumentChanged,
  });

  final HomeController homeCotByOrder;
  final StockExchange selectedExchange;
  final VoidCallback onInstrumentChanged;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final investorCode = homeCotByOrder.userInfo.userDetail?.investorCode ?? '';

    final decoration = BoxDecoration(
      border: Border.all(width: 1, color: hexToColor("#DFDFDF")),
      borderRadius: BorderRadius.circular(4),
    );

    return Padding(
      padding: const .symmetric(horizontal: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          Expanded(
            child: Container(
              padding: const .symmetric(vertical: 2, horizontal: 10),
              decoration: decoration,
              child: Column(
                crossAxisAlignment: .start,
                children: [
                  Text(
                    'Client Code',
                    style: textTheme.bodySmall?.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                  Text(
                    investorCode,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleLarge?.copyWith(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          ),
          AppSpace.spaceW16,
          Expanded(
            child: GestureDetector(
              onTapDown: (TapDownDetails details) {
                final position = details.globalPosition;
                final uniqueInstruments = <String>{'All'};
                final allOrders = homeCotByOrder.userOrder.data ?? const [];
                final filterByExchange = AppConfig.hasBothExchanges;
                for (final order in allOrders) {
                  if (filterByExchange &&
                      homeCotByOrder.exchangeOfOrder(order) !=
                          selectedExchange) {
                    continue;
                  }
                  final name = order.name?.trim();
                  if (name != null && name.isNotEmpty) {
                    uniqueInstruments.add(name);
                  }
                }
                showMenu(
                  context: context,
                  position: RelativeRect.fromLTRB(
                    position.dx,
                    position.dy + 30,
                    position.dx,
                    0,
                  ),
                  color: ColorConstants.primaryColor,
                  items: uniqueInstruments.map((instrumentName) {
                    return PopupMenuItem<String>(
                      value: instrumentName,
                      child: Text(
                        instrumentName,
                        style: textTheme.bodyMedium?.copyWith(
                          color:
                              homeCotByOrder.selectedInstrument ==
                                  instrumentName
                              ? ColorConstants.success
                              : Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onTap: () {
                        homeCotByOrder.changeInstrument(instrumentName);
                        onInstrumentChanged();
                      },
                    );
                  }).toList(),
                );
              },
              child: Container(
                padding: const .symmetric(vertical: 2, horizontal: 10),
                decoration: decoration,
                child: Column(
                  crossAxisAlignment: .start,
                  children: [
                    Text(
                      'Instrument',
                      style: textTheme.bodySmall?.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            homeCotByOrder.selectedInstrument,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.titleLarge?.copyWith(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        SvgPicture.asset(
                          AssetsConstants.dropManuIconSvg,
                          colorFilter: ColorFilter.mode(
                            context.isDarkMode
                                ? ColorConstants.white
                                : hexToColor('#988181'),
                            BlendMode.srcIn,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compact horizontal quick-filter bar for Order List statuses:
/// `All`, `Open`, `Filled`, `Partial`, `Rejected`, `Canceled`.
class _OrderFilterStrip extends StatelessWidget {
  const _OrderFilterStrip({
    required this.orders,
    required this.statusFilter,
    required this.onStatusSelected,
  });

  final List<UserOrder> orders;
  final OrderStatusFilter statusFilter;
  final ValueChanged<OrderStatusFilter> onStatusSelected;

  static const _statusOptions =
      <({String label, String keyTag, OrderStatusFilter filter})>[
        (label: 'All', keyTag: 'all', filter: OrderStatusFilter.all),
        (label: 'Open', keyTag: 'open', filter: OrderStatusFilter.open),
        (label: 'Filled', keyTag: 'filled', filter: OrderStatusFilter.filled),
        (
          label: 'Partial',
          keyTag: 'partial',
          filter: OrderStatusFilter.partial,
        ),
        (
          label: 'Rejected',
          keyTag: 'rejected',
          filter: OrderStatusFilter.rejected,
        ),
        (
          label: 'Canceled',
          keyTag: 'canceled',
          filter: OrderStatusFilter.canceled,
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
    final accent = ColorConstants.secondaryColorLight;
    final muted = QuoteUIHelper.labelColor(context);
    final negColor = QuoteUIHelper.negativeColor(context);

    final counts = <OrderStatusFilter, int>{
      for (final opt in _statusOptions) opt.filter: 0,
    };
    counts[OrderStatusFilter.all] = orders.length;
    for (final order in orders) {
      for (final opt in _statusOptions) {
        if (opt.filter == OrderStatusFilter.all) continue;
        if (OrderListViewCache.matchesStatus(order, opt.filter)) {
          counts[opt.filter] = (counts[opt.filter] ?? 0) + 1;
        }
      }
    }

    Widget buildChip({
      required Key key,
      required String label,
      required bool selected,
      required Color activeColor,
      required VoidCallback onTap,
    }) {
      return InkWell(
        key: key,
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
          decoration: BoxDecoration(
            color: selected
                ? activeColor.withValues(alpha: isDark ? 0.25 : 0.14)
                : context.tapBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? activeColor
                  : context.borderSideColor.withValues(alpha: 0.45),
              width: selected ? 1.0 : 0.7,
            ),
          ),
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 11,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
              color: selected ? activeColor : muted,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 0),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          spacing: 6,
          children: [
            for (final opt in _statusOptions)
              buildChip(
                key: ValueKey('order_filter_${opt.keyTag}'),
                label:
                    (counts[opt.filter] ?? 0) > 0 &&
                        opt.filter != OrderStatusFilter.all
                    ? '${opt.label} (${counts[opt.filter]})'
                    : opt.label,
                selected: statusFilter == opt.filter,
                activeColor: opt.filter == OrderStatusFilter.rejected
                    ? negColor
                    : accent,
                onTap: () => onStatusSelected(opt.filter),
              ),
          ],
        ),
      ),
    );
  }
}
