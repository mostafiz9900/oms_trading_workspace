import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:oms_shared/app/data/services/screen_privacy_service.dart';
import 'package:oms_shared/app/global_widgets/secure_screen.dart';

void main() {
  late List<bool> calls;

  setUp(() {
    ScreenPrivacyService.reset();
    calls = [];
    ScreenPrivacyService.setSecure = (secure) async => calls.add(secure);
  });

  tearDown(ScreenPrivacyService.reset);

  Widget page({required bool enabled, bool second = false}) => Directionality(
    textDirection: TextDirection.ltr,
    child: Column(
      children: [
        SecureScreen(enabled: enabled, child: const Text('trade')),
        if (second) const SecureScreen(child: Text('confirm')),
      ],
    ),
  );

  testWidgets('a secure screen turns privacy on, leaving turns it off', (
    tester,
  ) async {
    await tester.pumpWidget(page(enabled: true));
    expect(calls, [true]);
    expect(ScreenPrivacyService.isSecure, isTrue);

    await tester.pumpWidget(const SizedBox());
    expect(calls, [true, false]);
    expect(ScreenPrivacyService.isSecure, isFalse);
  });

  testWidgets('switching tabs flips it (enabled false -> true -> false)', (
    tester,
  ) async {
    await tester.pumpWidget(page(enabled: false));
    expect(calls, isEmpty, reason: 'Market tab: nothing hidden');

    await tester.pumpWidget(page(enabled: true));
    await tester.pumpWidget(page(enabled: false));
    expect(calls, [true, false]);
  });

  testWidgets('two secure screens: one on, off only after both leave', (
    tester,
  ) async {
    await tester.pumpWidget(page(enabled: true, second: true));
    expect(calls, [true]);

    await tester.pumpWidget(page(enabled: true));
    expect(calls, [true], reason: 'Trade still shown');

    await tester.pumpWidget(page(enabled: false));
    expect(calls, [true, false]);
  });
}
