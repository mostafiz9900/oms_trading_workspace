import 'package:broker_config/broker_config.dart' show StockExchange;
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/modules/orders/views/order_details_view.dart';

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/helpers/app_helper.dart';
import '../../../../core/values/app_config.dart';
import '../../../../core/values/colors.dart';
import '../../../../core/values/constants.dart';
import '../../../../core/values/space.dart';
import '../../../../data/enums/app_enum.dart';
import '../../../../data/models/response/user_order.dart';
import '../../../../data/services/exchange_service.dart';
import '../../../../global_widgets/confirm_dialog.dart';
import '../../../../global_widgets/custom_container.dart';
import '../../../../global_widgets/loaders/order_list_loader.dart';
import '../../../../global_widgets/visible_get_builder.dart';
import '../../../home/controllers/home_controller.dart';
import 'order_form_dialog.dart';

/// Precomputed row data for the Order List so scroll frames never re-parse
/// timestamps or collide on duplicate backend order IDs.
class OrderRowViewModel {
  const OrderRowViewModel({
    required this.order,
    required this.rowKey,
    required this.formattedTime,
  });

  final UserOrder order;
  final String rowKey;
  final String formattedTime;
}

/// Memoizes the filtered, sorted order list and formatted local timestamps.
///
/// Recomputes only when the source list reference/length, exchange,
/// instrument filter, sort direction, or multi-exchange config changes —
/// skipping redundant clone/filter/sort work on view toggles and unrelated
/// rebuilds.
class OrderListViewCache {
  static const int _maxCachedTimestamps = 500;

  List<UserOrder>? _lastRawOrders;
  int _lastRawLength = -1;
  StockExchange? _lastExchange;
  String? _lastInstrument;
  bool? _lastIsAsc;
  bool? _lastHasBothExchanges;
  List<OrderRowViewModel> _cachedItems = const [];

  final Map<String, String> _formattedTimeCache = <String, String>{};

  String formatTimestamp(String? rawTimestamp) {
    if (rawTimestamp == null || rawTimestamp.isEmpty) return '';
    final cached = _formattedTimeCache[rawTimestamp];
    if (cached != null) return cached;

    if (_formattedTimeCache.length >= _maxCachedTimestamps) {
      _formattedTimeCache.clear();
    }
    final formatted = Helpers.convertTimestampToLocalTime(rawTimestamp) ?? '';
    _formattedTimeCache[rawTimestamp] = formatted;
    return formatted;
  }

  List<OrderRowViewModel> resolve({
    required List<UserOrder>? rawOrders,
    required StockExchange selectedExchange,
    required String selectedInstrument,
    required bool isAsc,
    required StockExchange Function(UserOrder) exchangeOfOrder,
  }) {
    final hasBothExchanges = AppConfig.hasBothExchanges;
    final currentLength = rawOrders?.length ?? 0;

    if (identical(_lastRawOrders, rawOrders) &&
        _lastRawLength == currentLength &&
        _lastExchange == selectedExchange &&
        _lastInstrument == selectedInstrument &&
        _lastIsAsc == isAsc &&
        _lastHasBothExchanges == hasBothExchanges) {
      return _cachedItems;
    }

    final filtered = <UserOrder>[];
    if (rawOrders != null) {
      final filterInstrument = selectedInstrument != 'All';
      for (final order in rawOrders) {
        if (hasBothExchanges && exchangeOfOrder(order) != selectedExchange) {
          continue;
        }
        if (filterInstrument && order.name != selectedInstrument) {
          continue;
        }
        filtered.add(order);
      }
    }

    filtered.sort((a, b) {
      final timeA = a.transactTime ?? '';
      final timeB = b.transactTime ?? '';
      return isAsc ? timeA.compareTo(timeB) : timeB.compareTo(timeA);
    });

    final seenKeys = <String, int>{};
    final items = List<OrderRowViewModel>.generate(filtered.length, (index) {
      final order = filtered[index];
      final baseKey =
          (order.clientOrderId != null && order.clientOrderId!.isNotEmpty)
          ? order.clientOrderId!
          : (order.orderId != null && order.orderId!.isNotEmpty)
          ? order.orderId!
          : 'order_$index';
      final count = seenKeys.update(baseKey, (v) => v + 1, ifAbsent: () => 0);
      final uniqueKey = count == 0 ? baseKey : '${baseKey}_$count';

      return OrderRowViewModel(
        order: order,
        rowKey: uniqueKey,
        formattedTime: formatTimestamp(order.transactTime),
      );
    }, growable: false);

    _lastRawOrders = rawOrders;
    _lastRawLength = currentLength;
    _lastExchange = selectedExchange;
    _lastInstrument = selectedInstrument;
    _lastIsAsc = isAsc;
    _lastHasBothExchanges = hasBothExchanges;
    _cachedItems = items;
    return items;
  }
}

