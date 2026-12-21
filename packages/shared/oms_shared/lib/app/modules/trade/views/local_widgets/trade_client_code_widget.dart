import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/helpers/formatter_helper.dart';
import '../../../../core/values/app_config.dart';
import '../../../../core/values/colors.dart';
import '../../../../core/values/constants.dart';
import '../../../../core/values/storage.dart';
import '../../../../data/services/exchange_service.dart';
import '../../../../data/services/socket_db_service.dart';
import '../../../../data/services/storage_service.dart';
import '../../../../global_widgets/visible_get_builder.dart';
import '../../../home/controllers/home_controller.dart';
import '../../../portfolio/controllers/position_controller.dart';
import '../../../quote/views/local_widgets/quote_ui_helper.dart';
import '../../data/trade_execution_helper.dart';
import 'trade_guide_sheet.dart';

import 'package:material_ui/material_ui.dart';
import 'package:getxify/getxify.dart';

class TradeClientCodeWidget extends StatelessWidget {
  const TradeClientCodeWidget({super.key});

  /// Stable key for widget tests verifying the live saleable position text.
  static const Key saleableQtyKey = Key('trade_saleable_qty');

  /// Opens the "How to trade" guide (key for tests).
  static const Key guideButtonKey = Key('trade_guide_button');

  String _formatBalance(dynamic rawAmount) {
    final value = double.tryParse('$rawAmount') ?? 0.0;
    final parts = value.toStringAsFixed(2).split('.');
    final intPart = parts[0].replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
      (match) => '${match[1]},',
    );
    return '$intPart.${parts[1]}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final mutedLabelStyle = theme.textTheme.labelSmall?.copyWith(
      fontSize: 10.5,
      color: QuoteUIHelper.labelColor(context),
    );

    return GetBuilder<HomeController>(
      id: 'user_balance_update',
      builder: (homeConBalance) {
        // No balance yet: the card stays hidden, the guide stays reachable.
        if (homeConBalance.userBalanceData == null) {
          return const Align(
            alignment: Alignment.centerRight,
            child: _GuideButton(compact: true),
          );
        }

        final clientCode =
            homeConBalance.userInfo.userDetail?.investorCode
                    ?.trim()
                    .isNotEmpty ==
                true
            ? homeConBalance.userInfo.userDetail!.investorCode!.trim()
            : '--';
        final formattedBalance = _formatBalance(
          homeConBalance.userBalanceData?.amount,
        );
        final intradayAmount =
            homeConBalance.userBalanceData?.intradayAmount ?? 0.0;
        final hasWib =
            homeConBalance.userBalanceData?.canUsedIntradayAmount == true;
        final valueTextStyle = theme.textTheme.titleSmall?.copyWith(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        );

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? theme.colorScheme.surfaceContainerHigh.withValues(
                          alpha: 0.5,
                        )
                      : theme.colorScheme.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    width: 0.8,
                    color: context.borderSideColor.withValues(alpha: 0.65),
                  ),
                ),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        flex: 4,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.badge_outlined,
                                  size: 13.5,
                                  color: ColorConstants.secondaryColorLight,
                                ),
                                const SizedBox(width: 5),
                                Text('ID:', style: mutedLabelStyle),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    clientCode,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: valueTextStyle,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            _SaleablePositionRow(
                              mutedLabelStyle: mutedLabelStyle,
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 1,
                        margin: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        color: context.borderSideColor.withValues(alpha: 0.6),
                      ),
                      Expanded(
                        flex: 7,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _BalanceMetricRow(
                              valueKey: const Key('trade_cash_balance'),
                              icon: Icons.account_balance_wallet_outlined,
                              iconColor: const Color(0xFF16A34A),
                              label: 'Bal:',
                              value: formattedBalance,
                              labelStyle: mutedLabelStyle,
                              valueStyle: valueTextStyle,
                            ),

                            const SizedBox(height: 3),
                            _BalanceMetricRow(
                              valueKey: const Key('trade_intraday_balance'),
                              icon: Icons.bolt_rounded,
                              iconColor: hasWib
                                  ? const Color(0xFF16A34A)
                                  : ColorConstants.secondaryColorLight,
                              label: 'Intra:',
                              value: intradayAmount > 0
                                  ? _formatBalance(intradayAmount)
                                  : "0",
                              labelStyle: mutedLabelStyle,
                              valueStyle: valueTextStyle,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              // Open orders (Buy / Sell) for this share: kept for later use.
              // const _OpenOrdersForStockStrip(),
            ],
          ),
        );
      },
    );
  }
}

