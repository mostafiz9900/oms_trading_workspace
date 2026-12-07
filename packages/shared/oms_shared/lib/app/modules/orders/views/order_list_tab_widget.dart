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
import '../../../data/services/exchange_service.dart';
import '../../../global_widgets/loaders/order_list_loader.dart';
import '../../../global_widgets/visible_get_builder.dart';
import '../../home/controllers/home_controller.dart';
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
    final textScale = MediaQuery.textScalerOf(
      context,
    ).scale(1.0).clamp(1.0, 1.8);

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
          final items = isLoading
              ? const <OrderRowViewModel>[]
              : _orderCache.resolve(
                  rawOrders: homeCotByOrder.userOrder.data,
                  selectedExchange: selectedExchange,
                  selectedInstrument: homeCotByOrder.selectedInstrument,
                  isAsc: isAsc,
                  exchangeOfOrder: homeCotByOrder.exchangeOfOrder,
                );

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
                SliverToBoxAdapter(child: AppSpace.spaceH8),
                SliverPersistentHeader(
                  pinned: true,
                  delegate: _OrderListStickyHeaderDelegate(
                    extent: stickyExtent,
                    titleExtent: titleExtent,
                    isActionViewExpanded: isActionViewExpanded,
                    showSummaryBar: !isLoading,
                    orderCount: items.length,
                    isAsc: isAsc,
                    backgroundColor: theme.scaffoldBackgroundColor,
                    tapBgColor: context.tapBg,
                    buttonColor: context.buttonColor,
                    textColor: context.textColor,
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
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: Text('No orders found')),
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
    required this.orderCount,
    required this.isAsc,
    required this.backgroundColor,
    required this.tapBgColor,
    required this.buttonColor,
    required this.textColor,
    required this.onToggleView,
    required this.onToggleSort,
  });

  final double extent;
  final double titleExtent;
  final bool isActionViewExpanded;
  final bool showSummaryBar;
  final int orderCount;
  final bool isAsc;
  final Color backgroundColor;
  final Color tapBgColor;
  final Color buttonColor;
  final Color textColor;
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
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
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
                          const SizedBox(width: 8),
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
                                  Icon(
                                    Icons.sort,
                                    size: 14,
                                    color: textColor,
                                  ),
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
                  final name = order.name;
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
