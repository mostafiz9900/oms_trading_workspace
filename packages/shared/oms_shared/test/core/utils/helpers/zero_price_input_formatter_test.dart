import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oms_shared/app/core/utils/helpers/zero_price_input_formatter.dart';

/// User report 2026-12-05: with 0 / 0.0 / 0.00 in the price field the zeros
/// had to be deleted before a price could be typed.
void main() {
  const formatter = ZeroPriceInputFormatter();
  // The Trade screen's DSE/CSE 0.10 tick-safe filter, applied after it as in the app.
  final tradeFilter = FilteringTextInputFormatter.allow(
    RegExp(r'^\d*\.?(?:\d0?)?'),
  );

  TextEditingValue value(String text, [int? cursor]) => TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: cursor ?? text.length),
  );

  /// Types [char] at [cursor] (end by default) into [text], through both
  /// formatters, and returns the field's new text.
  String type(String text, String char, {int? cursor}) {
    final at = cursor ?? text.length;
    final old = value(text, at);
    var next = value(text.replaceRange(at, at, char), at + 1);
    next = formatter.formatEditUpdate(old, next);
    return tradeFilter.formatEditUpdate(old, next).text;
  }

  group('zero in the field: the typed digit replaces it', () {
    for (final zero in ['0', '0.0', '0.00', '00']) {
      test('"$zero" + 5 -> "5"', () => expect(type(zero, '5'), '5'));
      test('"$zero" + 5 typed at the start -> "5"', () {
        expect(type(zero, '5', cursor: 0), '5');
      });
    }
  });

  group('everything else as before', () {
    test('"0" + "." -> "0." (to type 0.5)', () => expect(type('0', '.'), '0.'));
    test('"0." + 5 -> "0.5"', () => expect(type('0.', '5'), '0.5'));
    test('"3" + 5 -> "35"', () => expect(type('3', '5'), '35'));
    test('"30.0" + 5 -> off-tick blocked ("30.0")', () {
      expect(type('30.0', '5'), '30.0');
    });
    test('"30.2" + 5 -> off-tick .25 blocked ("30.2")', () {
      expect(type('30.2', '5'), '30.2');
    });
    test('"30.5" + 0 -> trailing .50 allowed ("30.50")', () {
      expect(type('30.5', '0'), '30.50');
    });
    test('"" + 5 -> "5"', () => expect(type('', '5'), '5'));
    test('"0.00" + letter: not a digit, rejected cleanly', () {
      expect(type('0.00', 'a'), '0.00');
    });
    test('deleting from "0.00" is not changed', () {
      final old = value('0.00');
      final next = value('0.0');
      expect(formatter.formatEditUpdate(old, next), next);
    });
    test('pasting over "0.00" is not changed', () {
      final old = value('0.00');
      final next = value('0.00125');
      expect(formatter.formatEditUpdate(old, next), next);
    });
  });
}
