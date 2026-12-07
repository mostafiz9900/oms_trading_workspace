import 'package:dropdown_button2/dropdown_button2.dart';
import 'package:material_ui/material_ui.dart';
// dropdown_button2 still uses Flutter SDK Material types.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as legacy show ScrollbarThemeData;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/utils/extensions/app_context.dart';
import '../core/values/dimens.dart';
import '../global_provider.dart';

class OrderTypeDropdownListWidget extends ConsumerStatefulWidget {
  const OrderTypeDropdownListWidget({
    super.key,
    required this.valueChanged,
    required this.selectedValueNotifier,
    this.isShowTitle = true,
    this.hintText,
    this.height = 46.0, // ১. ডায়নামিক হাইট প্যারামিটার যুক্ত করা হলো
  });

  final ValueChanged<String?> valueChanged;
  final ValueNotifier<String?> selectedValueNotifier;
  final bool isShowTitle;
  final String? hintText;
  final double height; // হাইট ভ্যারিয়েবল

  @override
  ConsumerState<OrderTypeDropdownListWidget> createState() =>
      _OrderTypeDropdownListWidgetState();
}

class _OrderTypeDropdownListWidgetState
    extends ConsumerState<OrderTypeDropdownListWidget> {
  late final ValueNotifier<String?> _safeNotifier;

  String? _sanitize(String? raw, List<String> options) =>
      options.contains(raw) ? raw : null;

  void _syncFromExternal() {
    final options = ref.read(orderTypeProvider);
    final sanitized = _sanitize(widget.selectedValueNotifier.value, options);
    if (_safeNotifier.value != sanitized) {
      _safeNotifier.value = sanitized;
    }
  }

  @override
  void initState() {
    super.initState();
    final options = ref.read(orderTypeProvider);
    _safeNotifier = ValueNotifier<String?>(
      _sanitize(widget.selectedValueNotifier.value, options),
    );
    widget.selectedValueNotifier.addListener(_syncFromExternal);
  }

  @override
  void didUpdateWidget(covariant OrderTypeDropdownListWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedValueNotifier != widget.selectedValueNotifier) {
      oldWidget.selectedValueNotifier.removeListener(_syncFromExternal);
      widget.selectedValueNotifier.addListener(_syncFromExternal);
    }
    _syncFromExternal();
  }

  @override
  void dispose() {
    widget.selectedValueNotifier.removeListener(_syncFromExternal);
    _safeNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final List<String> result = ref.watch(orderTypeProvider);
    final textTheme = Theme.of(context).textTheme;

    return Container(
      decoration: BoxDecoration(
        color: context.tapBg,
        borderRadius: BorderRadius.circular(0),
      ),
      child: ValueListenableBuilder<String?>(
        valueListenable: _safeNotifier,
        builder: (context, safeValue, _) {
          return DropdownButton2<String>(
            isExpanded: true,
            underline: const SizedBox.shrink(),
            hint: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                widget.hintText ?? 'Order Type',
                style: TextStyle(
                  fontSize: 14,
                  color: context.textColor.withAlpha((0.50 * 255).toInt()),
                ),
              ),
            ),
            selectedItemBuilder: (BuildContext context) {
              return result.map<Widget>((String item) {
                return Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    item,
                    style: textTheme.bodyMedium?.copyWith(
                      fontSize: 14,
                      color: context.textColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                );
              }).toList();
            },
            items: result.map<DropdownItem<String>>((String item) {
              final isSelected = safeValue == item;
              return DropdownItem<String>(
                value: item,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        item,
                        style: TextStyle(
                          fontSize: 14,
                          color: isSelected ? Colors.blue : context.textColor,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                    if (isSelected)
                      const Icon(
                        Icons.check_circle,
                        color: Colors.blue,
                        size: 18,
                      ),
                  ],
                ),
              );
            }).toList(),
            valueListenable: _safeNotifier,
            onChanged: (val) {
              _safeNotifier.value = _sanitize(val, result);
              widget.selectedValueNotifier.value = val;
              widget.valueChanged(val);
            },
            buttonStyleData: ButtonStyleData(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              height: widget.height,
              width: double.infinity,
            ),
            dropdownStyleData: DropdownStyleData(
              maxHeight: 200,
              offset: const Offset(0, 5),
              decoration: BoxDecoration(
                color: context.cardColor,
                borderRadius: BorderRadius.circular(8),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.1),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
            ),
            menuItemStyleData: const MenuItemStyleData(
              padding: EdgeInsets.symmetric(horizontal: 16),
            ),
          );
        },
      ),
    );
  }
}

class TypeDropdownListWidget extends ConsumerStatefulWidget {
  const TypeDropdownListWidget({
    super.key,
    required this.valueChanged,
    required this.value,
    this.isShowTitle = true,
    this.hintText,
  });

  final ValueChanged<String?> valueChanged;
  final String? value;
  final bool isShowTitle;
  final String? hintText;

  @override
  ConsumerState<TypeDropdownListWidget> createState() =>
      _TypeDropdownListWidgetState();
}

