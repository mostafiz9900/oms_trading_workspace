import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:getxify/getxify.dart';

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/helpers/hex_color.dart';
import '../../../../core/utils/helpers/zero_price_input_formatter.dart';
import '../../../../core/values/colors.dart';
import '../../../../data/enums/app_enum.dart';
import '../../../../global_provider.dart';
import '../../../home/controllers/home_controller.dart';
import '../../../quote/views/local_widgets/quote_ui_helper.dart';
import 'trade_guide_content.dart';
import 'trade_info_icon.dart';

/// Trade order form: side, order type, price, quantity,
/// disclosed qty and advanced options (validity, type, min qty). Order value
/// and the submit button are in [TradeOrderBar] at the bottom of the page.
/// Layout only: every value is read from and written to [HomeController]
/// exactly as before.
class TradeOrderForm extends StatefulWidget {
  const TradeOrderForm({
    super.key,
    required this.homeCon,
    required this.advancedOpen,
  });

  final HomeController homeCon;

  /// Advanced options open (user's choice; [TradeOrderBar] opens it when a
  /// choice in it is missing).
  final ValueNotifier<bool> advancedOpen;

  /// Widest the form and the bottom bar get (tablets, landscape).
  static const maxWidth = 600.0;

  static final buyColor = HexColor('#22C665');
  static final sellColor = HexColor('#F70042');

  /// Keys for tests.
  static const priceFieldKey = Key('trade_price_field');
  static const qtyFieldKey = Key('trade_qty_field');
  static const disclosedQtyFieldKey = Key('trade_disclosed_qty_field');
  static const minQtyFieldKey = Key('trade_min_qty_field');

  @override
  State<TradeOrderForm> createState() => _TradeOrderFormState();
}

class _TradeOrderFormState extends State<TradeOrderForm> {
  static const _quickQty = ['2', '5', '20', '100', '500', '1K'];

  HomeController get _con => widget.homeCon;

  ValueNotifier<bool> get _advancedOpen => widget.advancedOpen;

  List<String> _options(Provider<List<String>> provider) =>
      ProviderScope.containerOf(context, listen: false).read(provider);

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        // Phones: full width. Tablets / landscape: a readable form width.
        constraints: const BoxConstraints(maxWidth: TradeOrderForm.maxWidth),
        child: _form(context),
      ),
    );
  }

  Widget _form(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Buy / Sell
          GetBuilder<HomeController>(
            id: 'buy_sell_tab',
            builder: (con) => _SideSwitch(
              isBuy: con.buySellTabActive == SideType2.BUY,
              buyColor: TradeOrderForm.buyColor,
              sellColor: TradeOrderForm.sellColor,
              onBuy: () => con.setBuySellActive(SideType2.BUY),
              onSell: () => con.setBuySellActive(SideType2.SELL),
            ),
          ),
          const SizedBox(height: 5),

          // Order type
          GetBuilder<HomeController>(
            id: 'trade_dropdowns',
            builder: (con) => _Labeled(
              label: 'Order type',
              info: TradeGuideTopic.orderType,
              child: _ChoiceSegment(
                options: _options(orderTypeProvider),
                selected: con.selectOrderType,
                onSelected: con.changeOrderType,
              ),
            ),
          ),
          const SizedBox(height: 6),

          // Price
          _Labeled(
            label: 'Price (BDT)',
            info: TradeGuideTopic.price,
            child: _PriceStepper(con: _con),
          ),
          const SizedBox(height: 6),

          // Quantity + disclosed quantity
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Expanded(
                child: _Labeled(
                  label: 'Quantity',
                  info: TradeGuideTopic.quantity,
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
                  info: TradeGuideTopic.quantity,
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
          const SizedBox(height: 5),

          // Quick add quantity
          Row(
            spacing: 5,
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
          const SizedBox(height: 7),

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
                    info: TradeGuideTopic.advanced,
                    child: _ChoiceSegment(
                      options: _options(validityProvider),
                      selected: con.selectValidity,
                      onSelected: con.changeValidity,
                    ),
                  ),
                  _Labeled(
                    label: 'Type',
                    info: TradeGuideTopic.advanced,
                    child: _ChoiceSegment(
                      options: _options(typeProvider),
                      selected: con.selectType,
                      onSelected: con.changeType,
                    ),
                  ),
                  _Labeled(
                    label: 'Min qty',
                    info: TradeGuideTopic.advanced,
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
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}

// ----------------------------------------------------------------------
//  Pieces
// ----------------------------------------------------------------------
Color _muted(BuildContext context) => QuoteUIHelper.labelColor(context);

/// Selected chip / focused field: the house accent colour
/// (`OMS_BRAND_ACCENT_COLOR`), readable on light and dark. The app theme's
/// `colorScheme.primary` is black in light mode, not the brand.
Color _accent(BuildContext context) => ColorConstants.secondaryColorLight;

const _radius = BorderRadius.all(Radius.circular(9));
const _fieldHeight = 38.0;

/// Small label above a control; "optional" in a lighter tone.
class _Labeled extends StatelessWidget {
  const _Labeled({
    required this.label,
    required this.child,
    this.optional = false,
    this.info,
  });

  final String label;
  final Widget child;
  final bool optional;

  /// Topic of the ⓘ after the label (none when null).
  final TradeGuideTopic? info;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodySmall;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 2.5,
      children: [
        Row(
          children: [
            Flexible(child: _labelText(context, style)),
            if (info != null) TradeInfoIcon(topic: info!, size: 13),
          ],
        ),
        child,
      ],
    );
  }

  Widget _labelText(BuildContext context, TextStyle? style) {
    return Text.rich(
      TextSpan(
        text: label,
        style: style?.copyWith(
          fontSize: 11,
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
            height: 34,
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
                fontSize: 14,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(color: context.tapBg, borderRadius: _radius),
      child: Row(
        children: [
          side('Buy', isBuy, buyColor, onBuy),
          side('Sell', !isBuy, sellColor, onSell),
        ],
      ),
    );
  }
}

/// One-tap choice (order type, validity, type). Long names shrink to fit.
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
      spacing: 5,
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
                  height: 32,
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
                        fontSize: 12.5,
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
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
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
    // Height from the font (≈ 42 px at normal size), so a large phone font
    // grows the field instead of clipping the number.
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: _fieldHeight),
      child: TextFormField(
        controller: controller,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.done,
        inputFormatters: <TextInputFormatter>[
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(9),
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
          width: 46,
          child: Icon(
            icon,
            size: 22,
            color: context.textColor,
            semanticLabel: label,
          ),
        ),
      ),
    );

    // − / + as tall as the field, whatever the font size.
    return IntrinsicHeight(
      child: Row(
        spacing: 6,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          step(Icons.remove, con.decrementTradValue, 'Decrease price'),
          Expanded(
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: _fieldHeight),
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
      ),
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
        height: 28,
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
                fontSize: 12.5,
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
              padding: const EdgeInsets.fromLTRB(10, 6, 8, 6),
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
                    padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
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
