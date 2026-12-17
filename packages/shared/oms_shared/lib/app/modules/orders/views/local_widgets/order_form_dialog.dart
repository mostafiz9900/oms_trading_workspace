import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:getxify/getxify.dart';
import 'package:broker_config/broker_config.dart' show StockExchange;

import '../../../../core/utils/extensions/app_context.dart';
import '../../../../core/utils/helpers/hex_color.dart';
import '../../../../core/utils/helpers/zero_price_input_formatter.dart';
import '../../../../core/values/dimens.dart';
import '../../../../core/values/space.dart';
import '../../../../data/enums/app_enum.dart';
import '../../../../data/models/response/user_order.dart';
import '../../../../data/services/exchange_service.dart';
import '../../../../global_provider.dart';
import '../../../../global_widgets/custom_dropdown.dart';
import '../../../home/controllers/home_controller.dart';

// ----------------------------------------------------------------------
//  Restored Function: showOrderFormDialog
// ----------------------------------------------------------------------
void showOrderFormDialog(
  UserOrder order, {
  ExchangeScope scope = ExchangeScope.quoteTrade,
}) {
  Get.dialog(
    _OrderModifyDialog(order: order, scope: scope),
    barrierDismissible: false,
  );
}

class _OrderModifyDialog extends StatefulWidget {
  const _OrderModifyDialog({
    required this.order,
    this.scope = ExchangeScope.quoteTrade,
  });

  final UserOrder order;
  final ExchangeScope scope;

  @override
  State<_OrderModifyDialog> createState() => _OrderModifyDialogState();
}

class _OrderModifyDialogState extends State<_OrderModifyDialog> {
  bool _hasQuantityError = false;
  bool _isSubmitting = false;
  bool _initializedDropdowns = false;
  String? _selectedOrderType;
  String? _selectedType;
  String? _selectedValidity;
  late final TextEditingController _priceController;
  late final ValueNotifier<String?> _orderTypeNotifier;

  // Completely isolated from HomeController's Trade-tab controllers so typing,
  // submitting, or cancelling here never mutates the kept-alive Trade page.
  late final TextEditingController _disclosedQtyController;
  late final TextEditingController _qtyController;
  late final TextEditingController _minQtyController;

