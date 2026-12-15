import 'package:material_ui/material_ui.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:getxify/getxify.dart';
import 'package:broker_config/broker_config.dart' show StockExchange;
import 'package:intl/intl.dart';

import '../../../core/utils/extensions/app_context.dart';
import '../../../core/values/app_config.dart';
import '../../../core/values/constants.dart';
import '../../../data/models/response/market_model.dart';
import '../../../data/models/response/order_alert_model.dart';
import '../../../data/services/cse_market_service.dart';
import '../../../global_widgets/custom_app_bar.dart';
import '../../../global_widgets/empty_widget.dart';
import '../../home/controllers/home_controller.dart';

class OrderAlertView extends HookWidget {
  const OrderAlertView({super.key});

  @override
  Widget build(BuildContext context) {
    final List<String> filterItems = [
      'All',
      'New',
      'Filled',
      'Partially Filled',
      'Replaced',
      'Pending',
      'Canceled',
      'Rejected',
    ];

    final selectedFilter = useState<String>('All');
    final isDark = context.isDark;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: CustomAppBar(
        titleText: 'Order Alerts',
        titleFontSize: 16,
        isBackButtonIcon: true,
        backButtonOnClick: () => Get.back(),
        right: Padding(
          padding: const EdgeInsets.only(right: 12.0),
          child: PopupMenuButton<String>(
            initialValue: selectedFilter.value,
            onSelected: (String value) {
              selectedFilter.value = value;
            },
            itemBuilder: (context) => filterItems
                .map(
                  (item) => PopupMenuItem<String>(
                    value: item,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            item,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: selectedFilter.value == item
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              color: selectedFilter.value == item
                                  ? theme.colorScheme.primary
                                  : context.textColor,
                            ),
                          ),
                        ),
                        if (selectedFilter.value == item)
                          Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: theme.colorScheme.primary,
                          ),
                      ],
                    ),
                  ),
                )
                .toList(),
            child: Container(
              height: 30,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.06)
                    : context.tapBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: context.borderSideColor.withValues(alpha: 0.65),
                  width: 0.8,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    selectedFilter.value,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: context.textColor,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 16,
                    color: context.textColor.withValues(alpha: 0.7),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: GetBuilder<HomeController>(
        id: AppConstants.orderAlertsUpdate,
        builder: (controller) {
          String getBackendStatus(String filterName) {
            switch (filterName) {
              case 'New':
                return 'NEW';
              case 'Filled':
                return 'FILLED';
              case 'Partially Filled':
                return 'PARTIALLY_FILLED';
              case 'Replaced':
                return 'REPLACED';
              case 'Pending':
                return 'Z';
              case 'Canceled':
                return 'CANCELED';
              case 'Rejected':
                return 'REJECTED';
              default:
                return '';
            }
          }

          if (controller.orderAlertsList.isEmpty) {
            return const Center(
              child: EmptyWidget(title: 'No order alerts yet'),
            );
          }

          List<OrderAlertModel> filteredAlerts = controller.orderAlertsList;
          final backendStatus = getBackendStatus(selectedFilter.value);

          if (backendStatus.isNotEmpty) {
            filteredAlerts = filteredAlerts.where((alert) {
              return alert.execType?.toUpperCase() == backendStatus;
            }).toList();
          }

          if (filteredAlerts.isEmpty) {
            return Center(
              child: Text(
                'No alerts found for "${selectedFilter.value}"',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: context.textColor.withValues(alpha: 0.6),
                  fontWeight: FontWeight.w500,
                ),
              ),
            );
          }

          final headerBg = isDark
              ? theme.colorScheme.surfaceContainerHigh
              : const Color(0xFFE8F5E9);
          final evenRowBg = theme.scaffoldBackgroundColor;
          final oddRowBg = isDark
              ? theme.colorScheme.surfaceContainerHigh.withValues(alpha: 0.35)
              : const Color(0xFFFAFAFA);
          final filledRowBg = isDark
              ? Colors.blue.withValues(alpha: 0.14)
              : const Color(0xFFE3F2FD);

          return Column(
            children: [
              Container(
                color: headerBg,
                padding: const EdgeInsets.symmetric(
                  horizontal: 16.0,
                  vertical: 12.0,
                ),
                child: Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: Text(
                        'Time',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: context.textColor,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 5,
                      child: Text(
                        'Investor Timeline',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: context.textColor,
                        ),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        'Exec Type',
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: context.textColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  itemCount: filteredAlerts.length,
                  separatorBuilder: (_, _) =>
                      Divider(height: 1, color: context.dividerColor),
                  itemBuilder: (context, index) {
                    final alert = filteredAlerts[index];
                    final isFilled =
                        alert.execType?.toUpperCase() == 'TRADE' ||
                        alert.status?.toUpperCase() == 'FILLED';
                    final rowColor = isFilled
                        ? filledRowBg
                        : (index.isEven ? evenRowBg : oddRowBg);

                    return Material(
                      color: rowColor,
                      child: InkWell(
                        onTap: () => _openAlertSymbol(controller, alert),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16.0,
                            vertical: 12.0,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 2,
                                child: Text(
                                  _formatTime(alert.transactTime),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: context.textColor.withValues(
                                      alpha: 0.85,
                                    ),
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 5,
                                child: Text(
                                  _buildTimelineText(alert),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: context.textColor,
                                  ),
                                ),
                              ),
                              Expanded(
                                flex: 2,
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: Text(
                                    alert.execType ?? '--',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: _getStatusColor(
                                        alert.execType,
                                        isDark: isDark,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _openAlertSymbol(HomeController homeCon, OrderAlertModel alert) {
    final sym = alert.symbol?.trim().toUpperCase() ?? '';
    if (sym.isEmpty) return;

    // The stock's own exchange: the DSE list first, then the CSE feed. Quote
    // and Trade switch to it, so an order is never sent to the other one.
    MarketModel? match;
    var exchange = StockExchange.dse;
    for (final m in homeCon.marketList) {
      if ((m.shortName ?? '').trim().toUpperCase() == sym &&
          m.orderBook != null) {
        match = m;
        break;
      }
    }
    if (match == null && Get.isRegistered<CseMarketService>()) {
      for (final m in Get.find<CseMarketService>().quotes) {
        if ((m.shortName ?? '').trim().toUpperCase() == sym &&
            m.orderBook != null) {
          match = m;
          exchange = StockExchange.cse;
          break;
        }
      }
    }
    if (match == null || match.orderBook == null) return;

    // Pop OrderAlert route FIRST so HomeView is active before switching tabs.
    Get.back();
    homeCon.goBottomNabBarPage(
      1,
      match.orderBook!,
      selectedMarket: match,
      // Single-exchange houses keep the only exchange they have.
      targetExchange: AppConfig.hasBothExchanges ? exchange : null,
    );
    homeCon.loadComanyDividentEPS(match.shortName ?? sym);
  }

  String _formatTime(String? timeStr) {
    if (timeStr == null || timeStr.isEmpty) return '--:--:--';
    try {
      DateTime dt = DateTime.parse(timeStr);
      return DateFormat('HH:mm:ss').format(dt);
    } catch (_) {
      return timeStr.length >= 19 ? timeStr.substring(11, 19) : timeStr;
    }
  }

  String _buildTimelineText(OrderAlertModel alert) {
    final side = alert.side?.toUpperCase() ?? '';
    final qty = alert.qty?.toString() ?? '0';
    final symbol = alert.symbol ?? '';
    final client = alert.clientId ?? '';
    final status = alert.status?.toUpperCase() ?? '';

    return '$side $qty @$symbol @$client: $status';
  }

  Color _getStatusColor(String? status, {required bool isDark}) {
    final st = status?.toUpperCase() ?? '';
    if (st == 'NEW') {
      return isDark ? Colors.lightBlueAccent : Colors.blue.shade700;
    }
    if (st == 'FILLED' || st == 'TRADE') {
      return isDark ? Colors.greenAccent.shade400 : Colors.green.shade700;
    }
    if (st == 'CANCELED' || st == 'REJECTED' || st == 'EXPIRED') {
      return isDark ? Colors.redAccent.shade200 : Colors.red.shade600;
    }
    if (st == 'PARTIALLY_FILLED' || st == 'REPLACED') {
      return isDark ? Colors.orangeAccent : Colors.orange.shade700;
    }
    return isDark ? Colors.white70 : Colors.black87;
  }
}
