import 'package:flutter/services.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/extensions/app_context.dart';
import '../../../core/utils/helpers/app_helper.dart';
import '../../../core/utils/helpers/formatter_helper.dart';
import '../../../core/values/app_config.dart';
import '../../../core/values/colors.dart';
// Quick Actions imports (temporarily disabled — uncomment with Quick Actions card)
// import '../../../data/enums/app_enum.dart';
// import '../../../data/models/response/market_model.dart';
import '../../../data/models/response/user_order.dart';
// import '../../../data/services/exchange_service.dart';
// import '../../../global_widgets/confirm_dialog.dart';
import '../../../global_widgets/custom_app_bar.dart';
import '../../../global_widgets/secure_screen.dart';
import '../../home/controllers/home_controller.dart';
import '../../quote/views/local_widgets/quote_ui_helper.dart';
// import 'local_widgets/order_form_dialog.dart';
import 'local_widgets/order_history_widget.dart';

class OrderDetailsView extends StatelessWidget {
  const OrderDetailsView({super.key, required this.userOrder});
  final UserOrder userOrder;

  Color _getStatusColor(String? status, BuildContext context) {
    switch ((status ?? '').trim().toUpperCase()) {
      case 'FILLED':
        return QuoteUIHelper.positiveColor(context);
      case 'PARTIALLY_FILLED':
      case 'PARTIALLY FILLED':
        return Colors.orange;
      case 'CANCELED':
      case 'CANCELLED':
        return QuoteUIHelper.labelColor(context);
      case 'REJECTED':
        return QuoteUIHelper.negativeColor(context);
      case 'NEW':
      case 'REPLACED':
        return ColorConstants.secondaryColorLight;
      default:
        return context.textColor;
    }
  }

  /* Quick Actions helper (temporarily disabled)
  MarketModel? _findQuoteMarket(HomeController home) {
    final quotes = home.portfolioFeed.quotes;
    final targetOb = userOrder.orderBookId;
    final targetName = (userOrder.name ?? '').trim().toUpperCase();
    MarketModel? fallback;
    for (final q in quotes) {
      if (q.orderBook == null) continue;
      if (targetOb != null && q.orderBook == targetOb) return q;
      if (targetName.isNotEmpty) {
        final matchName =
            (q.shortName ?? '').trim().toUpperCase() == targetName ||
            (q.filterName ?? '').trim().toUpperCase() == targetName ||
            (q.ticker ?? '').trim().toUpperCase() == targetName;
        if (matchName) {
          if ((q.group ?? '').trim().toUpperCase() == 'PUBLIC') return q;
          fallback ??= q;
        }
      }
    }
    return fallback;
  }
  */

