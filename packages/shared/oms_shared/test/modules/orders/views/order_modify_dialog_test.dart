import 'package:broker_config/broker_config.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:oms_shared/app/data/enums/app_enum.dart';
import 'package:oms_shared/app/data/models/response/user_order.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/orders/views/local_widgets/order_form_dialog.dart';

import '../../../helpers/fake_socket.dart';
import '../../../helpers/fake_storage.dart';
import '../../../helpers/test_env.dart';

class _FakeHomeRepository implements HomeRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _QuietHomeController extends HomeController {
  _QuietHomeController(HomeRepository repo) : super(homeRepository: repo);

  final replaceCalls = <Map<String, dynamic>>[];

  @override
  void orderConfirmSubmittedReplaceOrder(
    SideType2 sideType,
    ActionsType action, {
    UserOrder? order,
    ExchangeScope scope = ExchangeScope.quoteTrade,
    String? priceText,
    String? qtyText,
    String? disclosedQtyText,
    String? minQtyText,
    String? orderType,
    String? validityText,
    String? typeText,
  }) {
    replaceCalls.add({
      'sideType': sideType,
      'action': action,
      'priceText': priceText,
      'qtyText': qtyText,
      'disclosedQtyText': disclosedQtyText,
      'minQtyText': minQtyText,
      'orderType': orderType,
      'validityText': validityText,
      'typeText': typeText,
    });
    super.orderConfirmSubmittedReplaceOrder(
      sideType,
      action,
      order: order,
      scope: scope,
      priceText: priceText,
      qtyText: qtyText,
      disclosedQtyText: disclosedQtyText,
      minQtyText: minQtyText,
      orderType: orderType,
      validityText: validityText,
      typeText: typeText,
    );
  }

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  // ignore: must_call_super
  void onClose() {}
}

