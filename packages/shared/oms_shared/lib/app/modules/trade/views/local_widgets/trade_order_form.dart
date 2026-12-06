import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:getxify/getxify.dart';

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/helpers/app_helper.dart';
import '../../../../core/utils/helpers/formatter_helper.dart';
import '../../../../core/utils/helpers/hex_color.dart';
import '../../../../core/utils/helpers/zero_price_input_formatter.dart';
import '../../../../core/values/colors.dart';
import '../../../../data/enums/app_enum.dart';
import '../../../../data/models/order_confirm_holder.dart';
import '../../../../global_provider.dart';
import '../../../../global_widgets/custom_button.dart';
import '../../../../global_widgets/custom_dropdown.dart';
import '../../../home/controllers/home_controller.dart';
import 'trade_confirm_order.dart';

/// Trade order form: side, order type (dropdown), price, quantity, disclosed qty,
/// advanced options (validity, type, min qty), order value and the submit
/// button. Layout only: every value is read from and written to
/// [HomeController] exactly as before, and the submit checks and
/// [OrderConfirmHolder] are unchanged.
class TradeOrderForm extends StatefulWidget {
  const TradeOrderForm({super.key, required this.homeCon});

  final HomeController homeCon;

  /// Keys for tests.
  static const priceFieldKey = Key('trade_price_field');
  static const qtyFieldKey = Key('trade_qty_field');
  static const disclosedQtyFieldKey = Key('trade_disclosed_qty_field');
  static const minQtyFieldKey = Key('trade_min_qty_field');

  @override
  State<TradeOrderForm> createState() => _TradeOrderFormState();
}

class _TradeOrderFormState extends State<TradeOrderForm> {
  static final _buyColor = HexColor('#22C665');
  static final _sellColor = HexColor('#F70042');
  static const _quickQty = ['2', '5', '20', '100', '500', '1K'];

  /// Advanced options open (user's choice; also opened when a choice in it
  /// is missing).
  final _advancedOpen = ValueNotifier<bool>(false);

  HomeController get _con => widget.homeCon;

  @override
  void dispose() {
    _advancedOpen.dispose();
    super.dispose();
  }

  List<String> _options(Provider<List<String>> provider) =>
      ProviderScope.containerOf(context, listen: false).read(provider);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Buy / Sell
          GetBuilder<HomeController>(
            id: 'buy_sell_tab',
            builder: (con) => _SideSwitch(
              isBuy: con.buySellTabActive == SideType2.BUY,
              buyColor: _buyColor,
              sellColor: _sellColor,
              onBuy: () => con.setBuySellActive(SideType2.BUY),
              onSell: () => con.setBuySellActive(SideType2.SELL),
            ),
          ),
          const SizedBox(height: 14),