/// Uniform inline metric row used for `Bal:` and `Intra:` so both amounts
/// share identical label alignment, typography, and scale-down overflow safety.
class _BalanceMetricRow extends StatelessWidget {
  const _BalanceMetricRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.labelStyle,
    required this.valueStyle,
    this.valueKey,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final TextStyle? labelStyle;
  final TextStyle? valueStyle;
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 13.5, color: iconColor),
        const SizedBox(width: 4),
        Text(label, style: labelStyle),
        const SizedBox(width: 6),
        Expanded(
          child: Align(
            alignment: Alignment.centerRight,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                value,
                key: valueKey,
                maxLines: 1,
                textAlign: TextAlign.end,
                style: valueStyle,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// "Guide": opens the step-by-step "How to trade" manual.
class _GuideButton extends StatelessWidget {
  const _GuideButton({this.compact = false});

  /// One line ("How to trade"), used while the account card is hidden.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final accent = ColorConstants.secondaryColorLight;
    final label = Theme.of(context).textTheme.labelSmall
        ?.copyWith(fontSize: 10.5, fontWeight: FontWeight.w700, color: accent);
    return Semantics(
      button: true,
      label: 'How to trade guide',
      child: InkWell(
        key: TradeClientCodeWidget.guideButtonKey,
        borderRadius: BorderRadius.circular(8),
        onTap: TradeGuideSheet.open,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          child: compact
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 4,
                  children: [
                    Icon(Icons.menu_book_rounded, size: 15, color: accent),
                    Text('How to trade', style: label),
                  ],
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  spacing: 2,
                  children: [
                    Icon(Icons.menu_book_rounded, size: 18, color: accent),
                    // At most 48 px wide: a large phone font shrinks the label.
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 48),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text('Guide', maxLines: 1, style: label),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

/// Displays the selected instrument's live saleable position (`sellable_position`)
/// directly under the client ID. Subscribes only to instrument changes and
/// [PositionController.saleableUpdateId] so 500ms market ticks do not rebuild it.
class _SaleablePositionRow extends StatelessWidget {
  const _SaleablePositionRow({required this.mutedLabelStyle});

  final TextStyle? mutedLabelStyle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return VisibleGetBuilder<HomeController>(
      id: 'selectedInstrument',
      builder: (homeCon) {
        if (!Get.isRegistered<PositionController>()) {
          if (StorageService.readSync<String>(StorageConstants.token) != null &&
              Get.isRegistered<WebSocketService>()) {
            final posCon = Get.put(PositionController());
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!posCon.isClosed && !posCon.isInitialized) {
                posCon.initializePosition();
              }
            });
          } else {
            return _buildRow(theme, valueText: '0', hasHoldings: false);
          }
        }
        return VisibleGetBuilder<PositionController>(
          id: PositionController.saleableUpdateId,
          builder: (posCon) {
            if (!posCon.isInitialized &&
                !posCon.isLoading &&
                posCon.positions.data == null &&
                StorageService.readSync<String>(StorageConstants.token) !=
                    null &&
                (homeCon.userInfo.userDetail?.investorCode?.trim().isNotEmpty ??
                    false)) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (!posCon.isClosed && !posCon.isInitialized) {
                  posCon.initializePosition();
                }
              });
            }
            if (posCon.isPositionSnapshotPending) {
              return _buildRow(theme, valueText: '...', hasHoldings: false);
            }
            final qty = posCon.saleableQtyFor(homeCon.marketData);
            final formatted = NumberFormatter.bdFormat(qty, decimalPlaces: 0);
            return _buildRow(theme, valueText: formatted, hasHoldings: qty > 0);
          },
        );
      },
    );
  }

  Widget _buildRow(
    ThemeData theme, {
    required String valueText,
    required bool hasHoldings,
  }) {
    final accentColor = hasHoldings
        ? const Color(0xFF16A34A)
        : theme.textTheme.bodySmall?.color?.withValues(alpha: 0.7);
    return Row(
      children: [
        Icon(Icons.inventory_2_outlined, size: 13.5, color: accentColor),
        const SizedBox(width: 5),
        Text('Pos:', style: mutedLabelStyle),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            valueText,
            key: TradeClientCodeWidget.saleableQtyKey,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: hasHoldings ? const Color(0xFF16A34A) : null,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

/// Compact 1-line warning strip shown ONLY when the user already has working
/// open order(s) for the currently selected instrument — helps prevent
/// accidental duplicate orders. Tapping opens Portfolio -> Order List.
// Not shown for now (see the commented line in the card); kept for later.
// ignore: unused_element
class _OpenOrdersForStockStrip extends StatelessWidget {
  const _OpenOrdersForStockStrip();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    const accent = Color(0xFFD97706);

    return VisibleGetBuilder<HomeController>(
      id: 'selectedInstrument',
      builder: (home) {
        return VisibleGetBuilder<HomeController>(
          id: AppConstants.orderList,
          builder: (orderCon) {
            Widget buildStrip() {
              final rawOrders = (orderCon.userOrder.data?.isNotEmpty == true)
                  ? orderCon.userOrder.data!
                  : orderCon.userOrderList;
              final openOrders = TradeExecutionHelper.openOrdersForInstrument(
                rawOrders,
                home.marketData,
                predicate: (order) =>
                    home.canActOnOrder(order, scope: ExchangeScope.quoteTrade),
              );
              if (openOrders.isEmpty) return const SizedBox.shrink();

              final stats = TradeExecutionHelper.summarizeOpenOrders(
                openOrders,
              );
              final buyColor = QuoteUIHelper.positiveColor(context);
              final sellColor = QuoteUIHelper.negativeColor(context);
              final labelColor = isDark ? Colors.amber.shade300 : accent;

              Widget buildSummaryContent() {
                if (openOrders.length == 1) {
                  final first = openOrders.first;
                  final side = (first.side ?? '').trim().toUpperCase();
                  final qty = TradeExecutionHelper.openOrderRemainingQty(first);
                  final limit = first.limit ?? 0.0;
                  final sideColor = side == 'BUY'
                      ? buyColor
                      : (side == 'SELL' ? sellColor : labelColor);
                  final qtyFormatted = NumberFormatter.bdFormat(
                    qty,
                    decimalPlaces: 0,
                  );
                  return Text.rich(
                    TextSpan(
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: labelColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                      children: [
                        const TextSpan(text: 'Open: '),
                        TextSpan(
                          text: '$side $qtyFormatted',
                          style: TextStyle(color: sideColor),
                        ),
                        if (limit > 0)
                          TextSpan(
                            text: ' @ ${NumberFormatter.bdFormat(limit)}',
                          ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  );
                }

                return FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${stats.totalCount} Open',
                        maxLines: 1,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: labelColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      if (stats.buyCount > 0) ...[
                        const SizedBox(width: 6),
                        _OpenSideChip(
                          key: const Key('trade_open_buy_chip'),
                          text:
                              'BUY ${stats.buyCount} (${NumberFormatter.bdFormat(stats.buyQty, decimalPlaces: 0)})',
                          color: buyColor,
                          isDark: isDark,
                        ),
                      ],
                      if (stats.sellCount > 0) ...[
                        const SizedBox(width: 5),
                        _OpenSideChip(
                          key: const Key('trade_open_sell_chip'),
                          text:
                              'SELL ${stats.sellCount} (${NumberFormatter.bdFormat(stats.sellQty, decimalPlaces: 0)})',
                          color: sellColor,
                          isDark: isDark,
                        ),
                      ],
                    ],
                  ),
                );
              }

              return Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Material(
                  color: accent.withValues(alpha: isDark ? 0.16 : 0.10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(7),
                    side: BorderSide(
                      color: accent.withValues(alpha: 0.4),
                      width: 0.7,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: const Key('trade_open_orders_pill'),
                    onTap: () {
                      FocusManager.instance.primaryFocus?.unfocus();
                      if (AppConfig.hasBothExchanges &&
                          Get.isRegistered<ExchangeService>()) {
                        final exchangeService = Get.find<ExchangeService>();
                        exchangeService.select(
                          exchangeService.exchangeFor(ExchangeScope.quoteTrade),
                          scope: ExchangeScope.portfolio,
                        );
                      }
                      home.changeTabPortfolio(1);
                      home.changeCurrentIndex(4);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.pending_actions_rounded,
                            size: 13.5,
                            color: accent,
                          ),
                          const SizedBox(width: 5),
                          Expanded(child: buildSummaryContent()),
                          const SizedBox(width: 4),
                          Text(
                            'Orders',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: labelColor,
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            size: 14,
                            color: labelColor,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }

            if (AppConfig.hasBothExchanges &&
                Get.isRegistered<ExchangeService>()) {
              final exchangeService = Get.find<ExchangeService>();
              return Obx(() {
                // Subscribe to Quote/Trade exchange changes on DSE+CSE houses.
                exchangeService.selection(ExchangeScope.quoteTrade).value;
                return buildStrip();
              });
            }
            return buildStrip();
          },
        );
      },
    );
  }
}

class _OpenSideChip extends StatelessWidget {
  const _OpenSideChip({
    super.key,
    required this.text,
    required this.color,
    required this.isDark,
  });

  final String text;
  final Color color;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.22 : 0.12),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withValues(alpha: 0.4), width: 0.6),
      ),
      child: Text(
        text,
        maxLines: 1,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