class _TypeDropdownListWidgetState
    extends ConsumerState<TypeDropdownListWidget> {
  late final ValueNotifier<String?> _selectedNotifier;

  String? _sanitize(String? raw, List<String> options) =>
      options.contains(raw) ? raw : null;

  @override
  void initState() {
    super.initState();
    final options = ref.read(typeProvider);
    _selectedNotifier = ValueNotifier<String?>(
      _sanitize(widget.value, options),
    );
  }

  @override
  void didUpdateWidget(covariant TypeDropdownListWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      final options = ref.read(typeProvider);
      _selectedNotifier.value = _sanitize(widget.value, options);
    }
  }

  @override
  void dispose() {
    _selectedNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final result = ref.watch(typeProvider);
    final textTheme = Theme.of(context).textTheme;

    return Container(
      height: AppDimens.space46,
      decoration: BoxDecoration(
        color: context.tapBg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton2<String>(
          isExpanded: true,
          underline: const SizedBox.shrink(),
          hint: Text(
            widget.hintText ?? 'Type',
            style: TextStyle(
              fontSize: 14,
              color: context.textColor.withAlpha((0.50 * 255).toInt()),
            ),
          ),
          selectedItemBuilder: (context) {
            return result.map((item) {
              return Container(
                alignment: Alignment.centerLeft,
                child: Text(
                  item,
                  style: textTheme.bodyMedium?.copyWith(
                    fontSize: 14,
                    color: context.textColor,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              );
            }).toList();
          },
          items: result.map((item) {
            return DropdownItem<String>(
              value: item,
              child: ValueListenableBuilder<String?>(
                valueListenable: _selectedNotifier,
                builder: (context, selectedValue, _) {
                  final isSelected = selectedValue == item;
                  return Row(
                    children: [
                      Expanded(
                        child: Text(
                          item,
                          style: TextStyle(
                            fontSize: 14,
                            color: isSelected ? Colors.blue : context.textColor,
                            fontWeight: isSelected
                                ? FontWeight.bold
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                      if (isSelected)
                        const Icon(
                          Icons.check_circle,
                          color: Colors.blue,
                          size: 18,
                        ),
                    ],
                  );
                },
              ),
            );
          }).toList(),
          valueListenable: _selectedNotifier,
          onChanged: (val) {
            _selectedNotifier.value = _sanitize(val, result);
            widget.valueChanged(val);
          },
          buttonStyleData: const ButtonStyleData(
            padding: EdgeInsets.symmetric(horizontal: 16),
            height: 40,
            width: double.infinity,
          ),
          dropdownStyleData: DropdownStyleData(
            maxHeight: 200,
            decoration: BoxDecoration(
              color: context.cardColor,
              borderRadius: BorderRadius.circular(8),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(26),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            scrollbarTheme: legacy.ScrollbarThemeData(
              radius: const Radius.circular(40),
              thickness: WidgetStateProperty.all(6),
              thumbVisibility: WidgetStateProperty.all(true),
            ),
          ),
          menuItemStyleData: const MenuItemStyleData(
            padding: EdgeInsets.symmetric(horizontal: 16),
          ),
        ),
      ),
    );
  }
}

class ValidityDropdownListWidget extends ConsumerStatefulWidget {
  const ValidityDropdownListWidget({
    super.key,
    required this.valueChanged,
    required this.value,
    this.isShowTitle = true,
    this.hintText,
    this.height = 46.0, // প্যারামিটার হিসেবে হাইট নেওয়া হলো
  });

  final ValueChanged<String?> valueChanged;
  final String? value;
  final bool isShowTitle;
  final String? hintText;
  final double height;

  @override
  ConsumerState<ValidityDropdownListWidget> createState() =>
      _ValidityDropdownListWidgetState();
}

class _ValidityDropdownListWidgetState
    extends ConsumerState<ValidityDropdownListWidget> {
  late final ValueNotifier<String?> _selectedNotifier;

  String? _sanitize(String? raw, List<String> options) =>
      options.contains(raw) ? raw : null;

  @override
  void initState() {
    super.initState();
    final options = ref.read(validityProvider);
    _selectedNotifier = ValueNotifier<String?>(
      _sanitize(widget.value, options),
    );
  }

  @override
  void didUpdateWidget(covariant ValidityDropdownListWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      final options = ref.read(validityProvider);
      _selectedNotifier.value = _sanitize(widget.value, options);
    }
  }

  @override
  void dispose() {
    _selectedNotifier.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final List<String> result = ref.watch(validityProvider);
    final textTheme = Theme.of(context).textTheme;

    return Container(
      decoration: BoxDecoration(
        color: context.tapBg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: ValueListenableBuilder<String?>(
        valueListenable: _selectedNotifier,
        builder: (context, safeValue, _) {
          return DropdownButton2<String>(
            isExpanded: true,
            underline: const SizedBox.shrink(),
            hint: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                widget.hintText ?? 'Validity',
                style: TextStyle(
                  fontSize: 14,
                  color: context.textColor.withValues(alpha: 0.50),
                ),
              ),
            ),
            selectedItemBuilder: (BuildContext context) {
              return result.map<Widget>((String item) {
                return Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    item,
                    style: textTheme.bodyMedium?.copyWith(
                      fontSize: 14,
                      color: context.textColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                );
              }).toList();
            },
            items: result.map<DropdownItem<String>>((String item) {
              final isSelected = safeValue == item;
              return DropdownItem<String>(
                value: item,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        item,
                        style: TextStyle(
                          fontSize: 14,
                          color: isSelected ? Colors.blue : context.textColor,
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                        ),
                      ),
                    ),
                    if (isSelected)
                      const Icon(
                        Icons.check_circle,
                        color: Colors.blue,
                        size: 18,
                      ),
                  ],
                ),
              );
            }).toList(),
            valueListenable: _selectedNotifier,
            onChanged: (val) {
              _selectedNotifier.value = _sanitize(val, result);
              widget.valueChanged(val);
            },
            buttonStyleData: ButtonStyleData(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              height: widget.height,
              width: double.infinity,
            ),
            dropdownStyleData: DropdownStyleData(
              maxHeight: 200,
              decoration: BoxDecoration(
                color: context.cardColor,
                borderRadius: BorderRadius.circular(8),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.1),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
            ),
            menuItemStyleData: MenuItemStyleData(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              overlayColor: WidgetStateProperty.all(
                Colors.blue.withValues(alpha: 0.1),
              ),
            ),
          );
        },
      ),
    );
  }
}