void main() {
  late _QuietHomeController home;

  setUpAll(initTestStorage);

  setUp(() async {
    await clearTestStorage();
    initTestAppConfig(exchangeMode: ExchangeMode.dseAndCse);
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
    Get.put(ExchangeService()).select(StockExchange.cse);

    home = _QuietHomeController(repo);
    Get.put<HomeController>(home);
    home
      ..disclosedQtyTextEditField = TextEditingController()
      ..qtyTextEditField = TextEditingController()
      ..minQtyTextEditField = TextEditingController()
      ..tradPriceTextEditField = TextEditingController();
  });

  tearDown(() {
    home.disclosedQtyTextEditField.dispose();
    home.qtyTextEditField.dispose();
    home.minQtyTextEditField.dispose();
    home.tradPriceTextEditField.dispose();
    Get.reset();
    initTestAppConfig();
  });

  testWidgets(
    'CSE modify price edits and closes without reusing trade field controller',
    (tester) async {
      expect(ExchangeService.current, StockExchange.cse);

      // Keep the main trade price field mounted behind the dialog, as it is in
      // the live app's kept-alive navigation tree.
      await tester.pumpWidget(
        ProviderScope(
          child: GetMaterialApp(
            builder: testLegacyMaterialBuilder,
            home: Scaffold(
              body: TextFormField(controller: home.tradPriceTextEditField),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1));
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 1));
      });

      showOrderFormDialog(
        UserOrder(
          exchange: 'CSE',
          side: 'BUY',
          ordType: 'LIMIT',
          timeInForce: 'DAY',
          sentQty: 10,
          leavesQty: 10,
          limit: 250.50,
        ),
      );
      await tester.pumpAndSettle();

      final priceField = tester
          .widgetList<TextFormField>(find.byType(TextFormField))
          .firstWhere(
            (field) => field.controller != home.tradPriceTextEditField,
          );
      expect(priceField.controller, isNotNull);
      expect(priceField.controller, isNot(same(home.tradPriceTextEditField)));

      await tester.enterText(find.byWidget(priceField), '251.25');
      await tester.pump();
      expect(tester.takeException(), isNull);

      Get.back();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  Future<void> openDialog(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: GetMaterialApp(
          builder: testLegacyMaterialBuilder,
          home: Scaffold(
            body: Column(
              children: [
                TextFormField(controller: home.qtyTextEditField),
                TextFormField(controller: home.minQtyTextEditField),
                TextFormField(controller: home.disclosedQtyTextEditField),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    });
    home.qtyTextEditField.text = '7';
    showOrderFormDialog(
      UserOrder(
        side: 'BUY',
        ordType: 'LIMIT',
        timeInForce: 'DAY',
        sentQty: 10,
        leavesQty: 10,
        minQty: 2,
        displayQty: 3,
        limit: 250.50,
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder dialogField(String hint) => find.descendant(
    of: find.byType(AlertDialog),
    matching: find.ancestor(
      of: find.text(hint),
      matching: find.byType(TextFormField),
    ),
  );

  testWidgets('modify qty fields are the dialog\'s own, prefilled from the '
      'order; typing does not change the Trade page fields', (tester) async {
    await openDialog(tester);

    for (final hint in ['Qty.', 'Min Qty.', 'Disclosed Qty.']) {
      final c = tester.widget<TextFormField>(dialogField(hint)).controller;
      expect(c, isNot(same(home.qtyTextEditField)), reason: hint);
      expect(c, isNot(same(home.minQtyTextEditField)), reason: hint);
      expect(c, isNot(same(home.disclosedQtyTextEditField)), reason: hint);
    }
    expect(
      find.descendant(of: find.byType(AlertDialog), matching: find.text('10')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(AlertDialog), matching: find.text('2')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: find.byType(AlertDialog), matching: find.text('3')),
      findsOneWidget,
    );

    await tester.enterText(dialogField('Qty.'), '25');
    await tester.pump();
    expect(home.qtyTextEditField.text, '7');
    expect(tester.takeException(), isNull);

    Get.back();
    await tester.pumpAndSettle();
  });

  testWidgets(
    'Submit sends dialog values directly without mutating Trade page fields',
    (tester) async {
      setTestNetwork('none'); // stops the request right after dispatch
      await openDialog(tester);

      await tester.enterText(dialogField('Qty.'), '25');
      await tester.enterText(dialogField('Min Qty.'), '5');
      await tester.enterText(dialogField('Disclosed Qty.'), '4');
      await tester.tap(find.text('Submit'));
      await tester.pump();
      // Trade page fields are untouched.
      expect(home.qtyTextEditField.text, '7');
      expect(home.minQtyTextEditField.text, '');
      expect(home.disclosedQtyTextEditField.text, '');
      expect(home.tradPriceTextEditField.text, '');
      // Dialog values were passed directly to replace order.
      expect(home.replaceCalls, hasLength(1));
      expect(home.replaceCalls.single['qtyText'], '25');
      expect(home.replaceCalls.single['minQtyText'], '5');
      expect(home.replaceCalls.single['disclosedQtyText'], '4');
      expect(home.replaceCalls.single['priceText'], '250.5');
      expect(home.replaceCalls.single['orderType'], 'Limit');
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      Get.closeAllSnackbars();
      await tester.pumpAndSettle();
    },
  );

  testWidgets('CSE modify rejects Qty below Disclosed Qty', (tester) async {
    setTestNetwork('none');
    await openDialog(tester);
    final dialogHeight = tester.getSize(find.byType(AlertDialog)).height;

    await tester.enterText(dialogField('Qty.'), '2');
    await tester.pump();
    await tester.tap(find.text('Submit'));
    await tester.pump();
    expect(home.replaceCalls, isEmpty);
    expect(home.qtyTextEditField.text, '7');
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(
      find.text('Qty. cannot be less than Disclosed Qty. (3)'),
      findsOneWidget,
    );
    expect(tester.getSize(find.byType(AlertDialog)).height, dialogHeight);
    expect(tester.takeException(), isNull);

    await tester.enterText(dialogField('Qty.'), '3');
    await tester.pump();

    Get.closeAllSnackbars();
    await tester.pump();
    await tester.tap(find.text('Submit'));
    await tester.pump();
    expect(home.replaceCalls, hasLength(1));
    expect(home.replaceCalls.single['qtyText'], '3');
    expect(home.qtyTextEditField.text, '7');
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    Get.closeAllSnackbars();
    await tester.pumpAndSettle();
  });

  testWidgets(
    'DSE modify rejects Limit price <= 0, Qty < Disclosed Qty, and Qty < Min Qty',
    (tester) async {
      setTestNetwork('none');
      Get.find<ExchangeService>().select(StockExchange.dse);
      await openDialog(tester);

      // 1. Qty below Disclosed Qty (3) is blocked on DSE too.
      await tester.enterText(dialogField('Qty.'), '2');
      await tester.pump();
      await tester.tap(find.text('Submit'));
      await tester.pump();
      expect(home.replaceCalls, isEmpty);
      expect(
        find.text('Qty. cannot be less than Disclosed Qty. (3)'),
        findsOneWidget,
      );

      // 2. Qty below Min Qty is blocked on DSE & CSE.
      Get.closeAllSnackbars();
      await tester.enterText(dialogField('Qty.'), '4');
      await tester.enterText(dialogField('Min Qty.'), '5');
      await tester.pump();
      await tester.tap(find.text('Submit'));
      await tester.pump();
      expect(home.replaceCalls, isEmpty);
      expect(find.text('Qty. cannot be less than Min Qty. (5)'), findsOneWidget);

      // 3. Limit price <= 0 is blocked.
      Get.closeAllSnackbars();
      await tester.enterText(dialogField('Qty.'), '5');
      await tester.enterText(dialogField('0.00'), '0.00');
      await tester.pump();
      await tester.tap(find.text('Submit'));
      await tester.pump();
      expect(home.replaceCalls, isEmpty);
      expect(find.text('Enter a valid limit price'), findsOneWidget);

      // 4. Valid price & qty submits cleanly.
      Get.closeAllSnackbars();
      await tester.enterText(dialogField('0.00'), '251.00');
      await tester.pump();
      await tester.tap(find.text('Submit'));
      await tester.pump();
      expect(home.replaceCalls, hasLength(1));
      expect(home.replaceCalls.single['qtyText'], '5');
      expect(home.replaceCalls.single['priceText'], '251.00');
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      Get.closeAllSnackbars();
      await tester.pumpAndSettle();
    },
  );

  testWidgets('Cancel leaves the Trade page fields intact', (tester) async {
    await openDialog(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(home.qtyTextEditField.text, '7');
    expect(home.minQtyTextEditField.text, '');
    expect(home.disclosedQtyTextEditField.text, '');
  });

  testWidgets(
    'Modify dialog handles IOC/FOK/unknown validity and order type without dropdown assert',
    (tester) async {
      home.selectOrderType = 'Limit';
      home.selectValidity = 'Day';
      await tester.pumpWidget(
        ProviderScope(
          child: GetMaterialApp(
            builder: testLegacyMaterialBuilder,
            home: const Scaffold(body: SizedBox.shrink()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1));
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 1));
      });

      showOrderFormDialog(
        UserOrder(
          side: 'BUY',
          ordType: 'MARKET_AT_BEST',
          timeInForce: 'IOC',
          sentQty: 10,
          leavesQty: 10,
          limit: 250.5,
        ),
      );
      await tester.pumpAndSettle();

      // Dialog renders IOC safely and does not overwrite HomeController's
      // Trade-tab selections.
      expect(find.text('IOC'), findsOneWidget);
      expect(home.selectValidity, 'Day');
      expect(home.selectOrderType, 'Limit');
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Submit unfocuses active field and ignores rapid double-tap', (
    tester,
  ) async {
    setTestNetwork('none');
    await openDialog(tester);

    final qty = dialogField('Qty.');
    await tester.tap(qty);
    await tester.pump();
    final fieldFocus = FocusManager.instance.primaryFocus!;
    expect(fieldFocus.hasPrimaryFocus, isTrue);

    await tester.enterText(qty, '15');
    await tester.pump();

    await tester.tap(find.text('Submit'));
    // Focus detached before dialog pop finishes.
    expect(fieldFocus.hasPrimaryFocus, isFalse);
    await tester.pump(const Duration(milliseconds: 16));
    // Rapid second tap during fade-out is ignored.
    await tester.tap(find.text('Submit'), warnIfMissed: false);

    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    Get.closeAllSnackbars();
    await tester.pumpAndSettle();
    expect(home.replaceCalls, hasLength(1));
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Partially filled BUY & SELL orders prefill sentQty, require qty > cumQty (e.g. 400 -> 401+), and block <= cumQty',
    (tester) async {
      setTestNetwork('none');
      Get.find<ExchangeService>().select(StockExchange.dse);
      await tester.pumpWidget(
        ProviderScope(
          child: GetMaterialApp(
            builder: testLegacyMaterialBuilder,
            home: const Scaffold(body: SizedBox.shrink()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1));
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 1));
      });

      for (final side in ['BUY', 'SELL']) {
        home.replaceCalls.clear();

        showOrderFormDialog(
          UserOrder(
            side: side,
            ordType: 'LIMIT',
            timeInForce: 'DAY',
            sentQty: 500,
            cumQty: 400,
            leavesQty: 100,
            limit: 120.0,
          ),
        );
        await tester.pumpAndSettle();

        // Prefills total sentQty (500), NOT remaining leavesQty (100).
        final qtyCtrl = tester
            .widget<TextFormField>(dialogField('Qty.'))
            .controller!;
        expect(qtyCtrl.text, '500');
        expect(find.byKey(const Key('modify_filled_qty_hint')), findsOneWidget);
        expect(
          find.text('Filled: 400 · Rem: 100 · Min: 401 (400+)'),
          findsOneWidget,
        );

        // Equal to filled qty (400 <= 400) MUST be blocked.
        await tester.enterText(dialogField('Qty.'), '400');
        await tester.pump();
        await tester.tap(find.text('Submit'));
        await tester.pump();
        expect(home.replaceCalls, isEmpty);
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(
          find.text('Qty. must be greater than filled qty (400). Min qty: 401'),
          findsOneWidget,
        );

        // Below filled qty (399 < 400) MUST also be blocked.
        Get.closeAllSnackbars();
        await tester.enterText(dialogField('Qty.'), '399');
        await tester.pump();
        await tester.tap(find.text('Submit'));
        await tester.pump();
        expect(home.replaceCalls, isEmpty);

        // Strictly greater than filled qty (401 > 400) is allowed and submits 401.
        Get.closeAllSnackbars();
        await tester.enterText(dialogField('Qty.'), '401');
        await tester.pump();
        await tester.tap(find.text('Submit'));
        await tester.pump();
        expect(home.replaceCalls, hasLength(1));
        expect(home.replaceCalls.single['qtyText'], '401');
        for (var i = 0; i < 40; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        Get.closeAllSnackbars();
        await tester.pumpAndSettle();
      }
    },
  );

  testWidgets(
    'Modify dialog prefills Placed (never bleeds Trade tab Park/Unpark) when order.execInst is null',
    (tester) async {
      setTestNetwork('none');
      home.selectType = 'Park';
      await tester.pumpWidget(
        ProviderScope(
          child: GetMaterialApp(
            builder: testLegacyMaterialBuilder,
            home: const Scaffold(body: SizedBox.shrink()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1));
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 1));
      });

      // 1. Normal Placed order (execInst: null) must prefill Placed, not Park.
      showOrderFormDialog(
        UserOrder(
          side: 'BUY',
          ordType: 'LIMIT',
          timeInForce: '0',
          execInst: null,
          sentQty: 100,
          leavesQty: 100,
          limit: 120.0,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Placed'), findsOneWidget);
      expect(find.text('Park'), findsNothing);

      await tester.tap(find.text('Submit'));
      await tester.pump();
      expect(home.replaceCalls, hasLength(1));
      expect(home.replaceCalls.single['typeText'], 'Placed');
      expect(
        TradeMixin.execInstPayloadValue(
          home.replaceCalls.single['typeText'] as String?,
        ),
        isNull,
      );
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      Get.closeAllSnackbars();
      await tester.pumpAndSettle();

      // 2. An actually parked order (execInst: 'S') still prefills Park.
      home.replaceCalls.clear();
      home.selectType = 'Placed';
      showOrderFormDialog(
        UserOrder(
          side: 'BUY',
          ordType: 'LIMIT',
          timeInForce: '0',
          execInst: 'S',
          sentQty: 100,
          leavesQty: 100,
          limit: 120.0,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Park'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'Modify dialog hides Limit price field and shows Price: 0 banner for Market and Market At Best orders',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: GetMaterialApp(
            builder: testLegacyMaterialBuilder,
            home: const Scaffold(body: SizedBox.shrink()),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1));
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 1));
      });

      showOrderFormDialog(
        UserOrder(
          side: 'BUY',
          ordType: 'MARKET',
          timeInForce: '0',
          sentQty: 50,
          leavesQty: 50,
          limit: 0.0,
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('modify_market_price_banner')),
        findsOneWidget,
      );
      expect(find.text('Market Price'), findsOneWidget);
      expect(find.text('Price: 0'), findsOneWidget);
      expect(dialogField('0.00'), findsNothing);

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    },
  );
}
