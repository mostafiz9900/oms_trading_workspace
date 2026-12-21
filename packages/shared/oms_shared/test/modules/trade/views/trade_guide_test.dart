import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/models/response/user_balance.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/trade/views/local_widgets/trade_client_code_widget.dart';
import 'package:oms_shared/app/modules/trade/views/local_widgets/trade_guide_content.dart';
import 'package:oms_shared/app/modules/trade/views/local_widgets/trade_guide_sheet.dart';
import 'package:oms_shared/app/modules/trade/views/local_widgets/trade_info_icon.dart';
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

void main() {
  late HomeController home;
  late ValueNotifier<bool> advancedOpen;

  setUpAll(initTestStorage);

  setUp(() async {
    await clearTestStorage();
    initTestAppConfig();
    TradeGuideContent.bangla.value = false;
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
      ..qtyTextEditField = TextEditingController(text: '100')
      ..minQtyTextEditField = TextEditingController()
      ..tradPriceTextEditField = TextEditingController(text: '250.5')
      ..tradePriceFocusNode = FocusNode()
      ..marketData = const MarketModel(orderBook: 101, shortName: 'GP')
      ..selectOrderType = 'Limit'
      ..selectType = 'Placed'
      ..selectValidity = 'Day';
  });

  tearDown(() {
    TradeGuideContent.bangla.value = false;
    Get.reset();
  });

  Future<void> pump(
    WidgetTester tester, {
    Widget? body,
    double width = 390,
    double height = 820,
    double textScale = 1,
  }) async {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        child: GetMaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: testLegacyMaterialBuilder(context, child),
          ),
          home: Scaffold(
            bottomNavigationBar: TradeOrderBar(advancedOpen: advancedOpen),
            body: SingleChildScrollView(
              child:
                  body ??
                  TradeOrderForm(homeCon: home, advancedOpen: advancedOpen),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder info(TradeGuideTopic topic) => find.byKey(TradeInfoIcon.keyFor(topic));

  /// Text inside the open guide only (the form has the same words).
  Finder inGuide(String text) => find.descendant(
    of: find.byType(TradeGuideSheet),
    matching: find.text(text),
  );

  group('info icons', () {
    testWidgets('next to order type, price, quantities and order value', (
      tester,
    ) async {
      await pump(tester);
      expect(info(TradeGuideTopic.orderType), findsOneWidget);
      expect(info(TradeGuideTopic.price), findsOneWidget);
      expect(info(TradeGuideTopic.quantity), findsNWidgets(2));
      expect(info(TradeGuideTopic.review), findsOneWidget);
      expect(info(TradeGuideTopic.advanced), findsNothing, reason: 'closed');

      await tester.tap(find.text('Advanced options'));
      await tester.pumpAndSettle();
      expect(info(TradeGuideTopic.advanced), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    });

    testWidgets('tap shows the tip; the form keeps its values', (tester) async {
      await pump(tester);
      await tester.tap(info(TradeGuideTopic.price));
      await tester.pumpAndSettle();

      expect(find.text('Set the price'), findsOneWidget);
      expect(find.text('STEP 7'), findsOneWidget);
      expect(find.byKey(TradeGuideSheet.fullGuideKey), findsOneWidget);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Set the price'), findsNothing);

      expect(home.tradPriceTextEditField.text, '250.5');
      expect(home.qtyTextEditField.text, '100');
      expect(home.selectOrderType, 'Limit');
      expect(home.selectValidity, 'Day');
    });

    testWidgets('"full guide" opens the guide at that step', (tester) async {
      await pump(tester);
      await tester.tap(info(TradeGuideTopic.quantity).first);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(TradeGuideSheet.fullGuideKey));
      await tester.pumpAndSettle();

      expect(find.text('How to trade'), findsOneWidget);
      expect(find.text('Step 8 of 10'), findsOneWidget);
      expect(inGuide('Set the quantity'), findsOneWidget);
    });
  });

  group('How to trade guide', () {
    testWidgets('Next walks all 10 steps, Got it closes', (tester) async {
      await pump(tester);
      TradeGuideSheet.open();
      await tester.pumpAndSettle();

      expect(find.text('Step 1 of 10'), findsOneWidget);
      expect(
        tester
            .widget<OutlinedButton>(find.byKey(TradeGuideSheet.backKey))
            .onPressed,
        isNull,
        reason: 'no Back on step 1',
      );

      for (var i = 0; i < TradeGuideContent.steps.length; i++) {
        final step = TradeGuideContent.steps[i];
        expect(find.text('Step ${i + 1} of 10'), findsOneWidget);
        expect(inGuide(step.titleEn), findsOneWidget);
        await tester.tap(find.byKey(TradeGuideSheet.nextKey));
        await tester.pumpAndSettle();
      }
      expect(find.text('How to trade'), findsNothing, reason: 'Got it');
      expect(tester.takeException(), isNull);
    });

    testWidgets('Back and swipe move between steps', (tester) async {
      await pump(tester);
      TradeGuideSheet.open(start: TradeGuideTopic.depth);
      await tester.pumpAndSettle();
      expect(find.text('Step 4 of 10'), findsOneWidget);

      await tester.tap(find.byKey(TradeGuideSheet.backKey));
      await tester.pumpAndSettle();
      expect(find.text('Step 3 of 10'), findsOneWidget);

      await tester.fling(find.byType(PageView), const Offset(-300, 0), 1000);
      await tester.pumpAndSettle();
      expect(find.text('Step 4 of 10'), findsOneWidget);
    });

    testWidgets('বাংলা switch shows Bangla text and is kept', (tester) async {
      await pump(tester);
      TradeGuideSheet.open();
      await tester.pumpAndSettle();
      await tester.tap(find.text('বাংলা'));
      await tester.pumpAndSettle();

      expect(find.text('কীভাবে ট্রেড করবেন'), findsOneWidget);
      expect(find.text('শেয়ার বেছে নিন'), findsOneWidget);
      expect(find.text('পরের ধাপ'), findsOneWidget);
      expect(find.text('ধাপ ১ / ১০'), findsOneWidget);
      expect(find.text('ধাপ ১'), findsOneWidget);

      // Kept for the info tips.
      Navigator.of(tester.element(find.byType(TradeGuideSheet))).pop();
      await tester.pumpAndSettle();
      await tester.tap(info(TradeGuideTopic.price));
      await tester.pumpAndSettle();
      expect(find.text('দাম ঠিক করুন'), findsOneWidget);
    });

    testWidgets('320 px phone, 1.5x font: every step fits', (tester) async {
      await pump(tester, width: 320, height: 640, textScale: 1.5);
      TradeGuideSheet.open();
      await tester.pumpAndSettle();
      for (var i = 0; i < TradeGuideContent.steps.length; i++) {
        expect(tester.takeException(), isNull, reason: 'step ${i + 1}');
        // Long steps scroll inside the card.
        await tester.drag(
          find.byType(SingleChildScrollView).last,
          const Offset(0, -400),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(TradeGuideSheet.nextKey));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('every step has text in both languages', (tester) async {
      for (final step in TradeGuideContent.steps) {
        expect(step.pointsEn, isNotEmpty);
        expect(
          step.pointsEn.length,
          step.pointsBn.length,
          reason: step.titleEn,
        );
        expect(step.tipEn == null, step.tipBn == null, reason: step.titleEn);
      }
      expect(
        TradeGuideContent.steps.map((s) => s.topic).toList(),
        TradeGuideTopic.values,
      );
    });
  });

  group('Guide button in the ID card', () {
    testWidgets('no balance yet: "How to trade" link still there', (
      tester,
    ) async {
      home.userBalanceData = null;
      await pump(tester, body: const TradeClientCodeWidget());
      await tester.tap(find.byKey(TradeClientCodeWidget.guideButtonKey));
      await tester.pumpAndSettle();
      expect(find.text('Step 1 of 10'), findsOneWidget);
    });

    testWidgets('320 px, 1.5x font: ID card does not overflow', (tester) async {
      home.userBalanceData = UserBalance(amount: 98765432.10);
      await pump(
        tester,
        body: const TradeClientCodeWidget(),
        width: 320,
        textScale: 1.5,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
