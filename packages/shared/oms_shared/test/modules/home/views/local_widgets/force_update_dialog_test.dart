import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/modules/home/views/local_widgets/force_update_dialog.dart';

import '../../../../helpers/test_env.dart';

/// Optional: `UPDATE_SHOT_DIR=/some/dir` writes PNGs of the dialog (Roboto).
final _shotDir = Platform.environment['UPDATE_SHOT_DIR'];

Future<void> _loadRoboto() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) return;
  final dir = '$root/bin/cache/artifacts/material_fonts';
  final roboto = FontLoader('Roboto');
  for (final name in ['Regular', 'Medium', 'Bold']) {
    final bytes = File('$dir/Roboto-$name.ttf').readAsBytesSync();
    roboto.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await roboto.load();
  final icons = FontLoader('MaterialIcons')
    ..addFont(
      Future.value(
        ByteData.sublistView(
          File('$dir/MaterialIcons-Regular.otf').readAsBytesSync(),
        ),
      ),
    );
  await icons.load();
}

void main() {
  final boundary = GlobalKey();

  setUpAll(() async {
    initTestAppConfig();
    if (_shotDir != null) await _loadRoboto();
  });

  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
    bool dark = false,
    bool isIOS = false,
    String? current = '1.0.0',
    VoidCallback? onUpdate,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(
          brightness: dark ? Brightness.dark : Brightness.light,
          fontFamily: _shotDir == null ? null : 'Roboto',
        ),
        home: RepaintBoundary(
          key: boundary,
          child: Scaffold(
            backgroundColor: Colors.black54,
            body: ForceUpdateDialog(
              houseName: 'Fakhrul Securities',
              currentVersion: current,
              latestVersion: '1.0.1',
              isIOS: isIOS,
              onUpdate: onUpdate ?? () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  Future<void> shot(WidgetTester tester, String name) async {
    if (_shotDir == null) return;
    await tester.runAsync(() async {
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await render.toImage(pixelRatio: 2);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$_shotDir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  }

  testWidgets('shows title, house, installed → latest and the store button', (
    tester,
  ) async {
    var taps = 0;
    await pump(tester, onUpdate: () => taps++);
    await shot(tester, 'update_light');

    expect(find.text('Update required'), findsOneWidget);
    expect(find.textContaining('Fakhrul Securities'), findsOneWidget);
    expect(find.textContaining('v1.0.0', findRichText: true), findsOneWidget);
    expect(find.textContaining('v1.0.1', findRichText: true), findsOneWidget);
    expect(find.text('Update on Google Play'), findsOneWidget);

    await tester.tap(find.byKey(ForceUpdateDialog.updateButtonKey));
    expect(taps, 1, reason: 'opens the store (HomeView callback)');
    expect(tester.takeException(), isNull);
  });

  testWidgets('iOS: App Store button; no installed version → latest only', (
    tester,
  ) async {
    await pump(tester, isIOS: true, current: null);
    expect(find.text('Update on App Store'), findsOneWidget);
    expect(find.textContaining('Installed', findRichText: true), findsNothing);
    expect(find.textContaining('v1.0.1', findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dark theme renders', (tester) async {
    await pump(tester, dark: true);
    await shot(tester, 'update_dark');
    expect(find.text('Update required'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (label, size, scale) in [
    ('small phone 320px @1.5x text', const Size(320, 568), 1.5),
    ('small phone 320px @2x text', const Size(320, 568), 2.0),
    ('tablet 1024px', const Size(1024, 768), 1.0),
  ]) {
    testWidgets('$label: no overflow, button reachable', (tester) async {
      await pump(tester, size: size, textScale: scale);
      await shot(tester, 'update_${size.width.toInt()}_${scale}x');
      expect(tester.takeException(), isNull);
      final dialog = tester.getSize(
        find
            .descendant(
              of: find.byType(Dialog),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(dialog.width, lessThanOrEqualTo(ForceUpdateDialog.maxWidth));
      await tester.ensureVisible(find.byKey(ForceUpdateDialog.updateButtonKey));
      await tester.pump();
      expect(
        find.byKey(ForceUpdateDialog.updateButtonKey).hitTestable(),
        findsOneWidget,
      );
    });
  }
}