// ----------------------------------------------------------------------
//  Standalone Order History Widget (kept for direct callers/tests)
// ----------------------------------------------------------------------
class OrderHistoryWidget extends StatefulWidget {
  final bool isActionViewExpanded;
  final VoidCallback onToggleView;

  const OrderHistoryWidget({
    super.key,
    required this.isActionViewExpanded,
    required this.onToggleView,
  });

  @override
  State<OrderHistoryWidget> createState() => _OrderHistoryWidgetState();
}

class _OrderHistoryWidgetState extends State<OrderHistoryWidget> {
  final OrderListViewCache _cache = OrderListViewCache();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    // The portfolio's DSE/CSE switch changes an Rx value. Observe it here so
    // this kept-alive tab filters again even when its controller isn't updated.
    return Obx(() {
      final selectedExchange = ExchangeService.currentFor(
        ExchangeScope.portfolio,
      );
      return VisibleGetBuilder<HomeController>(
        id: AppConstants.orderList,
        builder: (homeCotByOrder) {
          if (homeCotByOrder.isLoadingUserOrder) {
            return const OrderListLoader();
          }

          final isAsc = homeCotByOrder.isAscendingOrderList;
          final items = _cache.resolve(
            rawOrders: homeCotByOrder.userOrder.data,
            selectedExchange: selectedExchange,
            selectedInstrument: homeCotByOrder.selectedInstrument,
            isAsc: isAsc,
            exchangeOfOrder: homeCotByOrder.exchangeOfOrder,
          );

          return Column(
            children: [
              //  Sorting & View Toggle Header
              Padding(
                padding: const .symmetric(horizontal: 10, vertical: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Total Orders: ${items.length}',
                      style: textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Row(
                      children: [
                        // 👈 View Toggle Button
                        InkWell(
                          onTap: widget.onToggleView,
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const .symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              border: Border.all(color: hexToColor("#DFDFDF")),
                              borderRadius: BorderRadius.circular(6),
                              color: widget.isActionViewExpanded
                                  ? context.buttonColor.withAlpha(26)
                                  : Colors.transparent,
                            ),
                            child: Icon(
                              widget.isActionViewExpanded
                                  ? Icons.splitscreen
                                  : Icons.menu_open,
                              size: 16,
                              color: widget.isActionViewExpanded
                                  ? context.buttonColor
                                  : context.textColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // 👈 Sort Button
                        InkWell(
                          onTap: () {
                            homeCotByOrder.isAscendingOrderList =
                                !(homeCotByOrder.isAscendingOrderList);
                            homeCotByOrder.update([AppConstants.orderList]);
                          },
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const .symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              border: Border.all(color: hexToColor("#DFDFDF")),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.sort,
                                  size: 14,
                                  color: context.textColor,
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

              //  Main ListView
              Expanded(
                child: items.isEmpty
                    ? const Center(child: Text('No orders found'))
                    : ListView.builder(
                        scrollCacheExtent: const ScrollCacheExtent.pixels(600),
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final item = items[index];
                          return RepaintBoundary(
                            key: ValueKey(item.rowKey),
                            child: OrderHistoryRow(
                              order: item.order,
                              formattedTime: item.formattedTime,
                              homeCotByOrder: homeCotByOrder,
                              isActionViewExpanded: widget.isActionViewExpanded,
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      );
    });
  }
}

// ----------------------------------------------------------------------
//  Single Order Row (Original 3-Dot OR Expanded Action Wrap)
// ----------------------------------------------------------------------
class OrderHistoryRow extends StatelessWidget {
  const OrderHistoryRow({
    super.key,
    required this.order,
    required this.formattedTime,
    required this.homeCotByOrder,
    required this.isActionViewExpanded,
  });

  final UserOrder order;
  final String formattedTime;
  final HomeController homeCotByOrder;
  final bool isActionViewExpanded;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    if (!isActionViewExpanded) {
      return _buildOriginalRow(context, textTheme);
    }
    return _buildNewRow(context, textTheme);
  }

  // ----------------------------------------------------------------------
  //  Original Row Widget (Flex 4, 2, 4 with 3-Dots)
  // ----------------------------------------------------------------------
  Widget _buildOriginalRow(BuildContext context, TextTheme textTheme) {
    final bool isExpired = order.status?.trim().toLowerCase() == 'expired';

    return CustomContainerWidget(
      backgroundColor: context.tapBg,
      margin: const .symmetric(vertical: 3, horizontal: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: .start,
        children: [
          Expanded(
            flex: 4,
            child: InkWell(
              onTap: () => Get.to(() => OrderDetailsView(userOrder: order)),
              child: Column(
                crossAxisAlignment: .start,
                children: [
                  Text(
                    order.name ?? "",
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: context.textColor,
                    ),
                  ),
                  Text(
                    formattedTime,
                    style: textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w400,
                      fontSize: 12,
                    ),
                  ),
                  RichText(
                    text: TextSpan(
                      text: order.side ?? "",
                      style: textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                        color: order.side == "BUY"
                            ? ColorConstants.success
                            : ColorConstants.error,
                      ),
                      children: [
                        TextSpan(
                          text: order.ordType == null
                              ? ""
                              : ' (${order.ordType ?? ""})',
                          style: textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w500,
                            fontSize: 12,
                            color: context.textColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          AppSpace.spaceW6,
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: .center,
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${order.sentQty ?? ""}',
                  style: textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    color: context.buttonColor,
                  ),
                ),
                Text(
                  '${order.limit ?? ""}',
                  style: textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                    fontSize: 12,
                  ),
                ),
                Text(
                  '${order.remainingQty ?? ""}',
                  style: textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          AppSpace.spaceW6,
          Expanded(
            flex: 4,
            child: Column(
              crossAxisAlignment: .end,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Container(
                  padding: const .symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: ColorConstants.error,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    order.status ?? "",
                    style: textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w400,
                      fontSize: 10,
                      color: ColorConstants.white,
                    ),
                  ),
                ),
                AppSpace.spaceH8,
                Container(
                  padding: const .symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: ColorConstants.success,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    order.orderStatus ?? "",
                    maxLines: 2,
                    style: textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w400,
                      fontSize: 10,
                      color: ColorConstants.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          AppSpace.spaceW8,
          isExpired
              ? const SizedBox(width: 28)
              : SizedBox(
                  width: 28,
                  child: _Original3DotMenu(
                    order: order,
                    homeCotByOrder: homeCotByOrder,
                  ),
                ),
          AppSpace.spaceW4,
        ],
      ),
    );
  }

  // ----------------------------------------------------------------------
  //  New Row Widget (Flex 4, 3, 3 with Status Check & Action Wrap)
  // ----------------------------------------------------------------------
  Widget _buildNewRow(BuildContext context, TextTheme textTheme) {
    final bool isExpired = order.status?.trim().toLowerCase() == 'expired';

    return Container(
      margin: const .symmetric(vertical: 4, horizontal: 4),
      padding: const .symmetric(vertical: 8, horizontal: 8),
      decoration: BoxDecoration(
        color: order.side == "BUY"
            ? Colors.greenAccent.withAlpha(10)
            : Colors.redAccent.withAlpha(10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: context.borderSideColor.withAlpha(102)),
      ),
      child: Column(
        crossAxisAlignment: .start,
        children: [
          InkWell(
            onTap: () => Get.to(() => OrderDetailsView(userOrder: order)),
            child: Row(
              crossAxisAlignment: .center,
              children: [
                Expanded(
                  flex: 4,
                  child: Column(
                    crossAxisAlignment: .start,
                    children: [
                      Text(
                        order.name ?? "",
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: context.textColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        formattedTime,
                        style: textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w400,
                          fontSize: 11,
                        ),
                      ),
                      const SizedBox(height: 2),
                      RichText(
                        text: TextSpan(
                          text: order.side ?? "",
                          style: textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                            color: order.side == "BUY"
                                ? ColorConstants.success
                                : ColorConstants.error,
                          ),
                          children: [
                            TextSpan(
                              text: order.ordType == null
                                  ? ""
                                  : ' (${order.ordType ?? ""})',
                              style: textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w500,
                                fontSize: 11,
                                color: context.textColor.withAlpha(179),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                AppSpace.spaceW6,

                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: .center,
                    children: [
                      Text(
                        '${order.sentQty ?? ""}', //exequite qty = cumQty, price =limit,terget qty = sentQty,
                        style: textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: context.buttonColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${order.limit ?? ""}',
                        style: textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w500,
                          fontSize: 12,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "${order.remainingQty}",
                        style: textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                          color: context.textColor.withAlpha(204),
                        ),
                      ),
                    ],
                  ),
                ),
                AppSpace.spaceW6,

                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: .end,
                    children: [
                      Text(
                        order.status ?? "",
                        style: textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                          fontSize: 12,
                          color: ColorConstants
                              .error, // 👈 Old UI Error/Status Color
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        order.orderStatus ?? "",
                        maxLines: 2,
                        textAlign: TextAlign.right,
                        style: textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                          color: ColorConstants
                              .success, // 👈 Old UI Success/Status Color
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        order.execution ?? "",
                        maxLines: 2,
                        textAlign: TextAlign.right,
                        style: textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: 11,
                          color: order.side == "BUY"
                              ? ColorConstants.success
                              : ColorConstants.error,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          if (!isExpired) ...[
            const Padding(
              padding: .symmetric(vertical: 8),
              child: Divider(height: 1, thickness: 0.6),
            ),
            SizedBox(
              width: double.infinity,
              child: _OrderActionWrapWidget(
                order: order,
                homeCotByOrder: homeCotByOrder,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------
//  3-Dot Menu Logic
// ----------------------------------------------------------------------
class _Original3DotMenu extends StatelessWidget {
  final UserOrder order;
  final HomeController homeCotByOrder;

  const _Original3DotMenu({required this.order, required this.homeCotByOrder});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return GestureDetector(
      onTapDown: (TapDownDetails details) {
        final position = details.globalPosition;
        final status = order.status ?? '';
        final orderStatus = order.orderStatus ?? '';
        final bool isDuplicateDisabled =
            status == 'Expired' ||
            orderStatus == 'REJECTED' ||
            orderStatus == 'REPLACED' ||
            (orderStatus == 'Z' && status == 'Working') ||
            status == 'Terminated';

        showMenu(
          context: context,
          position: RelativeRect.fromLTRB(
            position.dx + 20,
            position.dy + 20,
            0,
            0,
          ),
          shadowColor: Colors.red,
          color: ColorConstants.primaryColor,
          items: [
            if (!status.contains('Terminated') && !status.contains('Done')) ...[
              _buildMenuItem(0, Icons.edit, 'Modify', textTheme, () {
                if (!homeCotByOrder.canActOnOrder(
                  order,
                  scope: ExchangeScope.portfolio,
                )) {
                  Helpers.snackbarForErorr2(
                    bodyText: homeCotByOrder.orderOnOtherExchangeMessage(
                      order,
                      scope: ExchangeScope.portfolio,
                    ),
                  );
                } else if (order.side == 'BUY' || order.side == 'SELL') {
                  showOrderFormDialog(order, scope: ExchangeScope.portfolio);
                }
              }),
              if (!orderStatus.contains('CANCELED'))
                _buildMenuItem(2, Icons.cancel, 'Cancel Order', textTheme, () {
                  Helpers.showCustomDialog(
                    context,
                    child: ConfirmDialog(
                      title: 'Cancel Order',
                      message: 'Are you sure you want to cancel this order?',
                      onConfirm: () {
                        homeCotByOrder.orderCancelSubmitted(
                          'ORDER_CANCEL_REQUEST',
                          order,
                          scope: ExchangeScope.portfolio,
                        );
                      },
                    ),
                  );
                }),
            ],
            if (!isDuplicateDisabled) ...[
              _buildMenuItem(1, Icons.copy, 'Duplicate', textTheme, () {
                Helpers.showCustomDialog(
                  context,
                  child: ConfirmDialog(
                    title: 'Duplicate Confirmation',
                    message: 'Are you sure?',
                    onConfirm: () {
                      homeCotByOrder.orderDuplicateSubmitted(
                        ActionsType.ORDER,
                        order: order,
                        scope: ExchangeScope.portfolio,
                      );
                    },
                  ),
                );
              }),
            ],
            _buildMenuItem(5, Icons.list_alt, 'Order Status', textTheme, () {
              Helpers.showCustomDialog(
                context,
                child: ConfirmDialog(
                  title: 'Order Status',
                  message:
                      'Are you sure you want to proceed with this order?\n\n'
                      'Total Qty : ${order.sentQty ?? 0}\n'
                      'Executed Qty : ${order.cumQty ?? 0}\n'
                      'Remaining Qty : ${order.leavesQty ?? 0}\n'
                      'Price : ৳${order.limit ?? 0.0}',
                  onConfirm: () {
                    homeCotByOrder.orderStatusChangeConfirmSubmitted(
                      ActionsType.ORDER_STATUS,
                      order,
                      scope: ExchangeScope.portfolio,
                    );
                  },
                ),
              );
            }),
            _buildMenuItem(
              6,
              Icons.info_outline,
              'Order Details',
              textTheme,
              () {
                Get.to(() => OrderDetailsView(userOrder: order));
              },
            ),
            _buildMenuItem(7, Icons.close, 'Close', textTheme, () {}),
          ],
        );
      },
      child: Icon(Icons.more_vert, color: context.textColor, size: 28),
    );
  }

  PopupMenuItem<int> _buildMenuItem(
    int value,
    IconData icon,
    String text,
    TextTheme textTheme,
    VoidCallback onTap,
  ) {
    return PopupMenuItem<int>(
      value: value,
      onTap: onTap,
      child: Row(
        children: [
          Icon(icon, size: 22),
          const SizedBox(width: 12),
          Text(
            text,
            style: textTheme.bodyMedium?.copyWith(color: Colors.white),
          ),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------
//  Extended Wrap Actions
// ----------------------------------------------------------------------
class _OrderActionWrapWidget extends StatelessWidget {
  final UserOrder order;
  final HomeController homeCotByOrder;

  const _OrderActionWrapWidget({
    required this.order,
    required this.homeCotByOrder,
  });

  @override
  Widget build(BuildContext context) {
    final status = order.status ?? "";
    final orderStatus = order.orderStatus ?? "";

    final bool isDuplicateDisabled =
        status == 'Expired' ||
        orderStatus == 'REJECTED' ||
        orderStatus == 'REPLACED' ||
        (orderStatus == 'Z' && status == 'Working') ||
        status == 'Terminated';

    final bool canModify =
        !status.contains('Terminated') && !status.contains('Done');
    final bool canCancel = canModify && !orderStatus.contains('CANCELED');

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      alignment: WrapAlignment.end,
      children: [
        if (canModify)
          _ActionChip(
            icon: Icons.edit_rounded,
            label: 'Modify',
            color: Colors.blueAccent,
            onTap: () {
              if (!homeCotByOrder.canActOnOrder(
                order,
                scope: ExchangeScope.portfolio,
              )) {
                Helpers.snackbarForErorr2(
                  bodyText: homeCotByOrder.orderOnOtherExchangeMessage(
                    order,
                    scope: ExchangeScope.portfolio,
                  ),
                );
              } else if (order.side == 'BUY' || order.side == 'SELL') {
                showOrderFormDialog(order, scope: ExchangeScope.portfolio);
              }
            },
          ),

        if (canCancel)
          _ActionChip(
            icon: Icons.cancel_outlined,
            label: 'Cancel',
            color: Colors.redAccent,
            onTap: () {
              Helpers.showCustomDialog(
                context,
                child: ConfirmDialog(
                  title: 'Cancel Order',
                  message: 'Are you sure you want to cancel this order?',
                  onConfirm: () => homeCotByOrder.orderCancelSubmitted(
                    'ORDER_CANCEL_REQUEST',
                    order,
                    scope: ExchangeScope.portfolio,
                  ),
                ),
              );
            },
          ),

        if (!isDuplicateDisabled)
          _ActionChip(
            icon: Icons.copy_rounded,
            label: 'Duplicate',
            color: Colors.orangeAccent,
            onTap: () {
              Helpers.showCustomDialog(
                context,
                child: ConfirmDialog(
                  title: 'Duplicate Confirmation',
                  message: 'Are you sure you want to duplicate?',
                  onConfirm: () {
                    homeCotByOrder.orderDuplicateSubmitted(
                      ActionsType.ORDER,
                      order: order,
                      scope: ExchangeScope.portfolio,
                    );
                  },
                ),
              );
            },
          ),

        _ActionChip(
          icon: Icons.list_alt_rounded,
          label: 'Status',
          color: Colors.teal,
          onTap: () {
            Helpers.showCustomDialog(
              context,
              child: ConfirmDialog(
                title: 'Order Status',
                message:
                    'Are you sure you want to proceed with this order?\n\n'
                    'Total Qty : ${order.sentQty ?? 0}\n'
                    'Executed Qty : ${order.cumQty ?? 0}\n'
                    'Remaining Qty : ${order.leavesQty ?? 0}\n'
                    'Price : ৳${order.limit ?? 0.0}',
                onConfirm: () {
                  homeCotByOrder.orderStatusChangeConfirmSubmitted(
                    ActionsType.ORDER_STATUS,
                    order,
                    scope: ExchangeScope.portfolio,
                  );
                },
              ),
            );
          },
        ),

        _ActionChip(
          icon: Icons.info_outline_rounded,
          label: 'Details',
          color: context.textColor.withAlpha(153),
          onTap: () {
            Get.to(() => OrderDetailsView(userOrder: order));
          },
        ),
      ],
    );
  }
}

class _ActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ActionChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: onTap,
      child: Container(
        padding: const .symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: color.withAlpha(20),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: color.withAlpha(77), width: 0.5),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
