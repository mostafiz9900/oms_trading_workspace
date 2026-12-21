import 'dart:convert';

import 'package:broker_config/broker_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/core/utils/helpers/app_helper.dart';
import 'package:oms_shared/app/core/values/storage.dart';
import 'package:oms_shared/app/data/enums/app_enum.dart';
import 'package:oms_shared/app/data/models/order_confirm_holder.dart';
import 'package:oms_shared/app/data/models/response/market_depth_model.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/models/response/user_balance.dart';
import 'package:oms_shared/app/data/models/response/user_profile.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/cse_market_service.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/data/services/storage_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/trade/views/local_widgets/bank_percentage_widget.dart';
import 'package:oms_shared/app/modules/trade/views/local_widgets/market_depth_sticky_delegate.dart';
import 'package:oms_shared/app/modules/trade/views/local_widgets/trade_client_code_widget.dart';
import 'package:oms_shared/app/modules/trade/views/local_widgets/trade_confirm_order.dart';
import 'package:oms_shared/app/modules/trade/views/local_widgets/trade_order_bar.dart';
import 'package:oms_shared/app/modules/trade/views/local_widgets/trade_order_form.dart';
import 'package:oms_shared/app/modules/trade/views/trade_widget.dart';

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
  late List<FakeChannel> sockets;
  late HomeController home;

  setUpAll(initTestStorage);

  setUp(() async {
    await clearTestStorage();
    await StorageService.save(StorageConstants.token, 'access-token');
    setTestNetwork('wifi');
    Helpers.resetErrorSnackbar();
    sockets = [];
  });

  tearDown(() {
    Get.reset();
    initTestAppConfig();
  });

  HomeController setupControllers({
    required ExchangeMode mode,
    StockExchange? selectedExchange,
    String? cseTraderCode,
    MarketModel? marketData,
    bool registerCseService = false,
  }) {
    initTestAppConfig(exchangeMode: mode);
    final repo = _FakeHomeRepository();
    Get.put<HomeRepository>(repo);
    Get.put(MarketSocketService());
    Get.put(CompaniesController());
    Get.put(MarketIndexController(repo));
    Get.put(
      WebSocketService(
        connector: (uri) => (sockets..add(FakeChannel(uri))).last,
        onlineChanges: const Stream.empty(),
      ),
    );
    final exchangeService = Get.put(ExchangeService());
    if (selectedExchange != null) {
      exchangeService.select(selectedExchange);
    }
    if (registerCseService) {
      final cse = Get.put<CseMarketService>(CseMarketService());
      cse.session.value = 'CSE_CONTINUOUS';
    }
    final controller = Get.put<HomeController>(_QuietHomeController(repo))
      ..userInfo = UserProfile(
        id: 42,
        userDetail: UserDetail(
          boId: '1201234567890123',
          investorCode: 'C-100',
          traderId: 7,
          traderCode: 'TR01',
          cseTraderCode: cseTraderCode,
          branchId: 3,
        ),
      )
      ..marketData =
          marketData ??
          const MarketModel(
            shortName: 'GP',
            fullName: 'Grameenphone Ltd',
            ticker: 'GP',
            orderBook: 101,
            reference: 300,
            last: 301.5,
            isinCode: 'BD0001GP0001',
            instrumentType: 'EQUITY',
            board: 'PUBLIC',
            shareType: 'A',
            marketType: 'MAIN',
            group: 'PUBLIC',
          )
      ..selectOrderType = 'Limit'
      ..selectType = 'Placed'
      ..selectValidity = 'Day'
      ..disclosedQtyTextEditField = TextEditingController()
      ..qtyTextEditField = TextEditingController(text: '100')
      ..minQtyTextEditField = TextEditingController()
      ..tradPriceTextEditField = TextEditingController(text: '301.50')
      ..tradePriceFocusNode = FocusNode();
    controller.currentSession.value = 'DSE_CONTINUOUS';
    controller.qtyTextEditField.addListener(controller.calculateTotal);
    controller.tradPriceTextEditField.addListener(controller.calculateTotal);
    return controller;
  }

  Future<FakeChannel> openOrderSocket(WidgetTester tester) async {
    await tester.pump();
    final socket = sockets.singleWhere((s) => s.uri.path.contains('/order/'));
    socket.open();
    await tester.pump(const Duration(milliseconds: 200));
    return socket;
  }

  Future<void> resetApp(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
    Get.reset();
  }

  Future<void> finishSocketTest(WidgetTester tester) async {
    Get.delete<WebSocketService>(force: true);
    const step = Duration(milliseconds: 100);
    for (var t = Duration.zero; t < const Duration(seconds: 16); t += step) {
      await tester.pump(step);
    }
    Get.closeAllSnackbars();
    await tester.pumpAndSettle();
  }

  group('Confirm order snapshot integrity across exchange modes', () {
    testWidgets(
      'dseAndCse: DSE snapshot stays immutable even if exchange and form mutate',
      (tester) async {
        await resetApp(tester);
        home = setupControllers(
          mode: ExchangeMode.dseAndCse,
          selectedExchange: StockExchange.dse,
          cseTraderCode: 'CSE-TR9',
          registerCseService: true,
        );

        final holder = OrderConfirmHolder(
          sideType: SideType2.BUY,
          marketData: home.marketData,
          orderType: 'Limit',
          type: 'Placed',
          validity: 'Day',
          qty: '100',
          disclosedQty: '25',
          minQty: '10',
          price: 301.5,
          exchange: home.orderExchange,
          session: home.orderSession,
        );

        await tester.binding.setSurfaceSize(const Size(800, 1600));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          GetMaterialApp(home: TradeConfirmOrders(orderConfirm: holder)),
        );
        await tester.pump();

        // Mutate live HomeController state after confirm screen opened.
        Get.find<ExchangeService>().select(StockExchange.cse);
        home.qtyTextEditField.text = '9999';
        home.tradPriceTextEditField.text = '10.00';
        home.disclosedQtyTextEditField.text = '500';
        home.minQtyTextEditField.text = '200';
        home.marketData = const MarketModel(
          shortName: 'BEXIMCO',
          ticker: 'BEXIMCO',
          orderBook: 999,
        );
        await tester.pump();

        // Screen still displays snapshotted DSE exchange.
        expect(find.text('DSE'), findsOneWidget);

        await tester.tap(find.text('Confirm Order').last);
        final socket = await openOrderSocket(tester);
        final sent =
            jsonDecode(socket.sent.single as String) as Map<String, dynamic>;

        expect(sent['symbol'], 'GP');
        expect(sent['order_book_id'], 101);
        expect(sent['qty'], 100);
        expect(sent['price'], 301.5);
        expect(sent['displayQty'], 25);
        expect(sent['minQty'], 10);
        expect(sent['exchange'], 'DSE');
        expect(sent['session'], 'DSE_CONTINUOUS');
        expect(sent['cse_trader_code'], isNull);

        await finishSocketTest(tester);
      },
    );

    testWidgets(
      'dseAndCse: CSE snapshot keeps CSE exchange, session and trader code',
      (tester) async {
        await resetApp(tester);
        home = setupControllers(
          mode: ExchangeMode.dseAndCse,
          selectedExchange: StockExchange.cse,
          cseTraderCode: 'CSE-TR9',
          registerCseService: true,
          marketData: const MarketModel(
            shortName: 'GP',
            fullName: 'Grameenphone Ltd',
            ticker: 'GP',
            orderBook: 'CSE_101001288',
            reference: 300,
            last: 302.0,
            isinCode: 'BD0001GP0001',
            instrumentType: 'EQUITY',
            board: 'PUBLIC',
            shareType: 'A',
            marketType: 'MAIN',
            group: 'PUBLIC',
          ),
        );

        final holder = OrderConfirmHolder(
          sideType: SideType2.SELL,
          marketData: home.marketData,
          orderType: 'Limit',
          type: 'Placed',
          validity: 'Day',
          qty: '50',
          disclosedQty: '0',
          minQty: '0',
          price: 302.0,
          exchange: home.orderExchange,
          session: home.orderSession,
        );

        await tester.binding.setSurfaceSize(const Size(800, 1600));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          GetMaterialApp(home: TradeConfirmOrders(orderConfirm: holder)),
        );
        await tester.pump();

        // Switch live selection back to DSE while confirm screen is open.
        Get.find<ExchangeService>().select(StockExchange.dse);
        home.qtyTextEditField.text = '1';
        await tester.pump();

        expect(find.text('CSE'), findsOneWidget);

        await tester.tap(find.text('Confirm Order').last);
        final socket = await openOrderSocket(tester);
        final sent =
            jsonDecode(socket.sent.single as String) as Map<String, dynamic>;

        expect(sent['side'], 'SELL');
        expect(sent['qty'], 50);
        expect(sent['price'], 302.0);
        expect(sent['order_book_id'], 101001288);
        expect(sent['exchange'], 'CSE');
        expect(sent['session'], 'CSE_CONTINUOUS');
        expect(sent['cse_trader_code'], 'CSE-TR9');

        await finishSocketTest(tester);
      },
    );

    testWidgets(
      'cseOnly: hides Exchange row and sends CSE order with controller session',
      (tester) async {
        await resetApp(tester);
        home = setupControllers(
          mode: ExchangeMode.cseOnly,
          cseTraderCode: 'CSE-ONLY-1',
        );
        home.currentSession.value = 'CSE_MAIN';

        final holder = OrderConfirmHolder(
          sideType: SideType2.BUY,
          marketData: home.marketData,
          orderType: 'Limit',
          type: 'Placed',
          validity: 'Day',
          qty: '80',
          disclosedQty: '20',
          minQty: '10',
          price: 301.5,
          exchange: home.orderExchange,
          session: home.orderSession,
        );

        await tester.binding.setSurfaceSize(const Size(800, 1600));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          GetMaterialApp(home: TradeConfirmOrders(orderConfirm: holder)),
        );
        await tester.pump();

        expect(find.text('Exchange'), findsNothing);

        await tester.tap(find.text('Confirm Order').last);
        final socket = await openOrderSocket(tester);
        final sent =
            jsonDecode(socket.sent.single as String) as Map<String, dynamic>;

        expect(sent['exchange'], 'CSE');
        expect(sent['session'], 'CSE_MAIN');
        expect(sent['cse_trader_code'], 'CSE-ONLY-1');
        expect(sent['qty'], 80);
        expect(sent['displayQty'], 20);
        expect(sent['minQty'], 10);

        await finishSocketTest(tester);
      },
    );
  });

  group('TradeOrderBar validation across dseOnly, dseAndCse, and cseOnly', () {
    for (final scenario in [
      (
        label: 'dseOnly',
        mode: ExchangeMode.dseOnly,
        exchange: StockExchange.dse,
        cseCode: null,
      ),
      (
        label: 'dseAndCse (DSE)',
        mode: ExchangeMode.dseAndCse,
        exchange: StockExchange.dse,
        cseCode: null,
      ),
      (
        label: 'dseAndCse (CSE)',
        mode: ExchangeMode.dseAndCse,
        exchange: StockExchange.cse,
        cseCode: 'CSE-TR1',
      ),
      (
        label: 'cseOnly',
        mode: ExchangeMode.cseOnly,
        exchange: StockExchange.cse,
        cseCode: 'CSE-TR1',
      ),
    ]) {
      testWidgets('${scenario.label}: rejects Qty < Disclosed Qty and Min Qty > Qty', (
        tester,
      ) async {
        await resetApp(tester);
        home = setupControllers(
          mode: scenario.mode,
          selectedExchange: scenario.exchange,
          cseTraderCode: scenario.cseCode,
        );
        final advancedOpen = ValueNotifier<bool>(false);
        addTearDown(advancedOpen.dispose);

        await tester.pumpWidget(
          ProviderScope(
            child: GetMaterialApp(
              builder: testLegacyMaterialBuilder,
              home: Scaffold(
                bottomNavigationBar: TradeOrderBar(advancedOpen: advancedOpen),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Disclosed qty > qty must not open confirm screen.
        home.qtyTextEditField.text = '10';
        home.disclosedQtyTextEditField.text = '25';
        await tester.tap(find.text('Buy GP'));
        await tester.pump(const Duration(milliseconds: 200));
        expect(TradeConfirmOrders.isOpen, isFalse);
        expect(
          find.text('Qty. cannot be less than Disclosed Qty. (25)'),
          findsOneWidget,
        );
        Get.closeAllSnackbars();
        await tester.pumpAndSettle();

        // Min qty > qty must not open confirm screen and opens Advanced options.
        home.disclosedQtyTextEditField.text = '';
        home.minQtyTextEditField.text = '15';
        await tester.tap(find.text('Buy GP'));
        await tester.pump(const Duration(milliseconds: 200));
        expect(TradeConfirmOrders.isOpen, isFalse);
        expect(advancedOpen.value, isTrue);
        expect(
          find.text('Min Qty. cannot be greater than Qty. (10)'),
          findsOneWidget,
        );
        Get.closeAllSnackbars();
        await tester.pumpAndSettle();
      });
    }

    for (final scenario in [
      (
        label: 'cseOnly without trader code',
        mode: ExchangeMode.cseOnly,
        exchange: StockExchange.cse,
      ),
      (
        label: 'dseAndCse on CSE without trader code',
        mode: ExchangeMode.dseAndCse,
        exchange: StockExchange.cse,
      ),
    ]) {
      testWidgets('${scenario.label}: blocks submit before confirm screen', (
        tester,
      ) async {
        await resetApp(tester);
        home = setupControllers(
          mode: scenario.mode,
          selectedExchange: scenario.exchange,
          cseTraderCode: null,
        );
        final advancedOpen = ValueNotifier<bool>(false);
        addTearDown(advancedOpen.dispose);

        await tester.pumpWidget(
          ProviderScope(
            child: GetMaterialApp(
              builder: testLegacyMaterialBuilder,
              home: Scaffold(
                bottomNavigationBar: TradeOrderBar(advancedOpen: advancedOpen),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Buy GP'));
        await tester.pump(const Duration(milliseconds: 200));
        expect(TradeConfirmOrders.isOpen, isFalse);
        expect(find.text(HomeState.cseTraderCodeMissingMessage), findsOneWidget);
        Get.closeAllSnackbars();
        await tester.pump(const Duration(seconds: 4));
        await tester.pumpAndSettle();
      });
    }
  });

  group('Trade UI hardening', () {
    testWidgets('Qty field enforces 9-digit limit and +1K clamps safely', (
      tester,
    ) async {
      await resetApp(tester);
      home = setupControllers(mode: ExchangeMode.dseOnly);
      final advancedOpen = ValueNotifier<bool>(false);
      addTearDown(advancedOpen.dispose);

      await tester.pumpWidget(
        ProviderScope(
          child: GetMaterialApp(
            builder: testLegacyMaterialBuilder,
            home: Scaffold(
              body: SingleChildScrollView(
                child: TradeOrderForm(
                  homeCon: home,
                  advancedOpen: advancedOpen,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(TradeOrderForm.qtyFieldKey),
        '999999999999999',
      );
      await tester.pump();
      expect(home.qtyTextEditField.text, '999999999');

      home.qtyTextEditField.text = '999999500';
      await tester.tap(find.text('+1K'));
      await tester.pump();
      expect(home.qtyTextEditField.text, '999999999');
    });

    testWidgets(
      'Expanded 15-row Market Depth caps sticky height cleanly with keyboard open',
      (tester) async {
        await resetApp(tester);
        home = setupControllers(mode: ExchangeMode.dseAndCse);
        home
          ..buys = [
            for (var i = 0; i < 15; i++)
              MarketDepthModel(q: 100 + i, p: 300.0 - i, o: 2),
          ]
          ..sells = [
            for (var i = 0; i < 15; i++)
              MarketDepthModel(q: 90 + i, p: 301.0 + i, o: 2),
          ];

        await tester.binding.setSurfaceSize(const Size(360, 700));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        addTearDown(tester.view.resetViewInsets);

        await tester.pumpWidget(
          ProviderScope(
            child: GetMaterialApp(
              builder: testLegacyMaterialBuilder,
              home: const TradeWidget(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Compact mode: pinned and bounded to 3 rows.
        final compactHeader = tester.widget<SliverPersistentHeader>(
          find.byType(SliverPersistentHeader),
        );
        expect(compactHeader.pinned, isTrue);
        final compactExtent = compactHeader.delegate.maxExtent;

        // Expand 15 rows and open keyboard: height stays capped at 6 visible rows.
        await tester.tap(find.text('Show More'));
        tester.view.viewInsets = const FakeViewPadding(bottom: 350);
        await tester.pumpAndSettle();

        final expandedHeader = tester.widget<SliverPersistentHeader>(
          find.byType(SliverPersistentHeader),
        );
        expect(expandedHeader.pinned, isTrue);
        expect(expandedHeader.delegate.maxExtent, greaterThan(compactExtent));
        expect(
          expandedHeader.delegate.maxExtent,
          lessThanOrEqualTo(
            MarketDepthStickyDelegate.headerHeight +
                1.0 +
                (MarketDepthStickyDelegate.maxExpandedVisibleRows *
                    MarketDepthStickyDelegate.rowHeight) +
                MarketDepthStickyDelegate.toggleButtonHeight +
                MarketDepthStickyDelegate.borderAllowance +
                MarketDepthStickyDelegate.bottomGap,
          ),
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'BankPercentageWidget shows pro ticker card with LTP, prices, activity and handles narrow 320px @ 1.5x',
      (tester) async {
        await resetApp(tester);
        home = setupControllers(
          mode: ExchangeMode.dseOnly,
          marketData: const MarketModel(
            shortName: 'GP',
            fullName: 'Grameenphone Ltd',
            shareType: 'A',
            marketType: 'PUBLIC',
            orderBook: 101,
            volume: 12345,
            val: 25000000.0, // 2.50 Cr
            trades: null,
            open: 300.0,
            high: 305.0,
            low: 298.0,
            reference: 299.0,
            last: 301.5,
            chg: 2.5,
            dl: 270.0,
            dh: 328.9,
          ),
        );

        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await tester.pumpWidget(
          GetMaterialApp(
            home: Scaffold(
              body: BankPercentageWidget(homeController: home),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final richTexts = tester
            .widgetList<RichText>(find.byType(RichText))
            .map((w) => w.text.toPlainText())
            .join(' ');
        expect(find.byKey(BankPercentageWidget.switchInstrumentKey), findsOneWidget);
        expect(richTexts, contains('Grameenphone Ltd'));
        expect(richTexts, contains('PUBLIC'));
        expect(richTexts, contains('301.50'));
        expect(richTexts, contains('Open 300.00'));
        expect(richTexts, contains('High 305.00'));
        expect(richTexts, contains('Max 328.90'));
        expect(richTexts, contains('Prev 299.00'));
        expect(richTexts, contains('Low 298.00'));
        expect(richTexts, contains('Min 270.00'));
        expect(richTexts, contains('Vol 12,345'));
        expect(richTexts, contains('Val 2.50 Cr'));
        expect(richTexts, contains('Trd 0'));
        expect(richTexts, isNot(contains('null')));
        expect(tester.takeException(), isNull);

        // Verify compact height at standard 1.0x text scale so Buy/Sell form
        // retains maximum vertical room.
        tester.platformDispatcher.textScaleFactorTestValue = 1.0;
        await tester.pumpAndSettle();
        final cardHeight = tester.getSize(find.byType(BankPercentageWidget)).height;
        expect(cardHeight, lessThanOrEqualTo(90.0));
      },
    );

    testWidgets(
      'TradeClientCodeWidget handles long ID and large balance on 320px at 1.5x',
      (tester) async {
        await resetApp(tester);
        home = setupControllers(mode: ExchangeMode.dseOnly);
        home.userInfo = UserProfile(
          id: 42,
          userDetail: UserDetail(investorCode: 'VERY-LONG-INVESTOR-CODE-987654'),
        );
        home.userBalanceData = UserBalance(amount: 987654321.50);

        tester.view.physicalSize = const Size(320, 640);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await tester.pumpWidget(
          const GetMaterialApp(
            home: Scaffold(body: TradeClientCodeWidget()),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'MarketDepthStickyDelegate never throws SliverGeometry layoutExtent > paintExtent when depth mutates while Trade is offstage',
      (tester) async {
        await resetApp(tester);
        home = setupControllers(mode: ExchangeMode.dseAndCse);
        home.buys = [];
        home.sells = [];

        final tabIndex = ValueNotifier<int>(0);
        addTearDown(tabIndex.dispose);
        await tester.binding.setSurfaceSize(const Size(360, 700));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          ProviderScope(
            child: GetMaterialApp(
              builder: testLegacyMaterialBuilder,
              home: ValueListenableBuilder<int>(
                valueListenable: tabIndex,
                builder: (_, index, _) => IndexedStack(
                  index: index,
                  children: const [SizedBox(), TradeWidget()],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Depth arrives while Trade is hidden (VisibleGetBuilder skips rebuild).
        home.buys = [
          for (var i = 0; i < 5; i++)
            MarketDepthModel(q: 100 + i, p: 300.0 - i, o: 2),
        ];
        home.sells = [
          for (var i = 0; i < 5; i++)
            MarketDepthModel(q: 90 + i, p: 301.0 + i, o: 2),
        ];
        home.update(['market_depth']);
        await tester.pump();

        // Trigger a relayout (e.g. keyboard/window resize) before switching tab.
        tester.view.viewInsets = const FakeViewPadding(bottom: 200);
        addTearDown(tester.view.resetViewInsets);
        await tester.pump();
        expect(tester.takeException(), isNull);

        // Switching to Trade now displays the new depth cleanly.
        tabIndex.value = 1;
        await tester.pumpAndSettle();
        expect(find.text('Show More'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
