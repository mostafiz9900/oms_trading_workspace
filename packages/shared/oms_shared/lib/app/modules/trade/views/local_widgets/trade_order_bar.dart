import 'package:material_ui/material_ui.dart';
import 'package:getxify/getxify.dart';

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/helpers/app_helper.dart';
import '../../../../core/utils/helpers/formatter_helper.dart';
import '../../../../data/enums/app_enum.dart';
import '../../../../data/models/order_confirm_holder.dart';
import '../../../../global_widgets/custom_button.dart';
import '../../../home/controllers/home_controller.dart';
import 'trade_confirm_order.dart';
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
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Row(
        spacing: 12,
        children: [
          // Order value
          Expanded(
            flex: 4,
            child: GetBuilder<HomeController>(
              id: 'total_amount_update',
              builder: (con) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 1,
                children: [
                  Text(
                    'Order value',
                    maxLines: 1,
                    style: textTheme.bodySmall?.copyWith(
                      fontSize: 11,
                      color: context.textColor.withValues(alpha: 0.6),
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      '${NumberFormatter.bdFormat(con.totalAmount)} BDT',
                      maxLines: 1,
                      style: textTheme.titleMedium?.copyWith(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: context.textColor,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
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
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  height: 46,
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

  /// Same checks, messages and [OrderConfirmHolder] as before.
  void _submit(HomeController con) {
    FocusManager.instance.primaryFocus?.unfocus();
    if (con.selectOrderType == null) {
      Helpers.snackbarForErorr2(bodyText: 'Select order type');
    } else if (con.selectType == null) {
      advancedOpen.value = true;
      Helpers.snackbarForErorr2(bodyText: 'Select type');
    } else if (con.selectValidity == null) {
      advancedOpen.value = true;
      Helpers.snackbarForErorr2(bodyText: 'Select validity');
    } else if ((int.tryParse(con.qtyTextEditField.text) ?? 0) <= 0) {
      // Empty, 0 or not a number.
      Helpers.snackbarForErorr2(bodyText: 'Input qty');
    } else if ((double.tryParse(con.tradPriceTextEditField.text) ?? 0) <= 0) {
      // Empty, 0 / 0.0 / 0.00 or not a number.
      Helpers.snackbarForErorr2(bodyText: 'Input price');
    } else {
      final orderConfirmData = OrderConfirmHolder(
        sideType: con.buySellTabActive,
        marketData: con.marketData,
        orderType: con.selectOrderType,
        type: con.selectType,
        validity: con.selectValidity,
        qty: con.qtyTextEditField.text,
        disclosedQty: con.disclosedQtyTextEditField.text.isEmpty
            ? "0"
            : con.disclosedQtyTextEditField.text,
        minQty: con.minQtyTextEditField.text.isEmpty
            ? '0'
            : con.minQtyTextEditField.text,
        price: double.parse(con.tradPriceTextEditField.text),
      );
      // One confirm screen at a time.
      TradeConfirmOrders.open(orderConfirmData);
    }
  }
}