  @override
  void initState() {
    super.initState();
    _priceController = TextEditingController(
      text: (widget.order.limit ?? 0).toString(),
    );
    _disclosedQtyController = TextEditingController(
      text: "${widget.order.displayQty ?? ''}",
    );
    final initialQty = (widget.order.sentQty ?? 0) > 0
        ? widget.order.sentQty
        : widget.order.leavesQty;
    _qtyController = TextEditingController(
      text: "${initialQty ?? ''}",
    );
    _minQtyController = TextEditingController(
      text: "${widget.order.minQty ?? ''}",
    );
    _orderTypeNotifier = ValueNotifier<String?>(null);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initializedDropdowns) return;
    _initializedDropdowns = true;
    final container = ProviderScope.containerOf(context, listen: false);
    final orderTypes = container.read(orderTypeProvider);
    final validities = container.read(validityProvider);
    final types = container.read(typeProvider);
    final homeCon = Get.find<HomeController>();
    _selectedOrderType = _matchOption(
      TradeMixin.orderTypeLabelFromValue(widget.order.ordType) ??
          widget.order.ordType,
      orderTypes,
    );
    _selectedValidity = _matchOption(
      TradeMixin.timeInForceLabelFromValue(widget.order.timeInForce) ??
          widget.order.timeInForce,
      validities,
    );
    _selectedType = _matchOption(
      widget.order.execInst != null
          ? TradeMixin.execInstLabelFromValue(widget.order.execInst)
          : homeCon.selectType,
      types,
    );
    _orderTypeNotifier.value = _selectedOrderType;
  }

  @override
  void dispose() {
    _priceController.dispose();
    _disclosedQtyController.dispose();
    _qtyController.dispose();
    _minQtyController.dispose();
    _orderTypeNotifier.dispose();
    super.dispose();
  }

  String? _matchOption(String? raw, List<String> options) {
    final trimmed = raw?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    final lower = trimmed.toLowerCase();
    for (final option in options) {
      if (option.toLowerCase() == lower) return option;
    }
    return null;
  }

  int get _filledQty {
    final cum = widget.order.cumQty ?? 0;
    return cum > 0 ? cum : 0;
  }

  String? get _quantityErrorMessage {
    final quantity = int.tryParse(_qtyController.text.trim());
    if (quantity == null || quantity <= 0) {
      return 'Enter a valid quantity';
    }
    final filledQty = _filledQty;
    if (filledQty > 0 && quantity <= filledQty) {
      return 'Qty. must be greater than filled qty ($filledQty). Min qty: ${filledQty + 1}';
    }
    if (ExchangeService.currentFor(widget.scope) == StockExchange.cse) {
      final disclosedQty =
          int.tryParse(_disclosedQtyController.text.trim()) ?? 0;
      if (disclosedQty > 0 && quantity < disclosedQty) {
        return 'Qty. cannot be less than Disclosed Qty. ($disclosedQty)';
      }
    }
    return null;
  }

  void _clearQuantityError() {
    if (_hasQuantityError) setState(() => _hasQuantityError = false);
  }

  void _showQuantityError(String message) {
    setState(() => _hasQuantityError = true);
    Get.snackbar(
      'Invalid Quantity',
      message,
      backgroundColor: Colors.red,
      colorText: Colors.white,
    );
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final isBuy = order.side?.toUpperCase() == 'BUY';
    final headerBgColor = isBuy ? HexColor("#22C665") : HexColor("#F70042");
    const headerTextColor = Colors.white;

    // Pure local StatefulWidget state: zero coupling to HomeController rebuilds
    // so the dialog overlay never races with order list or Trade tab updates.
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      contentPadding: EdgeInsets.zero,
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
                    // Header
                    Container(
                      alignment: Alignment.center,
                      height: AppDimens.space51,
                      decoration: BoxDecoration(
                        color: headerBgColor,
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(12),
                          topRight: Radius.circular(12),
                        ),
                      ),
                      child: Text(
                        "${order.side ?? 'ORDER'} MODIFY",
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(
                              color: headerTextColor,
                              fontWeight: FontWeight.w700,
                              fontSize: AppDimens.space17,
                            ),
                      ),
                    ),
                    AppSpace.spaceH10,

                    // Order Type & Type Dropdowns
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Flexible(
                            child: OrderTypeDropdownListWidget(
                              valueChanged: (String? value) {
                                if (value != null) {
                                  setState(() => _selectedOrderType = value);
                                  _orderTypeNotifier.value = value;
                                }
                              },
                              selectedValueNotifier: _orderTypeNotifier,
                            ),
                          ),
                          AppSpace.spaceW10,
                          Flexible(
                            child: Container(
                              height: AppDimens.space50,
                              decoration: BoxDecoration(
                                color: context.tapBg,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: TypeDropdownListWidget(
                                valueChanged: (String? value) {
                                  if (value != null) {
                                    setState(() => _selectedType = value);
                                  }
                                },
                                value: _selectedType,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    AppSpace.spaceH10,

                    // Disclosed Qty & Validity
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppDimens.space15,
                              ),
                              alignment: Alignment.centerLeft,
                              height: AppDimens.space50,
                              decoration: BoxDecoration(
                                color: context.tapBg,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: TextFormField(
                                controller: _disclosedQtyController,
                                keyboardType: TextInputType.number,
                                onChanged: (_) => _clearQuantityError(),
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                style: TextStyle(color: context.textColor),
                                decoration: InputDecoration(
                                  hintText: 'Disclosed Qty.',
                                  hintStyle: TextStyle(
                                    fontSize: 14.0,
                                    color: context.textColor.withAlpha(128),
                                  ),
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  filled: true,
                                  fillColor: Colors.transparent,
                                ),
                              ),
                            ),
                          ),
                          AppSpace.spaceW10,
                          Expanded(
                            child: Container(
                              height: AppDimens.space50,
                              decoration: BoxDecoration(
                                color: context.tapBg,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: ValidityDropdownListWidget(
                                valueChanged: (String? value) {
                                  if (value != null) {
                                    setState(() => _selectedValidity = value);
                                  }
                                },
                                value: _selectedValidity,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    AppSpace.spaceH10,

                    // Qty & Min Qty
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppDimens.space15,
                              ),
                              alignment: Alignment.centerLeft,
                              height: AppDimens.space50,
                              decoration: BoxDecoration(
                                color: context.tapBg,
                                borderRadius: BorderRadius.circular(6),
                                border: _hasQuantityError
                                    ? Border.all(color: Colors.red)
                                    : null,
                              ),
                              child: TextFormField(
                                controller: _qtyController,
                                keyboardType: TextInputType.number,
                                onChanged: (_) => _clearQuantityError(),
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                style: TextStyle(color: context.textColor),
                                decoration: InputDecoration(
                                  hintText: 'Qty.',
                                  hintStyle: TextStyle(
                                    fontSize: 14.0,
                                    color: context.textColor.withAlpha(128),
                                  ),
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  filled: true,
                                  fillColor: Colors.transparent,
                                ),
                              ),
                            ),
                          ),
                          AppSpace.spaceW10,
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AppDimens.space15,
                              ),
                              alignment: Alignment.centerLeft,
                              height: AppDimens.space50,
                              decoration: BoxDecoration(
                                color: context.tapBg,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: TextFormField(
                                controller: _minQtyController,
                                keyboardType: TextInputType.number,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                ],
                                style: TextStyle(color: context.textColor),
                                decoration: InputDecoration(
                                  hintText: 'Min Qty.',
                                  hintStyle: TextStyle(
                                    fontSize: 14.0,
                                    color: context.textColor.withAlpha(128),
                                  ),
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none,
                                  filled: true,
                                  fillColor: Colors.transparent,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_filledQty > 0)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Filled: $_filledQty · Rem: ${order.leavesQty ?? 0} · Min: ${_filledQty + 1} ($_filledQty+)',
                            key: const Key('modify_filled_qty_hint'),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: _hasQuantityError
                                  ? Colors.red
                                  : context.textColor.withAlpha(165),
                            ),
                          ),
                        ),
                      ),
                    AppSpace.spaceH10,

                    //  Trade Price with +/- 0.10 Buttons
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                              ),
                              alignment: Alignment.center,
                              height: AppDimens.space50,
                              decoration: BoxDecoration(
                                color: context.tapBg,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: context.textColor.withAlpha(26),
                                ),
                              ),
                              child: Row(
                                children: [
                                  InkWell(
                                    onTap: () {
                                      double currentVal =
                                          double.tryParse(
                                            _priceController.text,
                                          ) ??
                                          0.0;
                                      if (currentVal > 0) {
                                        //  Math Fix: Floating point precision issue এড়াতে
                                        double newVal = double.parse(
                                          (currentVal - 0.10).toStringAsFixed(
                                            2,
                                          ),
                                        );
                                        if (newVal < 0) newVal = 0;

                                        String newText = newVal.toStringAsFixed(
                                          2,
                                        );
                                        //  Cursor Fix: টেক্সট আপডেট হওয়ার পর কার্সারটি একদম শেষে রাখার লজিক
                                        _priceController
                                            .value = TextEditingValue(
                                          text: newText,
                                          selection: TextSelection.collapsed(
                                            offset: newText.length,
                                          ),
                                        );
                                      }
                                    },
                                    borderRadius: BorderRadius.circular(4),
                                    child: Container(
                                      padding: const EdgeInsets.all(8),
                                      child: Icon(
                                        Icons.remove,
                                        color: context.textColor,
                                      ),
                                    ),
                                  ),

                                  // 💵 Price Input Field
                                  Expanded(
                                    child: TextFormField(
                                      controller: _priceController,
                                      inputFormatters: [
                                        const ZeroPriceInputFormatter(),
                                        FilteringTextInputFormatter.allow(
                                          RegExp(r'^\d*\.?\d{0,2}'),
                                        ),
                                      ],
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                            decimal: true,
                                          ),
                                      textAlign: TextAlign.center,
                                      decoration: const InputDecoration(
                                        border: InputBorder.none,
                                        enabledBorder: InputBorder.none,
                                        focusedBorder: InputBorder.none,
                                        filled: true,
                                        fillColor: Colors.transparent,
                                        contentPadding: EdgeInsets.only(
                                          bottom: 11,
                                          top: 11,
                                        ),
                                        hintText: "0.00",
                                      ),
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(
                                            fontSize: AppDimens.space19,
                                            fontWeight: FontWeight.w600,
                                            color: context.textColor,
                                          ),
                                    ),
                                  ),

                                  InkWell(
                                    onTap: () {
                                      double currentVal =
                                          double.tryParse(
                                            _priceController.text,
                                          ) ??
                                          0.0;
                                      //  Math Fix
                                      double newVal = double.parse(
                                        (currentVal + 0.10).toStringAsFixed(2),
                                      );

                                      String newText = newVal.toStringAsFixed(
                                        2,
                                      );
                                      //  Cursor Fix
                                      _priceController.value = TextEditingValue(
                                        text: newText,
                                        selection: TextSelection.collapsed(
                                          offset: newText.length,
                                        ),
                                      );
                                    },
                                    borderRadius: BorderRadius.circular(4),
                                    child: Container(
                                      padding: const EdgeInsets.all(8),
                                      child: Icon(
                                        Icons.add,
                                        color: context.textColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    AppSpace.spaceH10,

                    Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          OutlinedButton(
                            onPressed: () {
                              if (_isSubmitting) return;
                              _isSubmitting = true;
                              FocusManager.instance.primaryFocus?.unfocus();
                              Get.back();
                            },
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(
                                color: context.textColor.withAlpha(77),
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            child: Text(
                              "Cancel",
                              style: TextStyle(color: context.textColor),
                            ),
                          ),
                          AppSpace.spaceW10,
                          ElevatedButton(
                            onPressed: () {
                              if (_isSubmitting) return;
                              final quantityError = _quantityErrorMessage;
                              if (quantityError != null) {
                                _showQuantityError(quantityError);
                                return;
                              }
                              _clearQuantityError();
                              _isSubmitting = true;

                              // Capture dialog values before disposing/popping
                              // so the Trade page's live controllers are never
                              // mutated mid-transition.
                              final orderConfirm = isBuy
                                  ? SideType2.BUY
                                  : SideType2.SELL;
                              final disclosedQtyText =
                                  _disclosedQtyController.text;
                              final qtyText = _qtyController.text;
                              final minQtyText = _minQtyController.text;
                              final priceText = _priceController.text;
                              final orderType = _selectedOrderType;
                              final validityText = _selectedValidity;
                              final typeText = _selectedType;

                              FocusManager.instance.primaryFocus?.unfocus();
                              Get.back();
                              WidgetsBinding.instance.addPostFrameCallback((_) {
                                if (!Get.isRegistered<HomeController>()) return;
                                Get.find<HomeController>()
                                    .orderConfirmSubmittedReplaceOrder(
                                      orderConfirm,
                                      ActionsType.REPLACE_ORDER,
                                      order: order,
                                      scope: widget.scope,
                                      priceText: priceText,
                                      qtyText: qtyText,
                                      disclosedQtyText: disclosedQtyText,
                                      minQtyText: minQtyText,
                                      orderType: orderType,
                                      validityText: validityText,
                                      typeText: typeText,
                                    );
                              });
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: headerBgColor,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                              elevation: 0,
                            ),
                            child: const Text(
                              "Submit",
                              style: TextStyle(color: Colors.white),
                            ),
                          ),
                        ],
                      ),
                    ),
          ],
        ),
      ),
    );
  }
}
