import 'package:material_ui/material_ui.dart';
import 'package:getxify/getxify.dart';

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/helpers/app_helper.dart';
import '../../../../core/utils/helpers/formatter_helper.dart';
import '../../../../data/enums/app_enum.dart';
import '../../../../data/models/order_confirm_holder.dart';
import '../../../../data/services/exchange_service.dart';
import '../../../../global_widgets/custom_button.dart';
import '../../../home/controllers/home_controller.dart';
import '../../../quote/views/local_widgets/quote_ui_helper.dart';
import 'trade_confirm_order.dart';
import 'trade_guide_content.dart';
import 'trade_info_icon.dart';
import 'trade_order_form.dart';

/// Bottom bar of the Trade page, always visible: order value and the
/// Buy / Sell button. The submit checks, messages and [OrderConfirmHolder]
/// are the same as before; a missing type / validity opens the form's
/// Advanced options ([advancedOpen]).
class TradeOrderBar extends StatelessWidget {
  const TradeOrderBar({super.key, required this.advancedOpen});

  final ValueNotifier<bool> advancedOpen;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.cardColor,
        border: Border(top: BorderSide(color: context.borderColor)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: context.isDark ? 0.3 : 0.06),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            // Lined up with the form on tablets / landscape.
            constraints: const BoxConstraints(
              maxWidth: TradeOrderForm.maxWidth,
            ),
            child: _content(context),
          ),
        ),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
      child: Row(
        spacing: 12,
        children: [
          // Order value
          Expanded(
            flex: 4,
            child: GetBuilder<HomeController>(
              id: 'total_amount_update',
              builder: (con) {
                final valueLabel = con.autoOrderPrice == null
                    ? 'Order value'
                    : 'Est. value';
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 1,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            valueLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              fontSize: 10.5,
                              color: QuoteUIHelper.labelColor(context),
                            ),
                          ),
                        ),
                        const TradeInfoIcon(
                          topic: TradeGuideTopic.review,
                          size: 12.5,
                        ),
                      ],
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '${NumberFormatter.bdFormat(con.totalAmount)} BDT',
                        maxLines: 1,
                        style: textTheme.titleMedium?.copyWith(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w700,
                          color: context.textColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          // Buy / Sell
          Expanded(
            flex: 5,
            child: GetBuilder<HomeController>(
              id: 'buy_sell_tab',
              builder: (con) {
                final isBuy = con.buySellTabActive == SideType2.BUY;
                final symbol = con.marketData.shortName ?? '';
                return CustomButton(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  height: 42,
                  width: double.infinity,
                  radius: 10,
                  backgroundColor: isBuy
                      ? TradeOrderForm.buyColor
                      : TradeOrderForm.sellColor,
                  onPressed: () => _submit(con),
                  title: '${isBuy ? 'Buy' : 'Sell'} $symbol'.trim(),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  /// Same checks, messages and [OrderConfirmHolder] as before, plus
  /// disclosed/min-qty and CSE trader-code validation across all exchange modes.
  void _submit(HomeController con) {
    FocusManager.instance.primaryFocus?.unfocus();
    final qtyText = con.qtyTextEditField.text.trim();
    final priceText = con.tradPriceTextEditField.text.trim();
    final disclosedText = con.disclosedQtyTextEditField.text.trim();
    final minQtyText = con.minQtyTextEditField.text.trim();
    final qty = int.tryParse(qtyText) ?? 0;
    // Not a Limit order: no price input (hidden); the best price from the
    // depth is used, 0 when the depth has none.
    final auto = con.autoOrderPrice;
    final price = auto ?? (double.tryParse(priceText) ?? 0.0);
    final disclosedQty = int.tryParse(disclosedText) ?? 0;
    final minQty = int.tryParse(minQtyText) ?? 0;

    if (con.marketData.orderBook == null) {
      Helpers.snackbarForErorr2(bodyText: 'Select instrument');
    } else if (con.selectOrderType == null) {
      Helpers.snackbarForErorr2(bodyText: 'Select order type');
    } else if (con.selectType == null) {
      advancedOpen.value = true;
      Helpers.snackbarForErorr2(bodyText: 'Select type');
    } else if (con.selectValidity == null) {
      advancedOpen.value = true;
      Helpers.snackbarForErorr2(bodyText: 'Select validity');
    } else if (qty <= 0) {
      // Empty, 0 or not a number.
      Helpers.snackbarForErorr2(bodyText: 'Input qty');
    } else if (auto == null && price <= 0) {
      // Empty, 0 / 0.0 / 0.00 or not a number.
      Helpers.snackbarForErorr2(bodyText: 'Input price');
    } else if (disclosedQty > 0 && qty < disclosedQty) {
      Helpers.snackbarForErorr2(
        bodyText: 'Qty. cannot be less than Disclosed Qty. ($disclosedQty)',
      );
    } else if (minQty > 0 && minQty > qty) {
      advancedOpen.value = true;
      Helpers.snackbarForErorr2(
        bodyText: 'Min Qty. cannot be greater than Qty. ($qty)',
      );
    } else if (con.isCseOrderFor(ExchangeScope.quoteTrade) &&
        (con.userInfo.userDetail?.cseTraderCode?.isEmpty ?? true)) {
      Helpers.snackbarForErorr2(
        bodyText: HomeState.cseTraderCodeMissingMessage,
      );
    } else {
      final orderConfirmData = OrderConfirmHolder(
        sideType: con.buySellTabActive,
        marketData: con.marketData,
        orderType: con.selectOrderType,
        type: con.selectType,
        validity: con.selectValidity,
        qty: qtyText,
        disclosedQty: disclosedText.isEmpty ? "0" : disclosedText,
        minQty: minQtyText.isEmpty ? '0' : minQtyText,
        price: price,
        exchange: con.orderExchange,
        session: con.orderSession,
      );
      // One confirm screen at a time.
      TradeConfirmOrders.open(orderConfirmData);
    }
  }
}
