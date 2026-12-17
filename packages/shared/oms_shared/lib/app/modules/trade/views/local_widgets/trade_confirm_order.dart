import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/helpers/formatter_helper.dart';
import '../../../../core/utils/helpers/hex_color.dart';
import '../../../../core/utils/helpers/single_open_guard.dart';
import '../../../../core/values/app_config.dart';
import '../../../../core/values/colors.dart';
import '../../../../core/values/dimens.dart';
import '../../../../core/values/space.dart';
import '../../../../data/enums/app_enum.dart';
import '../../../../data/models/order_confirm_holder.dart';
import '../../../../global_widgets/custom_app_bar.dart';
import '../../../../global_widgets/custom_button.dart';
import '../../../../global_widgets/secure_screen.dart';
import '../../../home/controllers/home_controller.dart';
import '../../../portfolio/controllers/position_controller.dart';
import '../../../quote/views/local_widgets/quote_ui_helper.dart';
import '../../data/trade_execution_helper.dart';

import 'package:material_ui/material_ui.dart';
import 'package:getxify/getxify.dart';

class TradeConfirmOrders extends StatelessWidget {
  const TradeConfirmOrders({super.key, required this.orderConfirm});
  final OrderConfirmHolder orderConfirm;

  /// Busy from the Buy / Sell tap until this screen is closed: fast repeated
  /// taps pushed one confirm screen per tap, and after an order succeeded
  /// the ones left underneath broke Back (the app hung).
  static final SingleOpenGuard _guard = SingleOpenGuard();

  static bool get isOpen => _guard.isBusy;

  /// Opens the confirm screen once; taps while it is open are ignored.
  static Future<void> open(OrderConfirmHolder orderConfirm) => _guard.run<void>(
    () async {
      await Get.to<void>(() => TradeConfirmOrders(orderConfirm: orderConfirm));
    },
  );

  /// BUY / SELL colours of the Trade screen's order buttons.
  static final Color _buyColor = HexColor('#22C665');
  static final Color _sellColor = HexColor('#F70042');

  // Hidden from screenshots / recent apps (OWASP M-2).
  String _formattedConfirmPrice(OrderConfirmHolder holder) {
    final price = holder.price ?? 0.0;
    if (TradeMixin.isLimitOrderType(holder.orderType)) {
      return '$price';
    }
    // Market & Market At Best have no typed price input: show 0 on Confirm
    // while keeping Option 1 `holder.price` for Estimated Amount & gateway.
    return '0';
  }

  String? _orderTypeNote(OrderConfirmHolder holder) {
    final orderType = holder.orderType;
    if (TradeMixin.isLimitOrderType(orderType)) return null;
    final isBuy = holder.sideType == SideType2.BUY;
    final price = holder.price ?? 0.0;
    final sideLabel = isBuy ? 'ask' : 'bid';
    if (TradeMixin.isMarketOrderType(orderType)) {
      if (price > 0) {
        return 'Market order · Best $sideLabel (৳${NumberFormatter.bdFormat(price)}).';
      }
      return 'Market order · Executes at live market price.';
    }
    if (price > 0) {
      return 'Market At Best · 1st $sideLabel (৳${NumberFormatter.bdFormat(price)}); unfilled rests as Limit.';
    }
    return 'Market At Best · Matches 1st $sideLabel; unfilled rests as Limit.';
  }

  @override
  Widget build(BuildContext context) => SecureScreen(child: _page(context));