          // Order type
          GetBuilder<HomeController>(
            id: 'trade_dropdowns',
            builder: (con) => _Labeled(
              label: 'Order type',
              // The same dropdown as before (user, 2026-12-06).
              child: ClipRRect(
                borderRadius: _radius,
                child: OrderTypeDropdownListWidget(
                  height: _fieldHeight,
                  valueChanged: (String? value) {
                    con.changeOrderType(value!);
                  },
                  selectedValueNotifier: ValueNotifier<String?>(
                    con.selectOrderType,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Price
          _Labeled(
            label: 'Price (BDT)',
            child: _PriceStepper(con: _con),
          ),
          const SizedBox(height: 12),

          // Quantity + disclosed quantity
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              Expanded(
                child: _Labeled(
                  label: 'Quantity',
                  child: _NumberField(
                    key: TradeOrderForm.qtyFieldKey,
                    controller: _con.qtyTextEditField,
                    hint: '0',
                  ),
                ),
              ),
              Expanded(
                child: _Labeled(
                  label: 'Disclosed qty',
                  optional: true,
                  child: _NumberField(
                    key: TradeOrderForm.disclosedQtyFieldKey,
                    controller: _con.disclosedQtyTextEditField,
                    hint: '0',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Quick add quantity
          Row(
            spacing: 6,
            children: [
              for (final value in _quickQty)
                Expanded(
                  child: _QuickChip(
                    label: '+$value',
                    onTap: () => _con.updateQuantity(value),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),

          // Advanced options: validity, type, min qty
          GetBuilder<HomeController>(
            id: 'trade_dropdowns',
            builder: (con) => ValueListenableBuilder<bool>(
              valueListenable: _advancedOpen,
              builder: (context, open, _) => _AdvancedOptions(
                // A missing choice must stay visible, or Buy would refuse
                // with "Select validity" and nothing to pick on screen.
                open:
                    open ||
                    con.selectType == null ||
                    con.selectValidity == null,
                onToggle: () => _advancedOpen.value = !open,
                validity: con.selectValidity,
                type: con.selectType,
                minQty: con.minQtyTextEditField,
                children: [
                  _Labeled(
                    label: 'Validity',
                    child: _ChoiceSegment(
                      options: _options(validityProvider),
                      selected: con.selectValidity,
                      onSelected: con.changeValidity,
                    ),
                  ),
                  _Labeled(
                    label: 'Type',
                    child: _ChoiceSegment(
                      options: _options(typeProvider),
                      selected: con.selectType,
                      onSelected: con.changeType,
                    ),
                  ),
                  _Labeled(
                    label: 'Min qty',
                    optional: true,
                    child: _NumberField(
                      key: TradeOrderForm.minQtyFieldKey,
                      controller: con.minQtyTextEditField,
                      hint: '0',
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Order value
          GetBuilder<HomeController>(
            id: 'total_amount_update',
            builder: (con) => _OrderValue(amount: con.totalAmount),
          ),
          const SizedBox(height: 12),

          // Submit
          GetBuilder<HomeController>(
            id: 'buy_sell_tab',
            builder: (con) {
              final isBuy = con.buySellTabActive == SideType2.BUY;
              final symbol = con.marketData.shortName ?? '';
              return CustomButton(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                height: 50,
                radius: 12,
                backgroundColor: isBuy ? _buyColor : _sellColor,
                onPressed: () => _submit(con),
                title: '${isBuy ? 'Buy' : 'Sell'} $symbol'.trim(),
              );
            },
          ),
          const SizedBox(height: 100),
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
      _advancedOpen.value = true;
      Helpers.snackbarForErorr2(bodyText: 'Select type');
    } else if (con.selectValidity == null) {
      _advancedOpen.value = true;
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

// ----------------------------------------------------------------------
//  Pieces
// ----------------------------------------------------------------------
Color _muted(BuildContext context) => context.textColor.withValues(alpha: 0.6);

/// Selected chip / focused field: the house accent colour
/// (`OMS_BRAND_ACCENT_COLOR`), readable on light and dark. The app theme's
/// `colorScheme.primary` is black in light mode, not the brand.
Color _accent(BuildContext context) => ColorConstants.secondaryColorLight;

const _radius = BorderRadius.all(Radius.circular(10));
const _fieldHeight = 46.0;

/// Small label above a control; "optional" in a lighter tone.
class _Labeled extends StatelessWidget {
  const _Labeled({
    required this.label,
    required this.child,
    this.optional = false,
  });

  final String label;
  final Widget child;
  final bool optional;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Text.rich(
          TextSpan(
            text: label,
            style: style?.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: _muted(context),
            ),
            children: [
              if (optional)
                TextSpan(
                  text: '  optional',
                  style: style?.copyWith(
                    fontSize: 10.5,
                    color: context.textColor.withValues(alpha: 0.4),
                  ),
                ),
            ],
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        child,
      ],
    );
  }
}

class _SideSwitch extends StatelessWidget {
  const _SideSwitch({
    required this.isBuy,
    required this.buyColor,
    required this.sellColor,
    required this.onBuy,
    required this.onSell,
  });

  final bool isBuy;
  final Color buyColor;
  final Color sellColor;
  final VoidCallback onBuy;
  final VoidCallback onSell;

  @override
  Widget build(BuildContext context) {
    Widget side(String title, bool selected, Color color, VoidCallback onTap) {
      return Expanded(
        child: InkWell(
          onTap: onTap,
          borderRadius: _radius,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: selected ? color : Colors.transparent,
              borderRadius: _radius,
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: color.withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Text(
              title,
              style: TextStyle(
                color: selected ? Colors.white : _muted(context),
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.tapBg,
        borderRadius: const BorderRadius.all(Radius.circular(13)),
      ),
      child: Row(
        children: [
          side('Buy', isBuy, buyColor, onBuy),
          side('Sell', !isBuy, sellColor, onSell),
        ],
      ),
    );
  }
}

/// One-tap choice (validity, type). Long names shrink to fit.
class _ChoiceSegment extends StatelessWidget {
  const _ChoiceSegment({
    required this.options,
    required this.selected,
    required this.onSelected,
  });

  final List<String> options;
  final String? selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final accent = _accent(context);
    return Row(
      spacing: 6,
      children: [
        for (final option in options)
          Expanded(
            child: Semantics(
              button: true,
              selected: option == selected,
              child: InkWell(
                onTap: () => onSelected(option),
                borderRadius: _radius,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: option == selected
                        ? accent.withValues(alpha: 0.12)
                        : context.tapBg,
                    borderRadius: _radius,
                    border: Border.all(
                      color: option == selected ? accent : Colors.transparent,
                      width: 1.3,
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      option,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: option == selected
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: option == selected ? accent : context.textColor,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

InputDecoration _fieldDecoration(BuildContext context, String hint) =>
    InputDecoration(
      isDense: true,
      filled: true,
      fillColor: context.tapBg,
      hintText: hint,
      hintStyle: TextStyle(
        fontSize: 15,
        color: context.textColor.withValues(alpha: 0.35),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: const OutlineInputBorder(
        borderRadius: _radius,
        borderSide: BorderSide.none,
      ),
      enabledBorder: const OutlineInputBorder(
        borderRadius: _radius,
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: _radius,
        borderSide: BorderSide(color: _accent(context), width: 1.4),
      ),
    );

/// Whole-number field (quantity, disclosed qty, min qty).
class _NumberField extends StatelessWidget {
  const _NumberField({super.key, required this.controller, required this.hint});

  final TextEditingController controller;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: _fieldHeight,
      child: TextFormField(
        controller: controller,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.done,
        inputFormatters: <TextInputFormatter>[
          FilteringTextInputFormatter.digitsOnly,
        ],
        style: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: context.textColor,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
        decoration: _fieldDecoration(context, hint),
      ),
    );
  }
}

/// − price + ; the field keeps its focus node, formatters and onChanged.
class _PriceStepper extends StatelessWidget {
  const _PriceStepper({required this.con});

  final HomeController con;

  @override
  Widget build(BuildContext context) {
    Widget step(IconData icon, VoidCallback onTap, String label) => Material(
      color: context.tapBg,
      borderRadius: _radius,
      child: InkWell(
        onTap: onTap,
        borderRadius: _radius,
        child: SizedBox(
          width: 52,
          height: _fieldHeight,
          child: Icon(
            icon,
            size: 22,
            color: context.textColor,
            semanticLabel: label,
          ),
        ),
      ),
    );

    return Row(
      spacing: 8,
      children: [
        step(Icons.remove, con.decrementTradValue, 'Decrease price'),
        Expanded(
          child: SizedBox(
            height: _fieldHeight,
            child: TextFormField(
              key: TradeOrderForm.priceFieldKey,
              controller: con.tradPriceTextEditField,
              focusNode: con.tradePriceFocusNode,
              textAlign: TextAlign.center,
              textAlignVertical: TextAlignVertical.center,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                const ZeroPriceInputFormatter(),
                FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d?')),
              ],
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: con.onChanged,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: context.textColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              decoration: _fieldDecoration(context, '0.0'),
            ),
          ),
        ),
        step(Icons.add, con.incrementTradValue, 'Increase price'),
      ],
    );
  }
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: const BorderRadius.all(Radius.circular(8)),
      child: Container(
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          borderRadius: const BorderRadius.all(Radius.circular(8)),
          border: Border.all(color: context.borderColor),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: context.textColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Collapsible card; the header shows the current choices.
class _AdvancedOptions extends StatelessWidget {
  const _AdvancedOptions({
    required this.open,
    required this.onToggle,
    required this.validity,
    required this.type,
    required this.minQty,
    required this.children,
  });

  final bool open;
  final VoidCallback onToggle;
  final String? validity;
  final String? type;
  final TextEditingController minQty;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.all(Radius.circular(12)),
        border: Border.all(color: context.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onToggle,
            borderRadius: const BorderRadius.all(Radius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
              child: Row(
                spacing: 10,
                children: [
                  Icon(Icons.tune_rounded, size: 18, color: _muted(context)),
                  // Summary under the title: both fit on a 320 px phone.
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Text(
                          'Advanced options',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.titleSmall?.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: context.textColor,
                          ),
                        ),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: minQty,
                          builder: (context, min, _) => Text(
                            [
                              validity ?? 'Validity?',
                              type ?? 'Type?',
                              if (min.text.isNotEmpty && min.text != '0')
                                'Min ${min.text}',
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: textTheme.bodySmall?.copyWith(
                              fontSize: 12,
                              color: validity == null || type == null
                                  ? ColorConstants.error
                                  : _muted(context),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: _muted(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: open
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: children,
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

class _OrderValue extends StatelessWidget {
  const _OrderValue({required this.amount});

  final double amount;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: context.tapBg,
        borderRadius: const BorderRadius.all(Radius.circular(12)),
      ),
      child: Row(
        children: [
          Text(
            'Order value',
            style: textTheme.bodyMedium?.copyWith(
              fontSize: 14,
              color: _muted(context),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                '${NumberFormatter.bdFormat(amount)} BDT',
                style: textTheme.titleMedium?.copyWith(
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                  color: context.textColor,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
