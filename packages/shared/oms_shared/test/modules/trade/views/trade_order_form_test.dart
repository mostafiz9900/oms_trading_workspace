import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:oms_shared/app/data/enums/app_enum.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/trade/views/local_widgets/trade_order_bar.dart';
import 'package:oms_shared/app/modules/trade/views/local_widgets/trade_order_form.dart';

import '../../../helpers/fake_socket.dart';
import '../../../helpers/fake_storage.dart';
import '../../../helpers/test_env.dart';

class _FakeHomeRepository implements HomeRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _QuietHomeController extends HomeController {
  _QuietHomeController(HomeRepository repo) : super(homeRepository: repo);

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  // ignore: must_call_super
  Future<void> onReady() async {}

  @override
  // ignore: must_call_super
  void onClose() {}
}

/// Optional: `TRADE_SHOT_DIR=/some/dir` writes PNGs of the form (Roboto).
final _shotDir = Platform.environment['TRADE_SHOT_DIR'];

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
  late HomeController home;
  late ValueNotifier<bool> advancedOpen;

  setUpAll(() async {
    await initTestStorage();
    if (_shotDir != null) await _loadRoboto();
  });

  setUp(() async {
    await clearTestStorage();
    initTestAppConfig();
    final repo = _FakeHomeRepository();
    Get.put<HomeRepository>(repo);
    Get.put(MarketSocketService());
    Get.put(CompaniesController());
    Get.put(MarketIndexController(repo));
    Get.put(
      WebSocketService(
        connector: FakeChannel.new,
        onlineChanges: const Stream.empty(),
      ),
    );
    advancedOpen = ValueNotifier(false);
    addTearDown(advancedOpen.dispose);
    home = Get.put<HomeController>(_QuietHomeController(repo));
    home
      ..disclosedQtyTextEditField = TextEditingController()
      ..qtyTextEditField = TextEditingController()
      ..minQtyTextEditField = TextEditingController()
      ..tradPriceTextEditField = TextEditingController(text: '250.5')
      ..tradePriceFocusNode = FocusNode()
      ..marketData = const MarketModel(orderBook: 101, shortName: 'GP')
      // What HomeController.onReady picks (first of each list).
      ..selectOrderType = 'Limit'
      ..selectType = 'Placed'
      ..selectValidity = 'Day';
    home.qtyTextEditField.addListener(home.calculateTotal);
    home.tradPriceTextEditField.addListener(home.calculateTotal);
  });

  tearDown(Get.reset);

  final boundary = GlobalKey();

  Future<void> pump(
    WidgetTester tester, {
    double width = 390,
    ThemeMode mode = ThemeMode.light,
  }) async {
    tester.view.physicalSize = Size(width, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: GetMaterialApp(
          builder: testLegacyMaterialBuilder,
          theme: ThemeData.light().copyWith(
            textTheme: ThemeData.light().textTheme.apply(fontFamily: 'Roboto'),
          ),
          darkTheme: ThemeData.dark().copyWith(
            textTheme: ThemeData.dark().textTheme.apply(fontFamily: 'Roboto'),
          ),
          themeMode: mode,
          // As on the Trade page: form scrolls, bar fixed at the bottom.
          home: RepaintBoundary(
            key: boundary,
            child: Scaffold(
              bottomNavigationBar: TradeOrderBar(advancedOpen: advancedOpen),
              body: SingleChildScrollView(
                child: TradeOrderForm(
                  homeCon: home,
                  advancedOpen: advancedOpen,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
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

  testWidgets('advanced options closed; header shows validity and type', (
    tester,
  ) async {
    await pump(tester);
    await shot(tester, 'closed_light');

    expect(find.text('Advanced options'), findsOneWidget);
    expect(find.text('Day · Placed'), findsOneWidget);
    expect(find.text('Validity'), findsNothing, reason: 'closed');
    expect(find.text('Buy GP'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('open: pick validity, type and min qty', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Advanced options'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('IOC'));
    await tester.tap(find.text('Park'));
    await tester.enterText(find.byKey(TradeOrderForm.minQtyFieldKey), '50');
    await tester.pumpAndSettle();
    await shot(tester, 'open_light');

    expect(home.selectValidity, 'IOC');
    expect(home.selectType, 'Park');
    expect(home.minQtyTextEditField.text, '50');
    expect(find.text('IOC · Park · Min 50'), findsOneWidget);

    // Order type: one-tap chips.
    await tester.tap(find.text('Market'));
    await tester.pump();
    expect(home.selectOrderType, 'Market');
  });

  testWidgets('a missing validity (modify dialog Cancel) opens the section', (
    tester,
  ) async {
    home.selectValidity = null;
    await pump(tester);

    expect(find.text('Validity'), findsOneWidget, reason: 'opened by itself');
    expect(find.text('Validity? · Placed'), findsOneWidget);
  });

  testWidgets('quick chips add, value and side update', (tester) async {
    await pump(tester);
    await tester.tap(find.text('+100'));
    await tester.tap(find.text('+1K'));
    await tester.pump();
    await shot(tester, 'qty_light');
    expect(home.qtyTextEditField.text, '1100');
    expect(find.text('2,75,550.00 BDT'), findsOneWidget);

    await tester.tap(find.text('Sell'));
    await tester.pump();
    expect(home.buySellTabActive, SideType2.SELL);
    expect(find.text('Sell GP'), findsOneWidget);
  });

  testWidgets('320 px phone, 1.5x font, open: no overflow, nothing clipped', (
    tester,
  ) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pump(tester, width: 320);
    await tester.tap(find.text('Advanced options'));
    await tester.pumpAndSettle();
    await shot(tester, 'open_320_font150');
    expect(tester.takeException(), isNull);

    final price = tester.getSize(find.byKey(TradeOrderForm.priceFieldKey));
    final minus = tester.getSize(find.bySemanticsLabel('Decrease price'));
    expect(price.height, greaterThanOrEqualTo(42));
    expect(minus.height, closeTo(price.height, 1), reason: '− as tall');
  });

  testWidgets('tablet: form and bar at most 600 px wide, centred', (
    tester,
  ) async {
    await pump(tester, width: 1000);
    await shot(tester, 'tablet_1000');
    final form = tester.getRect(find.byType(TradeOrderForm).first);
    final buy = tester.getRect(find.text('Buy GP'));
    final field = tester.getRect(find.byKey(TradeOrderForm.qtyFieldKey));
    expect(form.width, 1000, reason: 'the widget itself spans the page');
    expect(field.left, greaterThanOrEqualTo(200 - 1));
    expect(buy.right, lessThanOrEqualTo(800 + 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('320 px dark, open: no overflow', (tester) async {
    await pump(tester, width: 320, mode: ThemeMode.dark);
    await tester.tap(find.text('Advanced options'));
    await tester.pumpAndSettle();
    await shot(tester, 'open_dark_320');
    expect(tester.takeException(), isNull);
  });
}
