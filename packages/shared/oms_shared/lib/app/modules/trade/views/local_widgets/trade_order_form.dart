import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:getxify/getxify.dart';

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/helpers/formatter_helper.dart';
import '../../../../core/utils/helpers/hex_color.dart';
import '../../../../core/utils/helpers/zero_price_input_formatter.dart';
import '../../../../core/values/colors.dart';
import '../../../../data/enums/app_enum.dart';
import '../../../../data/models/response/position_response.dart';
import '../../../../global_provider.dart';
import '../../../../global_widgets/visible_get_builder.dart';
import '../../../home/controllers/home_controller.dart';
import '../../../portfolio/controllers/position_controller.dart';
import '../../../quote/views/local_widgets/quote_ui_helper.dart';
import '../../data/trade_execution_helper.dart';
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

  /// Type (`execInst`) options for New Orders: reads `typeProvider`
  /// (`Placed`, `Park`, `Unpark`). Block board options are commented out for later.
  List<String> _newOrderTypeOptions(HomeController con) {
    // Block options temporarily disabled — uncomment when implementing Block:
    // final m = con.marketData;
    // final isBlock =
    //     (m.board ?? '').toUpperCase().contains('BLOCK') ||
    //     (m.group ?? '').toUpperCase().contains('BLOCK') ||
    //     (m.marketType ?? '').toUpperCase().contains('BLOCK');
    // if (isBlock) {
    //   return const ['Placed', 'Block', 'Block Park'];
    // }
    return _options(typeProvider);
  }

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

          // Price: editable stepper for Limit orders; compact read-only live
          // pricing banner for Market and Market At Best (BUY = Best Ask,
          // SELL = Best Bid). Uses VisibleGetBuilder so off-screen Trade tabs
          // skip depth ticks.
          VisibleGetBuilder<HomeController>(
            id: 'buy_sell_tab',
            builder: (_) => VisibleGetBuilder<HomeController>(
              id: 'trade_dropdowns',
              builder: (_) => VisibleGetBuilder<HomeController>(
                id: 'selectedInstrument',
                builder: (_) => VisibleGetBuilder<HomeController>(
                  id: 'market_depth',
                  builder: (con) {
                    final info = con.autoOrderPriceInfo;
                    if (info != null) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: _AutoOrderPriceBanner(con: con, info: info),
                      );
                    }
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: _Labeled(
                        label: 'Price (BDT)',
                        info: TradeGuideTopic.price,
                        child: _PriceStepper(con: con),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),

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
          // Limit-only helpers for now: % allocation chips & position impact
          // strip (Market / Market At Best support deferred for later).
          VisibleGetBuilder<HomeController>(
            id: 'trade_dropdowns',
            builder: (con) {
              if (!TradeMixin.isLimitOrderType(con.selectOrderType)) {
                return const SizedBox.shrink();
              }
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 5),
                  // Smart % allocation chips (Buy: % of Cash, Sell: % of Saleable Pos)
                  _AllocationPercentRow(con: con),
                  // Live Sell P&L / Buy Avg-Down preview (0px height when idle or unheld)
                  _TradePositionImpactStrip(con: con),
                ],
              );
            },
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
                      options: _newOrderTypeOptions(con),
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

    Widget buildRow(List<String> items) => Row(
      spacing: 5,
      children: [
        for (final option in items)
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

    if (options.length <= 4) {
      return buildRow(options);
    }
    final split = (options.length / 2).ceil();
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 5,
      children: [
        buildRow(options.sublist(0, split)),
        buildRow(options.sublist(split)),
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
                  // DSE/CSE tick size is 0.10 BDT: allow whole prices, 1st
                  // decimal (e.g. 301.5), and trailing 0 (e.g. 301.50) while
                  // blocking off-tick inputs like .12, .15, .25.
                  FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?(?:\d0?)?')),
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

/// Compact 1-tap `%` allocation chips (`25%`, `50%`, `75%`, `Max`) with a
/// clear live capacity readout:
/// - **BUY**: allocates `%` of available cash (`Bal`) at the entered (or live)
///   unit price; shows `By Balance` and `Max: <N> sh` (or `qty / max sh (pct%)`).
/// - **SELL**: allocates `%` of live saleable position (`Pos`); shows
///   `By Saleable Pos` and `Max: <N> sh` (or `qty / max sh (pct%)`).
///
/// Subscribes only to `buy_sell_tab`, `selectedInstrument`, `user_balance_update`,
/// `PositionController.saleableUpdateId`, and price/qty fields — never 500ms ticks.
class _AllocationPercentRow extends StatelessWidget {
  const _AllocationPercentRow({required this.con});

  final HomeController con;

  static const _presets = <({String label, String keyTag, double fraction})>[
    (label: '25%', keyTag: '25', fraction: 0.25),
    (label: '50%', keyTag: '50', fraction: 0.50),
    (label: '75%', keyTag: '75', fraction: 0.75),
    (label: 'Max', keyTag: '100', fraction: 1.0),
  ];

  void _applyAllocation({
    required bool isBuy,
    required double? enteredPrice,
    required double unitPrice,
    required int qty,
  }) {
    if (qty <= 0) return;

    // If the user tapped a BUY % chip while Price was empty, populate the
    // Limit price field too so Order Value & Submit stay consistent.
    if (isBuy && (enteredPrice == null || enteredPrice <= 0) && unitPrice > 0) {
      con.onRowTapUpdatePrice(unitPrice);
    }

    final nextText = qty.toString();
    con.qtyTextEditField.value = con.qtyTextEditField.value.copyWith(
      text: nextText,
      selection: TextSelection.collapsed(offset: nextText.length),
      composing: TextRange.empty,
    );
    HapticFeedback.selectionClick();
  }

  @override
  Widget build(BuildContext context) {
    return VisibleGetBuilder<HomeController>(
      id: 'buy_sell_tab',
      builder: (_) => VisibleGetBuilder<HomeController>(
        id: 'selectedInstrument',
        builder: (_) => VisibleGetBuilder<HomeController>(
          id: 'user_balance_update',
          builder: (_) {
            if (!Get.isRegistered<PositionController>()) {
              return _buildReactiveContent(context, saleableQty: 0);
            }
            return VisibleGetBuilder<PositionController>(
              id: PositionController.saleableUpdateId,
              builder: (posCon) => _buildReactiveContent(
                context,
                saleableQty: posCon.saleableQtyFor(con.marketData),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildReactiveContent(
    BuildContext context, {
    required int saleableQty,
  }) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        con.tradPriceTextEditField,
        con.qtyTextEditField,
      ]),
      builder: (context, _) {
        final isDark = context.isDark;
        final textTheme = Theme.of(context).textTheme;
        final isBuy = con.buySellTabActive == SideType2.BUY;
        final tint = isBuy ? TradeOrderForm.buyColor : TradeOrderForm.sellColor;
        final negColor = QuoteUIHelper.negativeColor(context);
        final mutedColor = _muted(context);

        final enteredPrice = double.tryParse(
          con.tradPriceTextEditField.text.trim().replaceAll(',', ''),
        );
        final unitPrice = TradeExecutionHelper.effectivePrice(
          enteredPrice: enteredPrice,
          market: con.marketData,
        );
        // Backend already includes intraday buying power in `amount` when
        // enabled — never add `intradayAmount` on top.
        final availableCash = con.userBalanceData?.amount ?? 0.0;
        final currentQty = int.tryParse(con.qtyTextEditField.text.trim()) ?? 0;

        final maxAllocQty = TradeExecutionHelper.computeAllocationQty(
          isBuy: isBuy,
          fraction: 1.0,
          availableCash: availableCash,
          saleableQty: saleableQty,
          unitPrice: unitPrice,
          maxQty: TradeMixin.maxOrderQty,
        );
        final matchedFraction = TradeExecutionHelper.matchedAllocationFraction(
          currentQty: currentQty,
          isBuy: isBuy,
          availableCash: availableCash,
          saleableQty: saleableQty,
          unitPrice: unitPrice,
          maxQty: TradeMixin.maxOrderQty,
        );
        final usedPct = TradeExecutionHelper.allocationUsedPercent(
          currentQty: currentQty,
          maxAllocQty: maxAllocQty,
        );

        final sourceLabel = isBuy ? 'By Balance' : 'By Saleable Pos';
        final String statusText;
        final Color statusColor;
        if (isBuy && unitPrice <= 0) {
          statusText = 'Enter price';
          statusColor = mutedColor;
        } else if (isBuy && availableCash <= 0) {
          statusText = 'No balance';
          statusColor = mutedColor;
        } else if (!isBuy && saleableQty <= 0) {
          statusText = 'No saleable shares';
          statusColor = mutedColor;
        } else if (maxAllocQty <= 0) {
          statusText = 'Max: 0 sh';
          statusColor = mutedColor;
        } else if (currentQty > maxAllocQty) {
          final maxFmt = NumberFormatter.bdFormat(
            maxAllocQty,
            decimalPlaces: 0,
          );
          final curFmt = NumberFormatter.bdFormat(currentQty, decimalPlaces: 0);
          statusText = '$curFmt / $maxFmt sh (${isBuy ? '> Bal' : '> Pos'})';
          statusColor = negColor;
        } else if (currentQty > 0 && usedPct != null) {
          final maxFmt = NumberFormatter.bdFormat(
            maxAllocQty,
            decimalPlaces: 0,
          );
          final curFmt = NumberFormatter.bdFormat(currentQty, decimalPlaces: 0);
          final pctLabel = usedPct >= 99.5 ? '100%' : '${usedPct.round()}%';
          statusText = '$curFmt / $maxFmt sh ($pctLabel)';
          statusColor = tint;
        } else {
          final maxFmt = NumberFormatter.bdFormat(
            maxAllocQty,
            decimalPlaces: 0,
          );
          statusText = 'Max: $maxFmt sh';
          statusColor = mutedColor;
        }

        final idleBg = tint.withValues(alpha: isDark ? 0.14 : 0.08);
        final idleBorder = tint.withValues(alpha: isDark ? 0.35 : 0.28);
        final disabledBg = context.tapBg.withValues(
          alpha: isDark ? 0.45 : 0.65,
        );
        final disabledBorder = context.borderColor.withValues(alpha: 0.45);
        final disabledText = mutedColor.withValues(alpha: 0.45);

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  sourceLabel,
                  key: const Key('trade_alloc_source_label'),
                  maxLines: 1,
                  style: textTheme.labelSmall?.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: mutedColor,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    statusText,
                    key: const Key('trade_alloc_status_text'),
                    maxLines: 1,
                    textAlign: TextAlign.end,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.labelSmall?.copyWith(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Row(
              spacing: 5,
              children: [
                for (final preset in _presets)
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        final presetQty =
                            TradeExecutionHelper.computeAllocationQty(
                              isBuy: isBuy,
                              fraction: preset.fraction,
                              availableCash: availableCash,
                              saleableQty: saleableQty,
                              unitPrice: unitPrice,
                              maxQty: TradeMixin.maxOrderQty,
                            );
                        final enabled = presetQty > 0;
                        final selected =
                            enabled && matchedFraction == preset.fraction;

                        return Semantics(
                          button: true,
                          enabled: enabled,
                          selected: selected,
                          label: '${preset.label} ($presetQty shares)',
                          child: Material(
                            color: !enabled
                                ? disabledBg
                                : selected
                                ? tint
                                : idleBg,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(7),
                              side: BorderSide(
                                color: !enabled
                                    ? disabledBorder
                                    : selected
                                    ? tint
                                    : idleBorder,
                                width: selected ? 1.1 : 0.8,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              key: ValueKey('trade_alloc_${preset.keyTag}'),
                              onTap: enabled
                                  ? () => _applyAllocation(
                                      isBuy: isBuy,
                                      enteredPrice: enteredPrice,
                                      unitPrice: unitPrice,
                                      qty: presetQty,
                                    )
                                  : null,
                              child: Container(
                                height: 26,
                                alignment: Alignment.center,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    preset.label,
                                    maxLines: 1,
                                    style: textTheme.labelSmall?.copyWith(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: !enabled
                                          ? disabledText
                                          : selected
                                          ? Colors.white
                                          : tint,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Zero-height-when-idle compact preview under Qty for held stocks:
/// - SELL: shows `Avg <cost> • Est. P&L <+/-BDT> (<+/-%>)`
/// - BUY: shows `Avg <current> → New Avg <projected>` (avg-down/up calculator)
class _TradePositionImpactStrip extends StatelessWidget {
  const _TradePositionImpactStrip({required this.con});

  final HomeController con;

  @override
  Widget build(BuildContext context) {
    return VisibleGetBuilder<HomeController>(
      id: 'selectedInstrument',
      builder: (home) {
        return VisibleGetBuilder<HomeController>(
          id: 'buy_sell_tab',
          builder: (_) {
            Widget buildPreview(PositionModel? pos) {
              if (pos == null) return const SizedBox.shrink();
              final avgCost = pos.avgPrice ?? 0.0;
              final currentQty = pos.totalQty ?? pos.sellablePosition ?? 0;
              if (avgCost <= 0) return const SizedBox.shrink();

              return AnimatedBuilder(
                animation: Listenable.merge([
                  con.tradPriceTextEditField,
                  con.qtyTextEditField,
                ]),
                builder: (context, _) {
                  final qty =
                      int.tryParse(con.qtyTextEditField.text.trim()) ?? 0;
                  if (qty <= 0) return const SizedBox.shrink();

                  final enteredPrice = double.tryParse(
                    con.tradPriceTextEditField.text.trim().replaceAll(',', ''),
                  );
                  final unitPrice = TradeExecutionHelper.effectivePrice(
                    enteredPrice: enteredPrice,
                    market: con.marketData,
                  );
                  if (unitPrice <= 0) return const SizedBox.shrink();

                  final isBuy = con.buySellTabActive == SideType2.BUY;
                  final theme = Theme.of(context);
                  final isDark = context.isDark;
                  final posColor = QuoteUIHelper.positiveColor(context);
                  final negColor = QuoteUIHelper.negativeColor(context);

                  if (!isBuy) {
                    final preview = TradeExecutionHelper.computeSellPnlPreview(
                      sellPrice: unitPrice,
                      sellQty: qty,
                      avgCost: avgCost,
                    );
                    if (preview == null) return const SizedBox.shrink();
                    final isProfit = preview.pnlAmount >= 0;
                    final accent = isProfit ? posColor : negColor;
                    final sign = isProfit ? '+' : '';
                    return Padding(
                      padding: const EdgeInsets.only(top: 5),
                      child: Container(
                        key: const Key('trade_sell_pnl_preview'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: isDark ? 0.16 : 0.08),
                          borderRadius: BorderRadius.circular(7),
                          border: Border.all(
                            color: accent.withValues(alpha: 0.35),
                            width: 0.7,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isProfit
                                  ? Icons.trending_up_rounded
                                  : Icons.trending_down_rounded,
                              size: 13.5,
                              color: accent,
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                'Avg ${NumberFormatter.bdFormat(avgCost)} • '
                                'Est. P&L $sign${NumberFormatter.bdFormat(preview.pnlAmount)} '
                                '($sign${preview.pnlPercent.toStringAsFixed(2)}%)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: accent,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  final avgPreview = TradeExecutionHelper.computeBuyAvgPreview(
                    buyPrice: unitPrice,
                    buyQty: qty,
                    currentQty: currentQty,
                    currentAvg: avgCost,
                  );
                  if (avgPreview == null) return const SizedBox.shrink();
                  final isAvgDown = avgPreview.delta <= 0;
                  final accent = isAvgDown ? posColor : _accent(context);
                  final deltaSign = avgPreview.delta > 0 ? '+' : '';

                  return Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Container(
                      key: const Key('trade_buy_avg_preview'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: isDark ? 0.14 : 0.08),
                        borderRadius: BorderRadius.circular(7),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.35),
                          width: 0.7,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.calculate_outlined,
                            size: 13.5,
                            color: accent,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              'Avg ${NumberFormatter.bdFormat(avgPreview.currentAvg)} → '
                              'New Avg ${NumberFormatter.bdFormat(avgPreview.newAvg)} '
                              '($deltaSign${avgPreview.delta.toStringAsFixed(2)})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: accent,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            }

            if (!Get.isRegistered<PositionController>()) {
              return const SizedBox.shrink();
            }
            return VisibleGetBuilder<PositionController>(
              id: PositionController.saleableUpdateId,
              builder: (posCon) =>
                  buildPreview(posCon.positionFor(home.marketData)),
            );
          },
        );
      },
    );
  }
}

/// Compact read-only pricing strip shown in place of the Price stepper for
/// non-Limit orders (`Market` and `Market At Best`) so the trader always knows
/// the exact pricing & DSE risk rule applied before tapping Buy/Sell.
class _AutoOrderPriceBanner extends StatelessWidget {
  const _AutoOrderPriceBanner({required this.con, required this.info});

  final HomeController con;
  final ({double price, String sourceTag}) info;

  @override
  Widget build(BuildContext context) {
    final isDark = context.isDark;
    final theme = Theme.of(context);
    final isBuy = con.buySellTabActive == SideType2.BUY;
    final isMarket = TradeMixin.isMarketOrderType(con.selectOrderType);
    final hasPrice = info.price > 0;
    final priceStr = NumberFormatter.bdFormat(info.price);

    final Color accent;
    if (!hasPrice) {
      accent = const Color(0xFFD97706);
    } else if (isBuy) {
      accent = TradeOrderForm.buyColor;
    } else {
      accent = TradeOrderForm.sellColor;
    }

    final String title;
    final String badgeText;
    final String subtitle;

    if (isMarket) {
      title = 'Market Price';
      if (isBuy) {
        if (hasPrice) {
          badgeText = 'Best Ask: ৳$priceStr';
          subtitle = 'Executes at live market price (best ask)';
        } else {
          badgeText = 'No seller';
          subtitle = 'No active seller in market depth';
        }
      } else {
        if (hasPrice) {
          badgeText = 'Best Bid: ৳$priceStr';
          subtitle = 'Executes at live market price (best bid)';
        } else {
          badgeText = 'No buyer';
          subtitle = 'No active buyer in market depth';
        }
      }
    } else {
      title = 'Market At Best';
      if (isBuy) {
        if (hasPrice) {
          badgeText = 'Best Ask: ৳$priceStr';
          subtitle = 'Matches 1st ask; unfilled rests as Limit';
        } else {
          badgeText = 'No seller';
          subtitle = 'No active seller in market depth';
        }
      } else {
        if (hasPrice) {
          badgeText = 'Best Bid: ৳$priceStr';
          subtitle = 'Matches 1st bid; unfilled rests as Limit';
        } else {
          badgeText = 'No buyer';
          subtitle = 'No active buyer in market depth';
        }
      }
    }

    return Container(
      key: const Key('trade_auto_price_banner'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isDark ? 0.14 : 0.08),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.42 : 0.35),
          width: 0.8,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                hasPrice ? Icons.bolt_rounded : Icons.warning_amber_rounded,
                size: 14,
                color: accent,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: context.textColor,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(
                    badgeText,
                    key: const Key('trade_auto_price_value'),
                    maxLines: 1,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: accent,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            key: const Key('trade_auto_price_subtitle'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10,
              fontWeight: FontWeight.w500,
              color: _muted(context),
            ),
          ),
        ],
      ),
    );
  }
}
