import 'package:flutter/services.dart';

/// A price field showing only zero ("0", "0.0", "0.00") is replaced by the
/// first digit typed, instead of the digit being added to the zeros.
///
/// Before, typing "5" into "0.00" gave "0.005", which the field's
/// 1–2-decimal filter cut back to "0.0"/"0.00", so the user had to delete
/// the zeros first. "0" then "." still gives "0." (to type 0.5), and deleting
/// works as before. Put it before the field's digit filter.
class ZeroPriceInputFormatter extends TextInputFormatter {
  const ZeroPriceInputFormatter();

  static final _onlyZero = RegExp(r'^0+(\.0*)?$');
  static final _digit = RegExp(r'^\d$');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final oldText = oldValue.text;
    // "0." is the user typing a fraction, not a zero to replace.
    if (oldText.endsWith('.') || !_onlyZero.hasMatch(oldText)) {
      return newValue;
    }
    if (newValue.text.length != oldText.length + 1) return newValue;
    final end = newValue.selection.end;
    if (end < 1 || end > newValue.text.length) return newValue;
    final typed = newValue.text.substring(end - 1, end);
    // The rest must be the old text unchanged (one character inserted).
    final rest = newValue.text.replaceRange(end - 1, end, '');
    if (rest != oldText || !_digit.hasMatch(typed)) return newValue;
    return TextEditingValue(
      text: typed,
      selection: const TextSelection.collapsed(offset: 1),
    );
  }
}