  Widget _page(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    // 🚀 গ্লোবাল GetBuilder রিমুভ করে দেওয়া হয়েছে! পেজটি এখন 100% স্ট্যাটিক ও ফাস্ট রেন্ডার হবে।
    return Scaffold(
      appBar: CustomAppBar(
        backButtonOnClick: () {
          Get.back();
        },
        isBackButtonIcon: true,
        searchButtonOnClick: () {},
        right: const SizedBox.shrink(),
      ),
      body: Padding(
        padding: AppSpace.pagePadding,
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppDimens.space25,
                ),
                height: AppDimens.space54,
                decoration: BoxDecoration(color: ColorConstants.blueColor),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      "Confirm Order",
                      style: textTheme.titleMedium?.copyWith(
                        color: ColorConstants.white,
                        fontSize: AppDimens.space16,
                      ),
                    ),
                  ],
                ),
              ),
              AppSpace.spaceH10,
              Row(
                mainAxisAlignment: MainAxisAlignment.start,
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 5,
                        horizontal: 10,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.start,
                        children: [
                          RichText(
                            text: TextSpan(
                              text: orderConfirm.marketData?.shortName ?? '',
                              style: textTheme.bodySmall?.copyWith(
                                fontSize: AppDimens.space17,
                                fontWeight: FontWeight.w700,
                                color: ColorConstants.success,
                              ),
                              children: [
                                TextSpan(
                                  text:
                                      ' ${orderConfirm.marketData?.marketType ?? ""}',
                                  style: textTheme.bodySmall?.copyWith(
                                    fontWeight: FontWeight.w400,
                                    fontSize: AppDimens.space12,
                                    color: context.textColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            orderConfirm.marketData?.fullName ?? "",
                            style: textTheme.bodySmall?.copyWith(
                              color: context.textColor,
                              fontSize: AppDimens.space11,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  AppSpace.spaceW16,
                  Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: 5,
                      horizontal: 10,
                    ),
                    child: Container(
                      height: 32,
                      width: AppDimens.space70,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: orderConfirm.sideType == SideType2.SELL
                            ? _sellColor
                            : _buyColor,
                        borderRadius: BorderRadius.circular(AppDimens.space5),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppDimens.space5,
                      ),
                      child: Text(
                        orderConfirm.sideType?.name ?? '',
                        textAlign: TextAlign.center,
                        style: textTheme.bodySmall?.copyWith(
                          fontSize: AppDimens.space17,
                          fontWeight: FontWeight.w700,
                          color: ColorConstants.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              AppSpace.spaceH10,
              Divider(height: 0.5, color: context.dividerColor),
              AppSpace.spaceH10,
              Container(
                padding: const EdgeInsets.symmetric(
                  vertical: AppDimens.space15,
                ),
                decoration: BoxDecoration(
                  color: context.isDark
                      ? HexColor('#17192B')
                      : HexColor('#F7FAFF'),
                  borderRadius: const BorderRadius.all(
                    Radius.circular(AppDimens.space10),
                  ),
                ),
                child: Column(
                  children: [
                    // A house on DSE and CSE: the exchange this order is sent to.
                    if (AppConfig.hasBothExchanges) ...[
                      _TitleAndValueRowWidget(
                        title: "Exchange",
                        value:
                            orderConfirm.exchange ??
                            Get.find<HomeController>().orderExchange,
                      ),
                      AppSpace.spaceH10,
                    ],
                    _TitleAndValueRowWidget(
                      title: "Price",
                      value: _formattedConfirmPrice(orderConfirm),
                    ),
                    if (_orderTypeNote(orderConfirm) case final note?) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            note,
                            key: const Key('trade_confirm_price_note'),
                            style: textTheme.bodySmall?.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: QuoteUIHelper.labelColor(context),
                            ),
                          ),
                        ),
                      ),
                    ],
                    AppSpace.spaceH10,
                    _TitleAndValueRowWidget(
                      title: "Quantity",
                      value: "${orderConfirm.qty ?? 0}",
                    ),
                    AppSpace.spaceH10,
                    _TitleAndValueRowWidget(
                      title: "Disclosed Qty",
                      value: "${orderConfirm.disclosedQty ?? 0}",
                    ),
                    AppSpace.spaceH10,
                    _TitleAndValueRowWidget(
                      title: "Order Type",
                      value: orderConfirm.orderType ?? "",
                    ),
                    AppSpace.spaceH10,
                    _TitleAndValueRowWidget(
                      title: "Validity",
                      value: orderConfirm.validity ?? "",
                    ),
                    if ((orderConfirm.type ?? '').trim().isNotEmpty) ...[
                      AppSpace.spaceH10,
                      _TitleAndValueRowWidget(
                        title: "Type",
                        value: orderConfirm.type!.trim(),
                      ),
                    ],
                    AppSpace.spaceH10,
                    _TitleAndValueRowWidget(
                      title: "Min Qty",
                      value: (orderConfirm.minQty ?? '').trim().isNotEmpty
                          ? orderConfirm.minQty!.trim()
                          : '0',
                    ),
                    AppSpace.spaceH10,
                    _TitleAndValueRowWidget(
                      title: "Estimated Amount",
                      value: _isMarketWithEmptyDepth(orderConfirm)
                          ? "Market (TBD)"
                          : ((orderConfirm.price ?? 0) *
                                    (double.tryParse(orderConfirm.qty ?? '0') ??
                                        0))
                                .toStringAsFixed(2),
                    ),
                    _PostOrderImpactCard(orderConfirm: orderConfirm),
                    AppSpace.spaceH10,
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppDimens.space15,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: CustomButton(
                              onPressed: () {
                                Get.back();
                              },
                              title: "Cancel",
                              backgroundColor: ColorConstants.redColor,
                              height: AppDimens.space54,
                            ),
                          ),
                          AppSpace.spaceW10,
                          Expanded(
                            // 🚀 MAGIC FIX: শুধুমাত্র সাবমিট বাটনটি GetBuilder দিয়ে মোড়ানো হয়েছে!
                            child: GetBuilder<HomeController>(
                              id: 'order_confirm_btn',
                              builder: (homeCon) {
                                return CustomButton(
                                  isLoading: homeCon.isOrderConfirmLoading,
                                  onPressed: () {
                                    final side = orderConfirm.sideType;
                                    if (side == null) return;
                                    homeCon.orderConfirmSubmitted(
                                      side,
                                      ActionsType.ORDER,
                                      confirmData: orderConfirm,
                                    );
                                  },
                                  title: "Confirm Order",
                                  backgroundColor: ColorConstants.blueColor,
                                  height: AppDimens.space54,
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

bool _isMarketWithEmptyDepth(OrderConfirmHolder holder) {
  final isNonLimit = !TradeMixin.isLimitOrderType(holder.orderType);
  final price = holder.price ?? 0.0;
  return isNonLimit && price <= 0;
}

/// Compact post-order cash / holding impact summary shown on the Confirm screen.
class _PostOrderImpactCard extends StatelessWidget {
  const _PostOrderImpactCard({required this.orderConfirm});

  final OrderConfirmHolder orderConfirm;

  @override
  Widget build(BuildContext context) {
    final isBuy = orderConfirm.sideType == SideType2.BUY;
    final isSell = orderConfirm.sideType == SideType2.SELL;
    if (!isBuy && !isSell) return const SizedBox.shrink();

    final qty = int.tryParse(orderConfirm.qty?.trim() ?? '') ?? 0;
    final price = orderConfirm.price ?? 0.0;
    final estAmount = price * qty;
    final theme = Theme.of(context);
    final isDark = context.isDark;
    final posColor = QuoteUIHelper.positiveColor(context);
    final negColor = QuoteUIHelper.negativeColor(context);

    final rows = <({String label, String value, Color? valueColor})>[];

    final isMarketEmptyDepth = _isMarketWithEmptyDepth(orderConfirm);
    if (isBuy && !isMarketEmptyDepth && Get.isRegistered<HomeController>()) {
      // Backend already includes intraday buying power in `amount`.
      final balance = Get.find<HomeController>().userBalanceData?.amount;
      if (balance != null) {
        final remaining = balance - estAmount;
        rows.add((
          label: 'Est. Remaining Cash',
          value: 'BDT ${NumberFormatter.bdFormat(remaining)}',
          valueColor: remaining < 0 ? negColor : null,
        ));
      }
    }

    if (isSell &&
        orderConfirm.marketData != null &&
        Get.isRegistered<PositionController>()) {
      final posCon = Get.find<PositionController>();
      final market = orderConfirm.marketData!;
      final saleable = posCon.saleableQtyFor(market);
      if (saleable > 0) {
        final remainingPos = (saleable - qty).clamp(0, saleable);
        rows.add((
          label: 'Est. Remaining Pos',
          value:
              '${NumberFormatter.bdFormat(remainingPos, decimalPlaces: 0)} shares',
          valueColor: null,
        ));
      }
      final pos = posCon.positionFor(market);
      final pnl = TradeExecutionHelper.computeSellPnlPreview(
        sellPrice: price,
        sellQty: qty,
        avgCost: pos?.avgPrice ?? 0.0,
      );
      if (pnl != null) {
        final isProfit = pnl.pnlAmount >= 0;
        final sign = isProfit ? '+' : '';
        rows.add((
          label: 'Est. Realized P&L',
          value:
              '$sign${NumberFormatter.bdFormat(pnl.pnlAmount)} ($sign${pnl.pnlPercent.toStringAsFixed(2)}%)',
          valueColor: isProfit ? posColor : negColor,
        ));
      }
    }

    if (rows.isEmpty) return const SizedBox.shrink();

    return Container(
      key: const Key('trade_confirm_impact_card'),
      margin: const EdgeInsets.fromLTRB(
        AppDimens.space15,
        10,
        AppDimens.space15,
        2,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isDark
            ? theme.colorScheme.surfaceContainerHigh.withValues(alpha: 0.45)
            : theme.colorScheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: context.borderSideColor.withValues(alpha: 0.55),
          width: 0.8,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const SizedBox(height: 5),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  rows[i].label,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 11.5,
                    color: QuoteUIHelper.labelColor(context),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    rows[i].value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.end,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: rows[i].valueColor ?? context.textColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TitleAndValueRowWidget extends StatelessWidget {
  const _TitleAndValueRowWidget({required this.title, required this.value});
  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.only(bottom: AppDimens.space5),
      decoration: BoxDecoration(
        color: context.isDark ? HexColor('#17192B') : HexColor("#F7FAFF"),
        border: Border(
          bottom: BorderSide(
            width: 1,
            color: ColorConstants.gray.alphaSafe(0.2),
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppDimens.space15),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              title,
              style: textTheme.titleSmall?.copyWith(
                color: context.textColor,
                fontSize: AppDimens.space14,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  value,
                  maxLines: 1,
                  style: textTheme.titleMedium?.copyWith(
                    color: context.textColor,
                    fontWeight: FontWeight.w700,
                    fontSize: AppDimens.space18,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
