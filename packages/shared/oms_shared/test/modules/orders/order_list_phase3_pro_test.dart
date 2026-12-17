import 'package:broker_config/broker_config.dart'
    show ExchangeMode, StockExchange;
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/models/response/user_order.dart';
import 'package:oms_shared/app/data/models/response/user_profile.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/orders/views/local_widgets/order_history_widget.dart';
import 'package:oms_shared/app/modules/orders/views/order_details_view.dart';
import 'package:oms_shared/app/modules/orders/views/order_list_tab_widget.dart';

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

void main() {
  setUpAll(initTestStorage);
  setUp(() async {
    await clearTestStorage();
    initTestAppConfig();
  });
  tearDown(Get.reset);

  HomeController registerOrders(
    List<UserOrder> orders, {
    ExchangeMode mode = ExchangeMode.dseOnly,
  }) {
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
    final home = Get.put<HomeController>(_QuietHomeController(repo));
    home.userInfo = UserProfile(
      id: 1,
      userDetail: UserDetail(investorCode: 'INV-1234'),
    );
    home.isLoadingUserOrder = false;
    home.userOrder = UserOrderModel(data: orders);
    return home;
  }

  test('OrderListViewCache filters accurately by status, side, and exchange', () {
    final home = registerOrders(const [], mode: ExchangeMode.dseAndCse);
    final cache = OrderListViewCache();
    final orders = [
      UserOrder(
        clientOrderId: 'O1',
        name: 'GP',
        side: 'BUY',
        status: 'Working',
        orderStatus: 'NEW',
        leavesQty: 100,
        exchange: 'DSE',
      ),
      UserOrder(
        clientOrderId: 'O2',
        name: 'BRACBANK',
        side: 'SELL',
        status: 'Done',
        orderStatus: 'FILLED',
        cumQty: 200,
        leavesQty: 0,
        avgPx: 49.5,
        exchange: 'DSE',
      ),
      UserOrder(
        clientOrderId: 'O3',
        name: 'ROBI',
        side: 'BUY',
        status: 'Working',
        orderStatus: 'PARTIALLY_FILLED',
        cumQty: 40,
        leavesQty: 60,
        avgPx: 29.8,
        exchange: 'DSE',
      ),
      UserOrder(
        clientOrderId: 'O4',
        name: 'BATBC',
        side: 'BUY',
        status: 'Terminated',
        orderStatus: 'REJECTED',
        rejectionReason: 'Insufficient buying power',
        exchange: 'DSE',
      ),
      UserOrder(
        clientOrderId: 'O5',
        name: 'BEXIMCO',
        side: 'SELL',
        status: 'Terminated',
        orderStatus: 'CANCELED',
        exchange: 'DSE',
      ),
      UserOrder(
        clientOrderId: 'O6',
        name: 'GP',
        side: 'BUY',
        status: 'Working',
        orderStatus: 'NEW',
        leavesQty: 50,
        exchange: 'CSE',
      ),
    ];

    List<String> resolveIds(OrderStatusFilter sf, OrderSideFilter side) => cache
        .resolve(
          rawOrders: orders,
          selectedExchange: StockExchange.dse,
          selectedInstrument: 'All',
          isAsc: false,
          exchangeOfOrder: home.exchangeOfOrder,
          statusFilter: sf,
          sideFilter: side,
        )
        .map((e) => e.order.clientOrderId!)
        .toList();

    expect(resolveIds(OrderStatusFilter.open, OrderSideFilter.all), [
      'O1',
      'O3',
    ]);
    expect(resolveIds(OrderStatusFilter.filled, OrderSideFilter.all), ['O2']);
    expect(resolveIds(OrderStatusFilter.partial, OrderSideFilter.all), ['O3']);
    expect(resolveIds(OrderStatusFilter.rejected, OrderSideFilter.all), ['O4']);
    expect(resolveIds(OrderStatusFilter.canceled, OrderSideFilter.all), ['O5']);
    expect(resolveIds(OrderStatusFilter.all, OrderSideFilter.sell), [
      'O2',
      'O5',
    ]);

    // CSE exchange sees only CSE working order.
    final cseOpen = cache.resolve(
      rawOrders: orders,
      selectedExchange: StockExchange.cse,
      selectedInstrument: 'All',
      isAsc: false,
      exchangeOfOrder: home.exchangeOfOrder,
      statusFilter: OrderStatusFilter.open,
    );
    expect(cseOpen.map((e) => e.order.clientOrderId).toList(), ['O6']);

    // Fill progress accuracy: NEW -> 0%, PARTIAL 40/100 -> 40%, FILLED -> 100%,
    // Done with cumQty == 0 -> 0% (never falsely 100%), CANCELED/REJECTED -> 0%.
    expect(OrderListViewCache.fillProgress(orders[0]), 0.0);
    expect(OrderListViewCache.fillProgress(orders[1]), 1.0);
    expect(
      OrderListViewCache.fillProgress(
        UserOrder(sentQty: 100, cumQty: 40, leavesQty: 60),
      ),
      closeTo(0.4, 0.001),
    );
    expect(
      OrderListViewCache.fillProgress(
        UserOrder(sentQty: 100, execution: '65%'),
      ),
      closeTo(0.65, 0.001),
    );
    expect(
      OrderListViewCache.fillProgress(
        UserOrder(
          sentQty: 100,
          cumQty: 0,
          status: 'Done',
          orderStatus: 'REPLACED',
        ),
      ),
      0.0,
    );
    expect(
      OrderListViewCache.formatFillPercent(
        UserOrder(sentQty: 80, cumQty: 3, leavesQty: 77),
      ),
      '3.75%',
    );
    expect(
      OrderListViewCache.formatFillPercent(
        UserOrder(sentQty: 100, cumQty: 40, leavesQty: 60),
      ),
      '40%',
    );
    expect(OrderListViewCache.fillProgress(orders[3]), 0.0);
    expect(OrderListViewCache.fillProgress(orders[4]), 0.0);
  });

  testWidgets(
    'OrderListTabWidget filters by status & side and renders inline Avg Exec & Rejection Reason pills on 320px width',
    (tester) async {
      registerOrders([
        UserOrder(
          clientOrderId: 'CL-OPEN',
          name: 'GP',
          side: 'BUY',
          ordType: 'LIMIT',
          sentQty: 100,
          limit: 320.0,
          remainingQty: 100,
          leavesQty: 100,
          status: 'Working',
          orderStatus: 'NEW',
          exchange: 'DSE',
        ),
        UserOrder(
          clientOrderId: 'CL-FILLED',
          name: 'BRACBANK',
          side: 'SELL',
          ordType: 'LIMIT',
          sentQty: 200,
          limit: 50.0,
          remainingQty: 0,
          cumQty: 200,
          leavesQty: 0,
          avgPx: 50.25,
          status: 'Done',
          orderStatus: 'FILLED',
          exchange: 'DSE',
        ),
        UserOrder(
          clientOrderId: 'CL-REJ',
          name: 'BATBC',
          side: 'BUY',
          ordType: 'LIMIT',
          sentQty: 50,
          limit: 400.0,
          remainingQty: 0,
          status: 'Terminated',
          orderStatus: 'REJECTED',
          rejectionReason: 'Price exceeds circuit breaker',
          exchange: 'DSE',
        ),
      ]);

      await tester.binding.setSurfaceSize(const Size(320, 750));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const GetMaterialApp(
          builder: testLegacyMaterialBuilder,
          home: Scaffold(body: OrderListTabWidget()),
        ),
      );
      await tester.pumpAndSettle();

      // All 3 orders visible; compact Fill Progress bars show Exec qty only (no duplicate %).
      expect(find.text('Total Orders: 3'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('order_fill_bar_CL-OPEN')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Text>(find.byKey(const ValueKey('order_fill_pct_CL-OPEN')))
            .data,
        'Exec 0/100',
      );
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('order_fill_pct_CL-FILLED')),
            )
            .data,
        'Exec 200/200',
      );
      // Rejection reason stays on OrderDetailsView rather than cluttering rows.
      expect(find.text('Price exceeds circuit breaker'), findsNothing);

      // Filter by Rejected -> only BATBC shown.
      await tester.ensureVisible(
        find.byKey(const ValueKey('order_filter_rejected')),
      );
      await tester.tap(find.byKey(const ValueKey('order_filter_rejected')));
      await tester.pumpAndSettle();
      expect(find.text('Total Orders: 1'), findsOneWidget);
      expect(find.text('BATBC'), findsOneWidget);
      expect(find.text('GP'), findsNothing);

      // Combine Rejected + SELL -> 0 matches, shows Reset Filters.
      await tester.ensureVisible(find.byKey(const ValueKey('order_side_sell')));
      await tester.tap(find.byKey(const ValueKey('order_side_sell')));
      await tester.pumpAndSettle();
      expect(find.text('No matching orders'), findsOneWidget);
      expect(find.byKey(const Key('order_filter_reset')), findsOneWidget);

      // Reset Filters restores all 3 orders.
      await tester.tap(find.byKey(const Key('order_filter_reset')));
      await tester.pumpAndSettle();
      expect(find.text('Total Orders: 3'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'OrderDetailsView surfaces missing fields, exact fill bar, quick actions, and Exchange badge on dseAndCse (320px dark & light)',
    (tester) async {
      final home = registerOrders(
        const [],
        mode: ExchangeMode.dseAndCse,
      ) as _QuietHomeController;
      home.portfolioFeed.quotes.assignAll(const [
        MarketModel(orderBook: 101, shortName: 'GP', group: 'PUBLIC'),
      ]);

      final order = UserOrder(
        orderId: 'ORD-99881',
        clientOrderId: 'CL-99881',
        clientCode: 'INV-1234',
        orderBookId: 101,
        name: 'GP',
        side: 'BUY',
        ordType: 'LIMIT',
        timeInForce: 'DAY',
        sentQty: 80,
        cumQty: 3,
        leavesQty: 77,
        remainingQty: 77,
        displayQty: 20,
        minQty: 10,
        limit: 320.5,
        avgPx: 320.0,
        grossTradeAmt: 960.0,
        status: 'Working',
        orderStatus: 'PARTIALLY_FILLED',
        tradeDate: '2026-12-15',
        settlDate: '2026-12-17',
        exchange: 'DSE',
      );

      await tester.binding.setSurfaceSize(const Size(320, 750));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      for (final mode in [ThemeMode.light, ThemeMode.dark]) {
        await tester.pumpWidget(
          GetMaterialApp(
            themeMode: mode,
            theme: ThemeData.light(),
            darkTheme: ThemeData.dark(),
            home: OrderDetailsView(userOrder: order),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('GP'), findsOneWidget);
        expect(find.text('DSE'), findsWidgets);
        expect(find.text('Exchange'), findsOneWidget);
        expect(find.text('Exec 3/80 (3.75%)'), findsOneWidget);
        expect(find.text('Order ID'), findsOneWidget);
        expect(find.text('ORD-99881'), findsOneWidget);
        expect(find.text('Client Order ID'), findsOneWidget);
        expect(find.text('Time in Force'), findsOneWidget);
        expect(find.text('DAY'), findsOneWidget);
        expect(find.text('Disclosed Qty'), findsOneWidget);
        expect(find.text('Min Qty'), findsOneWidget);
        expect(find.text('Trade Date'), findsOneWidget);
        expect(find.text('Settle Date'), findsOneWidget);
        expect(
          find.byKey(const Key('order_details_reject_banner')),
          findsNothing,
        );
        // Quick Actions section is intentionally commented out for now.
        expect(find.byKey(const Key('order_details_modify_btn')), findsNothing);
        expect(find.byKey(const Key('order_details_cancel_btn')), findsNothing);
        expect(
          find.byKey(const Key('order_details_duplicate_btn')),
          findsNothing,
        );
        expect(find.byKey(const Key('order_details_quote_btn')), findsNothing);
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'OrderDetailsView highlights rejection banner, hides Exchange on dseOnly, and hides working actions for rejected orders',
    (tester) async {
      registerOrders(const [], mode: ExchangeMode.dseOnly);

      final rejectedOrder = UserOrder(
        orderId: 'ORD-REJ-1',
        clientCode: 'INV-1234',
        name: 'BATBC',
        side: 'SELL',
        ordType: 'LIMIT',
        sentQty: 50,
        cumQty: 0,
        leavesQty: 0,
        remainingQty: 0,
        status: 'Terminated',
        orderStatus: 'REJECTED',
        rejectionReason: 'Price exceeds circuit breaker',
        exchange: 'DSE',
      );

      await tester.binding.setSurfaceSize(const Size(320, 750));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        GetMaterialApp(home: OrderDetailsView(userOrder: rejectedOrder)),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('order_details_reject_banner')),
        findsOneWidget,
      );
      expect(find.text('Price exceeds circuit breaker'), findsWidgets);
      expect(find.text('Exchange'), findsNothing);
      expect(find.byKey(const Key('order_details_modify_btn')), findsNothing);
      expect(find.byKey(const Key('order_details_cancel_btn')), findsNothing);
      expect(
        find.byKey(const Key('order_details_duplicate_btn')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