  void _copyOrderId(BuildContext context, String value) {
    Clipboard.setData(ClipboardData(text: value));
    HapticFeedback.selectionClick();
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger != null) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Copied Order ID: $value'),
            duration: const Duration(seconds: 2),
          ),
        );
    } else {
      Helpers.snackBarForSuccess2(bodyText: 'Copied Order ID: $value');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
    final posColor = QuoteUIHelper.positiveColor(context);
    final negColor = QuoteUIHelper.negativeColor(context);
    final muted = QuoteUIHelper.labelColor(context);
    final accent = ColorConstants.secondaryColorLight;

    final side = (userOrder.side ?? '').trim().toUpperCase();
    final isBuy = side == 'BUY';
    final sideColor = isBuy ? posColor : negColor;

    final status = userOrder.status ?? '';
    final orderStatus = userOrder.orderStatus ?? '';
    final statusColor = _getStatusColor(orderStatus, context);

    final progress = OrderListViewCache.fillProgress(userOrder);
    final pctText = OrderListViewCache.formatFillPercent(userOrder);
    final sentQty = userOrder.sentQty ?? 0;
    final execQty = OrderListViewCache.executedQty(userOrder);

    final rejectReason = (userOrder.rejectionReason ?? '').trim();
    final hasReject = OrderListViewCache.hasMeaningfulRejectionReason(
      rejectReason,
    );

    final hasHome = Get.isRegistered<HomeController>();
    final home = hasHome ? Get.find<HomeController>() : null;
    final exchangeName = home != null
        ? home.exchangeOfOrder(userOrder).name.toUpperCase()
        : (userOrder.exchange?.trim().toUpperCase() ??
              AppConfig.defaultExchange.name.toUpperCase());

    /* Quick Actions eligibility (temporarily disabled)
    final isExpired = status.trim().toLowerCase() == 'expired';
    final canModify =
        !isExpired && !status.contains('Terminated') && !status.contains('Done');
    final canCancel = canModify && !orderStatus.contains('CANCELED');
    final canDuplicate =
        !isExpired &&
        status != 'Expired' &&
        orderStatus != 'REJECTED' &&
        orderStatus != 'REPLACED' &&
        !(orderStatus == 'Z' && status == 'Working') &&
        status != 'Terminated';
    final quoteMarket = home != null ? _findQuoteMarket(home) : null;
    final hasAnyAction =
        hasHome && (canModify || canCancel || canDuplicate || quoteMarket != null);
    */

    final rows = <_DetailItem>[
      if (AppConfig.hasBothExchanges)
        _DetailItem('Exchange', exchangeName, valueColor: accent),
      if ((userOrder.orderId ?? '').trim().isNotEmpty)
        _DetailItem(
          'Order ID',
          userOrder.orderId!.trim(),
          copyable: true,
        ),
      if ((userOrder.clientOrderId ?? '').trim().isNotEmpty &&
          userOrder.clientOrderId!.trim() != (userOrder.orderId ?? '').trim())
        _DetailItem('Client Order ID', userOrder.clientOrderId!.trim()),
      _DetailItem('Client A/C', userOrder.clientCode ?? '--'),
      _DetailItem('Order Type', userOrder.ordType ?? '--'),
      if ((userOrder.timeInForce ?? '').trim().isNotEmpty)
        _DetailItem('Time in Force', userOrder.timeInForce!.trim()),
      _DetailItem(
        'Total Qty',
        NumberFormatter.bdFormat(sentQty, decimalPlaces: 0),
      ),
      _DetailItem(
        'Executed Qty',
        NumberFormatter.bdFormat(userOrder.cumQty ?? 0, decimalPlaces: 0),
      ),
      _DetailItem(
        'Leaves Qty',
        NumberFormatter.bdFormat(userOrder.leavesQty ?? 0, decimalPlaces: 0),
      ),
      _DetailItem('Remaining Qty', '${userOrder.remainingQty ?? 0}'),
      if ((userOrder.displayQty ?? 0) > 0)
        _DetailItem(
          'Disclosed Qty',
          NumberFormatter.bdFormat(userOrder.displayQty!, decimalPlaces: 0),
        ),
      if ((userOrder.minQty ?? 0) > 0)
        _DetailItem(
          'Min Qty',
          NumberFormatter.bdFormat(userOrder.minQty!, decimalPlaces: 0),
        ),
      _DetailItem(
        'Execution%',
        (userOrder.execution ?? '').trim().isNotEmpty
            ? userOrder.execution!.trim()
            : pctText,
      ),
      _DetailItem(
        'Limit Price',
        NumberFormatter.bdFormat(userOrder.limit ?? 0.0),
      ),
      _DetailItem(
        'Avg Exec. Price',
        NumberFormatter.bdFormat(userOrder.avgPx ?? 0.0),
      ),
      _DetailItem(
        'Gross Amount',
        NumberFormatter.bdFormat(userOrder.grossTradeAmt ?? 0.0),
      ),
      _DetailItem('Order Status', orderStatus, valueColor: statusColor),
      _DetailItem('Status', status),
      if ((userOrder.tradeDate ?? '').trim().isNotEmpty)
        _DetailItem('Trade Date', userOrder.tradeDate!.trim()),
      if ((userOrder.settlDate ?? '').trim().isNotEmpty)
        _DetailItem('Settle Date', userOrder.settlDate!.trim()),
      _DetailItem(
        'Reason',
        hasReject ? rejectReason : 'N/A',
        valueColor: hasReject ? negColor : null,
      ),
      _DetailItem(
        'Time',
        Helpers.convertTimestampToLocalTime(userOrder.transactTime) ?? '',
        valueFontSize: 13,
      ),
    ];

    return SecureScreen(
      child: SafeArea(
      child: Scaffold(
        appBar: CustomAppBar(
          backButtonOnClick: () => Get.back(),
          isBackButtonIcon: true,
          titleText: 'Order Details',
          right: const SizedBox(),
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  // 1. Hero Header Card
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      color: context.cardColor,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: context.borderSideColor.withValues(alpha: 0.7),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Row(
                                spacing: 6,
                                children: [
                                  Flexible(
                                    child: Text(
                                      userOrder.name ?? '--',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                            fontSize: 17,
                                            fontWeight: FontWeight.w800,
                                            color: context.textColor,
                                          ),
                                    ),
                                  ),
                                  if (AppConfig.hasBothExchanges)
                                    _BadgePill(
                                      text: exchangeName,
                                      color: accent,
                                      isDark: isDark,
                                    ),
                                ],
                              ),
                            ),
                            if (side.isNotEmpty) ...[
                              const SizedBox(width: 6),
                              _BadgePill(
                                text: side,
                                color: sideColor,
                                isDark: isDark,
                                filled: true,
                              ),
                            ],
                          ],
                        ),
                        Row(
                          children: [
                            if (orderStatus.isNotEmpty) ...[
                              Flexible(
                                child: _BadgePill(
                                  text: orderStatus,
                                  color: statusColor,
                                  isDark: isDark,
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Expanded(
                              child: Text(
                                sentQty > 0
                                    ? 'Exec ${NumberFormatter.bdFormat(execQty, decimalPlaces: 0)}/${NumberFormatter.bdFormat(sentQty, decimalPlaces: 0)} ($pctText)'
                                    : pctText,
                                textAlign: orderStatus.isNotEmpty
                                    ? TextAlign.right
                                    : TextAlign.left,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: progress > 0
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: progress > 0 ? sideColor : muted,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(3),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 4,
                            backgroundColor: context.borderSideColor.withValues(
                              alpha: isDark ? 0.42 : 0.55,
                            ),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              sideColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 2. Highlighted Rejection Banner (only when meaningful)
                  if (hasReject)
                    Container(
                      key: const Key('order_details_reject_banner'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: negColor.withValues(alpha: isDark ? 0.18 : 0.09),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: negColor.withValues(alpha: 0.4),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 8,
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            size: 17,
                            color: negColor,
                          ),
                          Expanded(
                            child: Text(
                              rejectReason,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: negColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  /* 3. Quick Actions Card (temporarily disabled — uncomment when ready)
                  if (hasAnyAction)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: context.cardColor,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: context.borderSideColor.withValues(alpha: 0.7),
                        ),
                      ),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          if (canModify)
                            _QuickActionButton(
                              key: const Key('order_details_modify_btn'),
                              icon: Icons.edit_rounded,
                              label: 'Modify',
                              color: Colors.blueAccent,
                              onTap: () {
                                if (!home!.canActOnOrder(
                                  userOrder,
                                  scope: ExchangeScope.portfolio,
                                )) {
                                  Helpers.snackbarForErorr2(
                                    bodyText: home.orderOnOtherExchangeMessage(
                                      userOrder,
                                      scope: ExchangeScope.portfolio,
                                    ),
                                  );
                                  return;
                                }
                                if (side == 'BUY' || side == 'SELL') {
                                  showOrderFormDialog(
                                    userOrder,
                                    scope: ExchangeScope.portfolio,
                                  );
                                }
                              },
                            ),
                          if (canCancel)
                            _QuickActionButton(
                              key: const Key('order_details_cancel_btn'),
                              icon: Icons.close_rounded,
                              label: 'Cancel',
                              color: negColor,
                              onTap: () {
                                if (!home!.canActOnOrder(
                                  userOrder,
                                  scope: ExchangeScope.portfolio,
                                )) {
                                  Helpers.snackbarForErorr2(
                                    bodyText: home.orderOnOtherExchangeMessage(
                                      userOrder,
                                      scope: ExchangeScope.portfolio,
                                    ),
                                  );
                                  return;
                                }
                                Helpers.showCustomDialog(
                                  context,
                                  child: ConfirmDialog(
                                    title: 'Cancel Order',
                                    message:
                                        'Are you sure you want to cancel this order?',
                                    confirmText: 'Yes, Cancel',
                                    color: negColor,
                                    onConfirm: () {
                                      home.orderCancelSubmitted(
                                        'ORDER_CANCEL_REQUEST',
                                        userOrder,
                                        scope: ExchangeScope.portfolio,
                                      );
                                      Navigator.of(context).maybePop();
                                    },
                                  ),
                                );
                              },
                            ),
                          if (canDuplicate)
                            _QuickActionButton(
                              key: const Key('order_details_duplicate_btn'),
                              icon: Icons.copy_rounded,
                              label: 'Duplicate',
                              color: Colors.orange,
                              onTap: () {
                                if (!home!.canActOnOrder(
                                  userOrder,
                                  scope: ExchangeScope.portfolio,
                                )) {
                                  Helpers.snackbarForErorr2(
                                    bodyText: home.orderOnOtherExchangeMessage(
                                      userOrder,
                                      scope: ExchangeScope.portfolio,
                                    ),
                                  );
                                  return;
                                }
                                Helpers.showCustomDialog(
                                  context,
                                  child: ConfirmDialog(
                                    title: 'Duplicate Confirmation',
                                    message:
                                        'Are you sure you want to duplicate?',
                                    confirmText: 'Yes',
                                    color: Colors.orange,
                                    onConfirm: () {
                                      home.orderDuplicateSubmitted(
                                        ActionsType.ORDER,
                                        order: userOrder,
                                        scope: ExchangeScope.portfolio,
                                      );
                                      Navigator.of(context).maybePop();
                                    },
                                  ),
                                );
                              },
                            ),
                          if (quoteMarket != null)
                            _QuickActionButton(
                              key: const Key('order_details_quote_btn'),
                              icon: Icons.show_chart_rounded,
                              label: 'Open Quote',
                              color: accent,
                              onTap: () {
                                if (Navigator.of(context).canPop()) {
                                  Get.back();
                                }
                                home!.goBottomNabBarPage(
                                  1,
                                  quoteMarket.orderBook!,
                                  sourceScope: ExchangeScope.portfolio,
                                  selectedMarket: quoteMarket,
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                  */

                  // 4. Full Details Key-Value Table
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: context.cardColor,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: context.borderSideColor.withValues(alpha: 0.7),
                      ),
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < rows.length; i++) ...[
                          _TitleAndValueRowWidget(
                            title: rows[i].title,
                            value: rows[i].value,
                            valueColor: rows[i].valueColor,
                            valueFontSize: rows[i].valueFontSize,
                            onCopy: rows[i].copyable
                                ? () => _copyOrderId(context, rows[i].value)
                                : null,
                          ),
                          if (i < rows.length - 1)
                            Divider(
                              height: 1,
                              color: context.dividerColor.withAlpha(110),
                            ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      ),
    );
  }
}

class _DetailItem {
  const _DetailItem(
    this.title,
    this.value, {
    this.valueColor,
    this.valueFontSize,
    this.copyable = false,
  });

  final String title;
  final String value;
  final Color? valueColor;
  final double? valueFontSize;
  final bool copyable;
}

class _BadgePill extends StatelessWidget {
  const _BadgePill({
    required this.text,
    required this.color,
    required this.isDark,
    this.filled = false,
  });

  final String text;
  final Color color;
  final bool isDark;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: filled ? color : color.withValues(alpha: isDark ? 0.2 : 0.12),
        borderRadius: BorderRadius.circular(6),
        border: filled
            ? null
            : Border.all(color: color.withValues(alpha: 0.35), width: 0.6),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: filled ? Colors.white : color,
        ),
      ),
    );
  }
}

/* Quick Action button widget (temporarily disabled)
class _QuickActionButton extends StatelessWidget {
  const _QuickActionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
    return Material(
      color: color.withValues(alpha: isDark ? 0.18 : 0.10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: color.withValues(alpha: 0.38), width: 0.7),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 5,
            children: [
              Icon(icon, size: 14, color: color),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
*/

class _TitleAndValueRowWidget extends StatelessWidget {
  const _TitleAndValueRowWidget({
    required this.title,
    required this.value,
    this.valueColor,
    this.valueFontSize,
    this.onCopy,
  });

  final String title;
  final String value;
  final Color? valueColor;
  final double? valueFontSize;
  final VoidCallback? onCopy;

  @override
  Widget build(BuildContext context) {
    final muted = QuoteUIHelper.labelColor(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            textAlign: TextAlign.left,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: muted,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    value,
                    textAlign: TextAlign.right,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontSize: valueFontSize ?? 13.5,
                      fontWeight: FontWeight.w600,
                      color: valueColor ?? context.textColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                if (onCopy != null) ...[
                  const SizedBox(width: 5),
                  InkWell(
                    key: const Key('order_details_copy_id'),
                    borderRadius: BorderRadius.circular(4),
                    onTap: onCopy,
                    child: Padding(
                      padding: const EdgeInsets.all(2),
                      child: Icon(
                        Icons.copy_rounded,
                        size: 13.5,
                        color: muted,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
