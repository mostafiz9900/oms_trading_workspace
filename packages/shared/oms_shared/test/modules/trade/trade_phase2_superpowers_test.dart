import 'package:broker_config/broker_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/data/enums/app_enum.dart';
import 'package:oms_shared/app/data/models/order_confirm_holder.dart';
import 'package:oms_shared/app/data/models/response/market_depth_model.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/models/response/position_response.dart';
import 'package:oms_shared/app/data/models/response/user_balance.dart';
import 'package:oms_shared/app/data/models/response/user_order.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/portfolio/controllers/position_controller.dart';
import 'package:oms_shared/app/modules/trade/data/trade_execution_helper.dart';
import 'package:oms_shared/app/modules/trade/views/local_widgets/trade_client_code_widget.dart';
import 'package:oms_shared/app/modules/trade/views/local_widgets/trade_confirm_order.dart';
import 'package:oms_shared/app/modules/trade/views/local_widgets/trade_order_form.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/fake_storage.dart';
import '../../helpers/test_env.dart';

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

class _QuietPositionController extends PositionController {
  @override
  // ignore: must_call_super
  void onInit() {}
}

void main() {
  setUpAll(initTestStorage);
  setUp(clearTestStorage);
  tearDown(Get.reset);

  group('TradeExecutionHelper', () {
    test('computes Buy cash allocation & Sell saleable allocation accurately', () {
      expect(
        TradeExecutionHelper.computeAllocationQty(
          isBuy: true,
          fraction: 0.50,
          availableCash: 100000,
          saleableQty: 400,
          unitPrice: 250.0,
        ),
        200,
      );
      expect(
        TradeExecutionHelper.computeAllocationQty(
          isBuy: false,
          fraction: 0.25,
          availableCash: 100000,
          saleableQty: 400,
          unitPrice: 250.0,
        ),
        100,
      );
      expect(
        TradeExecutionHelper.computeAllocationQty(
          isBuy: false,
          fraction: 1.0,
          availableCash: 0,
          saleableQty: 333,
          unitPrice: 250.0,
        ),
        333,
      );
      expect(
        TradeExecutionHelper.computeAllocationQty(
          isBuy: true,
          fraction: 1.0,
          availableCash: 10000,
          saleableQty: 0,
          unitPrice: 0,
        ),
        0,
      );
    });

    test('computes Sell P&L preview & Buy avg-down preview accurately', () {
      final pnl = TradeExecutionHelper.computeSellPnlPreview(
        sellPrice: 320.0,
        sellQty: 100,
        avgCost: 300.0,
      );
      expect(pnl, isNotNull);
      expect(pnl!.pnlAmount, closeTo(2000.0, 0.01));
      expect(pnl.pnlPercent, closeTo(6.6667, 0.01));

      final avg = TradeExecutionHelper.computeBuyAvgPreview(
        buyPrice: 280.0,
        buyQty: 100,
        currentQty: 100,
        currentAvg: 300.0,
      );
      expect(avg, isNotNull);
      expect(avg!.newAvg, closeTo(290.0, 0.01));
      expect(avg.delta, closeTo(-10.0, 0.01));
    });

    test('filters only active working open orders for the selected stock', () {
      const gp = MarketModel(orderBook: 101, shortName: 'GP');
      final orders = [
        UserOrder(
          name: 'GP',
          side: 'BUY',
          orderStatus: 'NEW',
          status: 'Working',
          leavesQty: 100,
        ),
        // Real OMS 'Z' + 'Working' order is active.
        UserOrder(
          name: 'GP',
          side: 'SELL',
          orderStatus: 'Z',
          status: 'Working',
          leavesQty: 25,
        ),
        // Partially filled order is still working.
        UserOrder(
          orderBookId: 101,
          side: 'BUY',
          orderStatus: 'PARTIALLY_FILLED',
          status: 'Working',
          leavesQty: 30,
          cumQty: 70,
        ),
        // Terminated replaced parent order must NOT appear as open even if leavesQty > 0.
        UserOrder(
          name: 'GP',
          side: 'BUY',
          orderStatus: 'REPLACED',
          status: 'Terminated',
          leavesQty: 100,
        ),
        // Done order must NOT appear as open.
        UserOrder(
          name: 'GP',
          side: 'SELL',
          orderStatus: 'FILLED',
          status: 'Done',
          leavesQty: 0,
        ),
        // Expired order must NOT appear as open.
        UserOrder(
          name: 'GP',
          side: 'BUY',
          orderStatus: 'NEW',
          status: 'Expired',
          leavesQty: 50,
        ),
        UserOrder(
          name: 'GP',
          side: 'BUY',
          orderStatus: 'CANCELED',
          status: 'Terminated',
          leavesQty: 0,
        ),
        UserOrder(
          name: 'BEXIMCO',
          side: 'BUY',
          orderStatus: 'NEW',
          status: 'Working',
          leavesQty: 50,
        ),
      ];
      final open = TradeExecutionHelper.openOrdersForInstrument(orders, gp);
      expect(open, hasLength(3));
      expect(open.map((o) => o.leavesQty).toList(), [100, 25, 30]);
    });

    test(
      'matchedAllocationFraction uniquely highlights one preset even for small capacities',
      () {
        // saleableQty = 2: 25% -> 0, 50% -> 1, 75% -> 1, Max -> 2.
        // qty == 1 should match ONLY 0.50 (ratio 1/2 = 0.50), not 0.75.
        expect(
          TradeExecutionHelper.matchedAllocationFraction(
            currentQty: 1,
            isBuy: false,
            availableCash: 0,
            saleableQty: 2,
            unitPrice: 100,
          ),
          0.50,
        );
        expect(
          TradeExecutionHelper.matchedAllocationFraction(
            currentQty: 2,
            isBuy: false,
            availableCash: 0,
            saleableQty: 2,
            unitPrice: 100,
          ),
          1.0,
        );
        // Custom qty (37 out of 100) matches no preset.
        expect(
          TradeExecutionHelper.matchedAllocationFraction(
            currentQty: 37,
            isBuy: true,
            availableCash: 10000,
            saleableQty: 0,
            unitPrice: 100,
          ),
          isNull,
        );
        expect(
          TradeExecutionHelper.allocationUsedPercent(
            currentQty: 150,
            maxAllocQty: 100,
          ),
          closeTo(150.0, 0.01),
        );
      },
    );
  });

  group('Phase 2 Trade Widgets', () {
    late HomeController home;
    late PositionController posCon;
    late ValueNotifier<bool> advancedOpen;

    Future<void> initControllers({
      ExchangeMode mode = ExchangeMode.dseOnly,
    }) async {
      initTestAppConfig(exchangeMode: mode);
      final repo = _FakeHomeRepository();
      Get.put<HomeRepository>(repo);
      Get.put(ExchangeService());
      Get.put(MarketSocketService());
      Get.put(CompaniesController());
      Get.put(MarketIndexController(repo));
      Get.put(
        WebSocketService(
          connector: FakeChannel.new,
          onlineChanges: const Stream.empty(),
        ),
      );
      home = Get.put<HomeController>(_QuietHomeController(repo));
      posCon = Get.put<PositionController>(_QuietPositionController());
      advancedOpen = ValueNotifier<bool>(false);
      addTearDown(advancedOpen.dispose);

      const gp = MarketModel(
        orderBook: 101,
        shortName: 'GP',
        isinCode: 'BD0172GP0004',
        last: 320.0,
        reference: 315.0,
      );
      home
        ..marketData = gp
        ..buySellTabActive = SideType2.BUY
        ..tradPriceTextEditField = TextEditingController(text: '320')
        ..qtyTextEditField = TextEditingController(text: '')
        ..disclosedQtyTextEditField = TextEditingController()
        ..minQtyTextEditField = TextEditingController()
        ..tradePriceFocusNode = FocusNode()
        ..selectOrderType = 'Limit'
        ..selectType = 'Placed'
        ..selectValidity = 'Day'
        ..userBalanceData = UserBalance(
          amount: 64000.0,
          intradayAmount: 15000.0,
        );

      posCon.positions = PositionResponse(
        data: [
          PositionModel(
            isin: 'BD0172GP0004',
            securityCode: 'GP',
            sellablePosition: 200,
            totalQty: 200,
            avgPrice: 300.0,
          ),
        ],
      );
    }

    testWidgets(
      'Allocation % chips fill Buy cash qty & Sell Pos qty and render Buy Avg-Down & Sell P&L strips',
      (tester) async {
        await initControllers();

        await tester.pumpWidget(
          ProviderScope(
            child: GetMaterialApp(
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
        await tester.pump();

        // Initially qty is empty -> preview strips hidden, Buy allocation header shows Max: 200 sh.
        expect(find.byKey(const Key('trade_buy_avg_preview')), findsNothing);
        expect(find.byKey(const Key('trade_sell_pnl_preview')), findsNothing);
        expect(find.text('By Balance'), findsOneWidget);
        expect(find.text('Max: 200 sh'), findsOneWidget);

        // Tap 25% on BUY (25% of 64,000 / 320 = 50 shares)
        await tester.tap(find.byKey(const ValueKey('trade_alloc_25')));
        await tester.pump();
        expect(home.qtyTextEditField.text, '50');
        expect(find.text('50 / 200 sh (25%)'), findsOneWidget);

        // Tap 50% on BUY (50% of 64,000 / 320 = 100 shares)
        await tester.tap(find.byKey(const ValueKey('trade_alloc_50')));
        await tester.pump();
        expect(home.qtyTextEditField.text, '100');
        expect(find.text('100 / 200 sh (50%)'), findsOneWidget);
        expect(find.byKey(const Key('trade_buy_avg_preview')), findsOneWidget);

        // Price doubles (320 -> 640): max buyable immediately updates to 100 sh (100%).
        home.tradPriceTextEditField.text = '640';
        await tester.pump();
        expect(find.text('100 / 100 sh (100%)'), findsOneWidget);

        // Exceeding balance shows clear > Bal warning.
        home.qtyTextEditField.text = '150';
        await tester.pump();
        expect(find.text('150 / 100 sh (> Bal)'), findsOneWidget);

        // Clearing price and tapping 50% falls back to live LTP (320) AND populates price field.
        home.tradPriceTextEditField.text = '';
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('trade_alloc_50')));
        await tester.pump();
        expect(home.tradPriceTextEditField.text, '320.00');
        expect(home.qtyTextEditField.text, '100');

        // Switch to SELL -> header switches to By Saleable Pos & Max 200 sh.
        home.buySellTabActive = SideType2.SELL;
        home.update(['buy_sell_tab']);
        await tester.pump();
        expect(find.text('By Saleable Pos'), findsOneWidget);
        expect(find.text('100 / 200 sh (50%)'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('trade_alloc_100')));
        await tester.pump();
        expect(home.qtyTextEditField.text, '200');
        expect(find.text('200 / 200 sh (100%)'), findsOneWidget);
        expect(find.byKey(const Key('trade_sell_pnl_preview')), findsOneWidget);
        expect(find.textContaining('Est. P&L'), findsOneWidget);

        // Zero saleable position disables Sell % chips and explains clearly.
        posCon.positions = PositionResponse(data: const []);
        posCon.update([PositionController.saleableUpdateId]);
        await tester.pump();
        expect(find.text('No saleable shares'), findsOneWidget);
        home.qtyTextEditField.text = '';
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('trade_alloc_100')));
        await tester.pump();
        expect(home.qtyTextEditField.text, '');

        // Small saleable position (2 shares): 25% (= 0) is disabled, 50% (= 1) works.
        posCon.positions = PositionResponse(
          data: [
            PositionModel(
              isin: 'BD0172GP0004',
              securityCode: 'GP',
              sellablePosition: 2,
              totalQty: 2,
              avgPrice: 300.0,
            ),
          ],
        );
        posCon.update([PositionController.saleableUpdateId]);
        await tester.pump();
        expect(find.text('Max: 2 sh'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('trade_alloc_25')));
        await tester.pump();
        expect(home.qtyTextEditField.text, '');
        await tester.tap(find.byKey(const ValueKey('trade_alloc_50')));
        await tester.pump();
        expect(home.qtyTextEditField.text, '1');
        expect(find.text('1 / 2 sh (50%)'), findsOneWidget);

        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(milliseconds: 50));
      },
    );

    testWidgets(
      'TradeClientCodeWidget renders Bal and Intra with uniform text style without overflow on 320px width',
      (tester) async {
        await initControllers();
        home.userBalanceData = UserBalance(
          amount: 12345678.90,
          intradayAmount: 2500000.00,
          canUsedIntradayAmount: true,
        );

        await tester.pumpWidget(
          GetMaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 320,
                child: const TradeClientCodeWidget(),
              ),
            ),
          ),
        );
        await tester.pump();

        final balText = tester.widget<Text>(
          find.byKey(const Key('trade_cash_balance')),
        );
        final intraText = tester.widget<Text>(
          find.byKey(const Key('trade_intraday_balance')),
        );
        expect(balText.data, '12,345,678.90');
        expect(intraText.data, '2,500,000.00');
        expect(balText.style?.fontSize, intraText.style?.fontSize);
        expect(balText.style?.fontWeight, intraText.style?.fontWeight);
        expect(balText.style?.color, intraText.style?.color);
        expect(find.text('Bal:'), findsOneWidget);
        expect(find.text('Intra:'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(milliseconds: 50));
      },
    );

    testWidgets(
      'TradeClientCodeWidget displays intraday balance & working open orders pill; Confirm shows impact card',
      (tester) async {
        await initControllers();
        home.userOrderList = [
          UserOrder(
            name: 'GP',
            side: 'BUY',
            orderStatus: 'NEW',
            leavesQty: 100,
            limit: 305.0,
          ),
        ];

        await tester.pumpWidget(
          GetMaterialApp(
            home: Scaffold(
              body: Column(
                children: [
                  const TradeClientCodeWidget(),
                  Expanded(
                    child: TradeConfirmOrders(
                      orderConfirm: OrderConfirmHolder(
                        marketData: home.marketData,
                        sideType: SideType2.SELL,
                        price: 320.0,
                        qty: '100',
                        orderType: 'Limit',
                        validity: 'Day',
                        type: 'Public',
                        minQty: '10',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();

        expect(find.byKey(const Key('trade_intraday_balance')), findsOneWidget);
        // Open orders strip is commented out on the Trade page for now.
        expect(find.byKey(const Key('trade_open_orders_pill')), findsNothing);
        expect(find.text('Type'), findsOneWidget);
        expect(find.text('Min Qty'), findsOneWidget);
        expect(
          find.byKey(const Key('trade_confirm_impact_card')),
          findsOneWidget,
        );
        expect(find.text('Est. Remaining Pos'), findsOneWidget);
        expect(find.text('Est. Realized P&L'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(milliseconds: 50));
      },
    );

    testWidgets(
      'dseAndCse: open orders strip filters by active exchange, updates on DSE<->CSE switch, and syncs portfolio scope on tap',
      (tester) async {
        await initControllers(mode: ExchangeMode.dseAndCse);
        final exchangeService = Get.find<ExchangeService>();
        exchangeService.select(StockExchange.dse, scope: ExchangeScope.quoteTrade);
        exchangeService.select(StockExchange.dse, scope: ExchangeScope.portfolio);

        home.userOrderList = [
          UserOrder(
            name: 'GP',
            side: 'BUY',
            orderStatus: 'NEW',
            leavesQty: 100,
            limit: 305.0,
            exchange: 'DSE',
          ),
          UserOrder(
            name: 'GP',
            side: 'SELL',
            orderStatus: 'NEW',
            leavesQty: 50,
            limit: 322.0,
            exchange: 'CSE',
          ),
        ];

        await tester.pumpWidget(
          ProviderScope(
            child: GetMaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Column(
                    children: [
                      const TradeClientCodeWidget(),
                      TradeOrderForm(homeCon: home, advancedOpen: advancedOpen),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        // On DSE: only DSE open order is shown.
        expect(
          find.textContaining('Open: BUY 100 @ 305.00', findRichText: true),
          findsOneWidget,
        );
        expect(find.textContaining('SELL 50', findRichText: true), findsNothing);

        // Switch Quote/Trade to CSE (with CSE orderBook & same CDBL ISIN):
        // open orders strip switches to CSE order, and ISIN-matched Pos (200) stays live.
        home.marketData = const MarketModel(
          orderBook: 9901,
          shortName: 'GP',
          isinCode: 'BD0172GP0004',
          last: 322.0,
          reference: 318.0,
        );
        home.tradPriceTextEditField.text = '322.00';
        exchangeService.select(StockExchange.cse, scope: ExchangeScope.quoteTrade);
        home.update(['selectedInstrument']);
        await tester.pump();

        expect(
          find.textContaining('Open: SELL 50 @ 322.00', findRichText: true),
          findsOneWidget,
        );
        expect(find.textContaining('BUY 100', findRichText: true), findsNothing);
        expect(find.byKey(TradeClientCodeWidget.saleableQtyKey), findsOneWidget);
        expect(
          tester
              .widget<Text>(find.byKey(TradeClientCodeWidget.saleableQtyKey))
              .data,
          '200',
        );

        // Tapping the pill on CSE syncs ExchangeScope.portfolio to CSE.
        await tester.tap(find.byKey(const Key('trade_open_orders_pill')));
        await tester.pump();
        expect(
          exchangeService.exchangeFor(ExchangeScope.portfolio),
          StockExchange.cse,
        );
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(milliseconds: 50));
      },
      // Open orders strip is commented out on the Trade page (kept for later).
      skip: true,
    );

    testWidgets(
      'cseOnly: TradeClientCodeWidget, % allocation, and Confirm work cleanly without Exchange row',
      (tester) async {
        await initControllers(mode: ExchangeMode.cseOnly);
        home.userOrderList = [
          UserOrder(
            name: 'GP',
            side: 'BUY',
            orderStatus: 'NEW',
            leavesQty: 40,
            limit: 319.0,
            exchange: 'CSE',
          ),
        ];

        await tester.pumpWidget(
          ProviderScope(
            child: GetMaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: Column(
                    children: [
                      const TradeClientCodeWidget(),
                      TradeOrderForm(homeCon: home, advancedOpen: advancedOpen),
                      SizedBox(
                        height: 600,
                        child: TradeConfirmOrders(
                          orderConfirm: OrderConfirmHolder(
                            marketData: home.marketData,
                            sideType: SideType2.BUY,
                            price: 320.0,
                            qty: '50',
                            orderType: 'Limit',
                            validity: 'Day',
                            type: 'Public',
                            exchange: 'CSE',
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();

        // Open orders strip is commented out on the Trade page for now.
        expect(find.textContaining('Open: BUY 40 @ 319.00'), findsNothing);
        expect(find.text('By Balance'), findsOneWidget);
        expect(find.text('Max: 200 sh'), findsOneWidget);
        // Single-exchange CSE-only hides the Exchange row on Confirm.
        expect(find.text('Exchange'), findsNothing);
        expect(find.text('Est. Remaining Cash'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('trade_alloc_50')));
        await tester.pump();
        expect(home.qtyTextEditField.text, '100');
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(milliseconds: 50));
      },
    );

    testWidgets(
      'changing stock item clears qty, disclosedQty, minQty, and totalAmount while keeping same-stock qty intact',
      (tester) async {
        await initControllers(mode: ExchangeMode.dseOnly);
        home.qtyTextEditField.text = '500';
        home.disclosedQtyTextEditField.text = '100';
        home.minQtyTextEditField.text = '10';
        home.totalAmount = 160000.0;

        // Selecting the SAME stock (orderBook 101) keeps entered qty intact.
        home.goBottomNabBarPage(1, 101, selectedMarket: home.marketData);
        await tester.pump();
        expect(home.qtyTextEditField.text, '500');

        // Switching to a DIFFERENT stock (orderBook 202) resets all qty fields & totalAmount.
        const brac = MarketModel(
          orderBook: 202,
          shortName: 'BRACBANK',
          isinCode: 'BD0112BRAC01',
          last: 50.0,
          reference: 49.0,
        );
        home.goBottomNabBarPage(1, 202, selectedMarket: brac);
        await tester.pump();
        expect(home.qtyTextEditField.text, isEmpty);
        expect(home.disclosedQtyTextEditField.text, isEmpty);
        expect(home.minQtyTextEditField.text, isEmpty);
        expect(home.totalAmount, 0.0);
        await tester.pump(const Duration(milliseconds: 50));
      },
    );

    testWidgets(
      'open orders strip shows full BUY & SELL counts and total remaining qty (3+ orders, CSE ID normalization, dedup) on 320px width',
      (tester) async {
        await initControllers(mode: ExchangeMode.dseOnly);
        home.marketData = const MarketModel(
          orderBook: 'CSE_101001462',
          shortName: 'GP',
          isinCode: 'BD0172GP0004',
          last: 320.0,
          reference: 315.0,
        );
        home.userOrder = UserOrderModel(
          data: [
            UserOrder(
              clientOrderId: 'CL-1',
              orderBookId: 101001462,
              name: 'GP',
              side: 'BUY',
              status: 'Working',
              orderStatus: 'NEW',
              sentQty: 100,
              leavesQty: 100,
            ),
            // Duplicate clientOrderId must not double-count.
            UserOrder(
              clientOrderId: 'CL-1',
              orderBookId: 101001462,
              name: 'GP',
              side: 'BUY',
              status: 'Working',
              orderStatus: 'NEW',
              sentQty: 100,
              leavesQty: 100,
            ),
            UserOrder(
              clientOrderId: 'CL-2',
              orderBookId: 101001462,
              name: 'GP',
              side: 'BUY',
              status: 'Working',
              orderStatus: 'PARTIALLY_FILLED',
              sentQty: 300,
              cumQty: 100,
              leavesQty: 200,
            ),
            UserOrder(
              clientOrderId: 'CL-3',
              orderBookId: 101001462,
              name: 'GP',
              side: 'SELL',
              status: 'Working',
              orderStatus: 'NEW',
              sentQty: 50,
              leavesQty: 50,
            ),
            // Filled order must be excluded.
            UserOrder(
              clientOrderId: 'CL-DONE',
              orderBookId: 101001462,
              name: 'GP',
              side: 'SELL',
              status: 'Done',
              orderStatus: 'FILLED',
              sentQty: 50,
              cumQty: 50,
              leavesQty: 0,
            ),
          ],
        );

        await tester.binding.setSurfaceSize(const Size(320, 600));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          const GetMaterialApp(
            home: Scaffold(body: TradeClientCodeWidget()),
          ),
        );
        await tester.pump();

        expect(find.text('3 Open'), findsOneWidget);
        expect(find.byKey(const Key('trade_open_buy_chip')), findsOneWidget);
        expect(find.text('BUY 2 (300)'), findsOneWidget);
        expect(find.byKey(const Key('trade_open_sell_chip')), findsOneWidget);
        expect(find.text('SELL 1 (50)'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(milliseconds: 50));
      },
      // Open orders strip is commented out on the Trade page (kept for later).
      skip: true,
    );

    testWidgets(
      'Market & Market At Best: Trade UI banner uses Best Ask/Bid and hides Limit-only % chips & position impact on 320px width',
      (tester) async {
        await initControllers(mode: ExchangeMode.dseOnly);
        home.marketData = const MarketModel(
          orderBook: 101,
          shortName: 'GP',
          isinCode: 'BD0172GP0004',
          last: 300.0,
          reference: 300.0,
          dh: 330.0,
          dl: 270.0,
        );
        home.sells = [MarketDepthModel(p: 301.5, q: 50)];
        home.buys = [MarketDepthModel(p: 299.5, q: 80)];
        home.userBalanceData = UserBalance(
          clientCode: 'C-100',
          amount: 33000.0,
        );
        home.tradPriceTextEditField.text = '250.00';
        home.qtyTextEditField.text = '10';

        await tester.binding.setSurfaceSize(const Size(320, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          ProviderScope(
            child: GetMaterialApp(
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
        await tester.pump();

        // 0. Default Limit shows % allocation chips and position impact strip.
        expect(find.byKey(const Key('trade_alloc_source_label')), findsOneWidget);
        expect(find.byKey(const ValueKey('trade_alloc_100')), findsOneWidget);
        expect(find.byKey(const Key('trade_buy_avg_preview')), findsOneWidget);

        // 1. Switch to Market (BUY): banner shows Best Ask 301.50, Limit-only helpers hidden.
        home.changeOrderType('Market');
        await tester.pump();
        expect(find.byKey(const Key('trade_auto_price_banner')), findsOneWidget);
        expect(find.text('Best Ask: ৳301.50'), findsOneWidget);
        expect(find.byKey(const Key('trade_alloc_source_label')), findsNothing);
        expect(find.byKey(const ValueKey('trade_alloc_100')), findsNothing);
        expect(find.byKey(const Key('trade_buy_avg_preview')), findsNothing);
        expect(find.byKey(const Key('trade_sell_pnl_preview')), findsNothing);

        // 2. Switch to Market At Best (BUY): banner shows Best Ask 301.50, Limit-only helpers hidden.
        home.changeOrderType('Market At Best');
        await tester.pump();
        expect(find.text('Best Ask: ৳301.50'), findsOneWidget);
        expect(
          find.textContaining('Matches 1st ask; unfilled rests as Limit'),
          findsOneWidget,
        );
        expect(find.byKey(const Key('trade_alloc_source_label')), findsNothing);
        expect(find.byKey(const Key('trade_buy_avg_preview')), findsNothing);

        // 3. Switch to SELL (Market): banner shows Best Bid 299.50, Limit-only helpers still hidden.
        home.setBuySellActive(SideType2.SELL);
        home.changeOrderType('Market');
        await tester.pump();
        expect(find.text('Best Bid: ৳299.50'), findsOneWidget);
        expect(find.byKey(const Key('trade_alloc_source_label')), findsNothing);
        expect(find.byKey(const Key('trade_sell_pnl_preview')), findsNothing);

        // 4. Switch back to Limit (SELL): % allocation chips & Sell P&L impact return cleanly.
        home.changeOrderType('Limit');
        await tester.pump();
        expect(find.byKey(const Key('trade_auto_price_banner')), findsNothing);
        expect(find.byKey(const Key('trade_alloc_source_label')), findsOneWidget);
        expect(find.byKey(const Key('trade_sell_pnl_preview')), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(milliseconds: 50));
      },
    );

    testWidgets(
      'Market TradeConfirmOrders displays Price 0 and Best Ask note cleanly on 320px width',
      (tester) async {
        await initControllers(mode: ExchangeMode.dseOnly);
        home.marketData = const MarketModel(
          orderBook: 101,
          shortName: 'GP',
          isinCode: 'BD0172GP0004',
          last: 300.0,
          reference: 300.0,
          dh: 330.0,
          dl: 270.0,
        );

        await tester.binding.setSurfaceSize(const Size(320, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          GetMaterialApp(
            home: TradeConfirmOrders(
              orderConfirm: OrderConfirmHolder(
                marketData: home.marketData,
                sideType: SideType2.BUY,
                orderType: 'Market',
                price: 301.5,
                qty: '100',
                validity: 'Day',
                type: 'Placed',
              ),
            ),
          ),
        );
        await tester.pump();
        expect(find.text('0'), findsWidgets);
        expect(find.text('Market'), findsOneWidget);
        expect(find.text('30150.00'), findsOneWidget);
        expect(
          find.byKey(const Key('trade_confirm_price_note')),
          findsOneWidget,
        );
        expect(
          find.textContaining('Best ask (৳301.50)'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        await tester.pump(const Duration(milliseconds: 50));
      },
    );
  });
}
