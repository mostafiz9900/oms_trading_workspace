import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/core/utils/helpers/app_helper.dart';

/// Live report 2026-12-05: fast repeated taps queued one error message per
/// tap, shown one after another for a long time.
void main() {
  setUp(Helpers.resetErrorSnackbar);
  tearDown(Get.reset);

  /// Frame-sized steps, so snackbar animations run as on a device.
  Future<void> pumpFor(WidgetTester tester, Duration total) async {
    for (
      var t = Duration.zero;
      t < total;
      t += const Duration(milliseconds: 100)
    ) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> finish(WidgetTester tester) async {
    Get.closeAllSnackbars();
    await tester.pumpAndSettle();
  }

  testWidgets('same error tapped 5 times: shown once, nothing queued', (
    tester,
  ) async {
    await tester.pumpWidget(const GetMaterialApp(home: Scaffold()));

    for (var i = 0; i < 5; i++) {
      Helpers.snackbarForErorr2(bodyText: 'Input qty');
      await tester.pump(const Duration(milliseconds: 50));
    }
    await pumpFor(tester, const Duration(milliseconds: 500));
    expect(find.text('Input qty'), findsOneWidget);

    // Once it has gone, no second copy follows.
    await pumpFor(tester, const Duration(seconds: 6));
    expect(find.text('Input qty'), findsNothing);
    await finish(tester);
  });

  testWidgets('a different error replaces the one on screen', (tester) async {
    await tester.pumpWidget(const GetMaterialApp(home: Scaffold()));

    Helpers.snackbarForErorr2(bodyText: 'Select order type');
    await pumpFor(tester, const Duration(milliseconds: 500));
    Helpers.snackbarForErorr2(bodyText: 'Input qty');
    await pumpFor(tester, const Duration(seconds: 1));

    expect(find.text('Input qty'), findsOneWidget);
    expect(find.text('Select order type'), findsNothing);
    await finish(tester);
  });

  testWidgets('the same error after the window is shown again', (tester) async {
    await tester.pumpWidget(const GetMaterialApp(home: Scaffold()));

    Helpers.snackbarForErorr2(bodyText: 'Input qty');
    await pumpFor(tester, const Duration(seconds: 6));
    expect(find.text('Input qty'), findsNothing);
    Helpers.resetErrorSnackbar(); // the window is real time, not fake time

    Helpers.snackbarForErorr2(bodyText: 'Input qty');
    await pumpFor(tester, const Duration(milliseconds: 500));
    expect(find.text('Input qty'), findsOneWidget);
    await finish(tester);
  });
}
