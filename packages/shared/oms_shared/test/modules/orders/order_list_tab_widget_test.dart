import 'package:broker_config/broker_config.dart'
    show ExchangeMode, StockExchange;
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/core/values/constants.dart';
import 'package:oms_shared/app/data/enums/app_enum.dart';
import 'package:oms_shared/app/data/models/response/user_order.dart';
import 'package:oms_shared/app/data/models/response/user_profile.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/global_widgets/confirm_dialog.dart';
import 'package:oms_shared/app/global_widgets/loaders/order_list_loader.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/orders/views/local_widgets/order_history_widget.dart';
import 'package:oms_shared/app/modules/orders/views/order_list_tab_widget.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/fake_storage.dart';
import '../../helpers/test_env.dart';

class _FakeHomeRepository implements HomeRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _SpyHomeController extends HomeController {
  _SpyHomeController(HomeRepository repo) : super(homeRepository: repo);

  int refreshCalls = 0;
  final List<ExchangeScope> statusScopes = <ExchangeScope>[];
  final List<ExchangeScope> duplicateScopes = <ExchangeScope>[];
  final List<ExchangeScope> cancelScopes = <ExchangeScope>[];

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  // ignore: must_call_super
  Future<void> onReady() async {}

  @override
  // ignore: must_call_super
  void onClose() {}

  @override
  void refreshUserOrderList() {
    refreshCalls++;
    isLoadingUserOrder = true;
    update([AppConstants.orderList]);
  }

  @override
  void orderStatusChangeConfirmSubmitted(
    ActionsType action,
    UserOrder order, {
    ExchangeScope scope = ExchangeScope.quoteTrade,
  }) {
    statusScopes.add(scope);
  }

  @override
  void orderDuplicateSubmitted(
    ActionsType action, {
    UserOrder? order,
    ExchangeScope scope = ExchangeScope.quoteTrade,
  }) {
    duplicateScopes.add(scope);
  }

  @override
  void orderCancelSubmitted(
    String action,
    UserOrder order, {
    ExchangeScope scope = ExchangeScope.quoteTrade,
  }) {
    cancelScopes.add(scope);
  }
}

UserOrder _sampleOrder({
  required int index,
  String? name,
  String? clientOrderId,
  String? exchange,
  String side = 'BUY',
  String status = 'Working',
  String orderStatus = 'NEW',
  String? transactTime,
}) {
  return UserOrder(
    orderId: 'ORD-$index',
    clientOrderId: clientOrderId ?? 'CL-$index',
    name: name ?? 'GP$index',
    side: side,
    ordType: 'LIMIT',
    sentQty: 100 + index,
    limit: 50.0 + index,
    remainingQty: 100 + index,
    leavesQty: 100 + index,
    cumQty: 0,
    status: status,
    orderStatus: orderStatus,
    execution: '0%',
    exchange: exchange ?? 'DSE',
    transactTime:
        transactTime ??
        '20261207-10:${(index % 60).toString().padLeft(2, '0')}:00',
  );
}

_SpyHomeController _registerControllers({
  ExchangeMode exchangeMode = ExchangeMode.dseOnly,
  List<UserOrder> orders = const [],
}) {
  initTestAppConfig(exchangeMode: exchangeMode);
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
  final home = Get.put<HomeController>(_SpyHomeController(repo));
  home.userInfo = UserProfile(
    id: 1,
    userDetail: UserDetail(investorCode: 'INV-9001'),
  );
  home.isLoadingUserOrder = false;
  home.userOrder = UserOrderModel(data: orders);
  return home as _SpyHomeController;
}

void main() {
  setUpAll(initTestStorage);

  setUp(() async {
    await clearTestStorage();
    initTestAppConfig();
  });

  tearDown(() {
    Get.reset();
    initTestAppConfig();
  });

  group('OrderListViewCache', () {
    test('memoizes result until source, filter, sort, or exchange changes', () {
      initTestAppConfig(exchangeMode: ExchangeMode.dseAndCse);
      final cache = OrderListViewCache();
      final orders = [
        _sampleOrder(
          index: 1,
          name: 'GP',
          exchange: 'DSE',
          transactTime: '20261207-10:01:00',
        ),
        _sampleOrder(
          index: 2,
          name: 'ROBI',
          exchange: 'CSE',
          transactTime: '20261207-10:02:00',
        ),
        _sampleOrder(
          index: 3,
          name: 'BRACBANK',
          exchange: 'DSE',
          transactTime: '20261207-10:03:00',
        ),
      ];
      StockExchange exchangeOf(UserOrder o) =>
          o.exchange == 'CSE' ? StockExchange.cse : StockExchange.dse;

      final first = cache.resolve(
        rawOrders: orders,
        selectedExchange: StockExchange.dse,
        selectedInstrument: 'All',
        isAsc: false,
        exchangeOfOrder: exchangeOf,
      );
      expect(first.map((e) => e.order.name), ['BRACBANK', 'GP']);

      // Identical inputs return the exact cached list instance.
      final second = cache.resolve(
        rawOrders: orders,
        selectedExchange: StockExchange.dse,
        selectedInstrument: 'All',
        isAsc: false,
        exchangeOfOrder: exchangeOf,
      );
      expect(identical(first, second), isTrue);

      // Flipping sort direction invalidates cache and reverses order.
      final asc = cache.resolve(
        rawOrders: orders,
        selectedExchange: StockExchange.dse,
        selectedInstrument: 'All',
        isAsc: true,
        exchangeOfOrder: exchangeOf,
      );
      expect(identical(first, asc), isFalse);
      expect(asc.map((e) => e.order.name), ['GP', 'BRACBANK']);

      // Switching exchange to CSE returns only CSE orders.
      final cse = cache.resolve(
        rawOrders: orders,
        selectedExchange: StockExchange.cse,
        selectedInstrument: 'All',
        isAsc: false,
        exchangeOfOrder: exchangeOf,
      );
      expect(cse.map((e) => e.order.name), ['ROBI']);
    });

    test('disambiguates duplicate clientOrderIds into unique rowKeys', () {
      final cache = OrderListViewCache();
      final orders = [
        _sampleOrder(index: 1, clientOrderId: 'DUP-1'),
        _sampleOrder(index: 2, clientOrderId: 'DUP-1'),
      ];

      final resolved = cache.resolve(
        rawOrders: orders,
        selectedExchange: StockExchange.dse,
        selectedInstrument: 'All',
        isAsc: true,
        exchangeOfOrder: (_) => StockExchange.dse,
      );

      expect(resolved.map((e) => e.rowKey).toSet().length, 2);
    });
  });

  group('OrderListTabWidget', () {
    for (final scale in [1.0, 1.6]) {
      testWidgets(
        'collapses Client Code while pinning sticky header on scroll at ${scale}x text scale',
        (tester) async {
          final orders = List.generate(
            25,
            (i) => _sampleOrder(index: i + 1, name: 'SYM${i + 1}'),
          );
          _registerControllers(orders: orders);

          await tester.binding.setSurfaceSize(const Size(390, 700));
          addTearDown(() => tester.binding.setSurfaceSize(null));

          await tester.pumpWidget(
            GetMaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(scale)),
                child: testLegacyMaterialBuilder(context, child),
              ),
              home: const Scaffold(body: OrderListTabWidget()),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.text('INV-9001'), findsOneWidget);
          expect(find.text('Total Orders: 25'), findsOneWidget);
          expect(find.text('Symbol'), findsOneWidget);

          // Scroll down past the collapsible client code section.
          await tester.drag(
            find.byType(CustomScrollView),
            const Offset(0, -450),
          );
          await tester.pumpAndSettle();

          // Client Code scrolled off-screen; sticky header remains visible.
          expect(find.text('INV-9001'), findsNothing);
          expect(find.text('Symbol'), findsOneWidget);
          expect(find.text('Total Orders: 25'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets(
      'sort toggle reverses order and scrolls to top; view toggle switches compact/expanded cleanly',
      (tester) async {
        final orders = List.generate(
          20,
          (i) => _sampleOrder(
            index: i + 1,
            name: 'STOCK_${(i + 1).toString().padLeft(2, '0')}',
          ),
        );
        final home = _registerControllers(orders: orders);

        await tester.binding.setSurfaceSize(const Size(400, 700));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          GetMaterialApp(
            builder: testLegacyMaterialBuilder,
            home: const Scaffold(body: OrderListTabWidget()),
          ),
        );
        await tester.pumpAndSettle();

        // Default is Asc -> STOCK_01 is first.
        expect(find.text('STOCK_01'), findsOneWidget);
        expect(find.text('Asc'), findsOneWidget);

        // Scroll down first, then tap Sort -> switches to Des & scrolls to top.
        await tester.drag(find.byType(CustomScrollView), const Offset(0, -500));
        await tester.pumpAndSettle();
        expect(find.text('INV-9001'), findsNothing);

        await tester.tap(find.text('Asc'));
        await tester.pumpAndSettle();

        expect(home.isAscendingOrderList, isFalse);
        expect(find.text('Des'), findsOneWidget);
        expect(find.text('STOCK_20'), findsOneWidget);
        expect(find.text('INV-9001'), findsOneWidget);

        // Toggle Expanded -> Compact 3-dot view without errors.
        await tester.tap(find.byIcon(Icons.splitscreen));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.menu_open), findsOneWidget);
        expect(find.byIcon(Icons.more_vert), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('pull-to-refresh calls refreshUserOrderList and shows loader', (
      tester,
    ) async {
      final home = _registerControllers(orders: [_sampleOrder(index: 1)]);

      await tester.binding.setSurfaceSize(const Size(400, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        GetMaterialApp(
          builder: testLegacyMaterialBuilder,
          home: const Scaffold(body: OrderListTabWidget()),
        ),
      );
      await tester.pumpAndSettle();

      await tester.fling(
        find.byType(CustomScrollView),
        const Offset(0, 400),
        1000,
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(seconds: 1));

      expect(home.refreshCalls, 1);
      expect(find.byType(OrderListLoader), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'expanded Status chip sends ExchangeScope.portfolio and does not double-pop underlying route',
      (tester) async {
        final home = _registerControllers(
          exchangeMode: ExchangeMode.dseAndCse,
          orders: [_sampleOrder(index: 1, name: 'GP', exchange: 'CSE')],
        );
        Get.find<ExchangeService>().select(
          StockExchange.cse,
          scope: ExchangeScope.portfolio,
        );

        await tester.binding.setSurfaceSize(const Size(400, 700));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          GetMaterialApp(
            builder: testLegacyMaterialBuilder,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => Get.to(
                      () => const Scaffold(
                        key: ValueKey('order_page'),
                        body: OrderListTabWidget(),
                      ),
                    ),
                    child: const Text('Open Orders'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Push a route so any accidental double-pop would pop 'order_page'.
        await tester.tap(find.text('Open Orders'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('order_page')), findsOneWidget);

        // Tap Status chip -> confirm dialog opens -> tap Yes.
        await tester.tap(find.text('Status').last);
        await tester.pumpAndSettle();
        expect(find.byType(ConfirmDialog), findsOneWidget);

        await tester.tap(find.text('Yes'));
        await tester.pumpAndSettle();

        expect(home.statusScopes, [ExchangeScope.portfolio]);
        expect(
          find.byKey(const ValueKey('order_page')),
          findsOneWidget,
          reason: 'ConfirmDialog must close itself without popping Order page',
        );

        // Tap Duplicate chip -> confirm -> must also stay on Order page.
        await tester.tap(find.text('Duplicate'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Yes'));
        await tester.pumpAndSettle();

        expect(home.duplicateScopes, [ExchangeScope.portfolio]);
        expect(find.byKey(const ValueKey('order_page')), findsOneWidget);
      },
    );

    testWidgets(
      'compact 3-dot menu Cancel & Order Status do not double-pop underlying route',
      (tester) async {
        final home = _registerControllers(
          orders: [_sampleOrder(index: 1, name: 'GP')],
        );

        await tester.binding.setSurfaceSize(const Size(400, 700));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          GetMaterialApp(
            builder: testLegacyMaterialBuilder,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => Get.to(
                      () => const Scaffold(
                        key: ValueKey('order_page'),
                        body: OrderListTabWidget(),
                      ),
                    ),
                    child: const Text('Open Orders'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Open Orders'));
        await tester.pumpAndSettle();

        // Switch to compact 3-dot view.
        await tester.tap(find.byIcon(Icons.splitscreen));
        await tester.pumpAndSettle();

        // Open 3-dot menu and select Cancel Order.
        await tester.tap(find.byIcon(Icons.more_vert).first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cancel Order'));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('order_page')), findsOneWidget);
        expect(find.text('Yes'), findsOneWidget);

        await tester.tap(find.text('Yes'));
        await tester.pumpAndSettle();

        expect(home.cancelScopes, [ExchangeScope.portfolio]);
        expect(
          find.byKey(const ValueKey('order_page')),
          findsOneWidget,
          reason: '3-dot Cancel must not pop the page underneath',
        );
      },
    );
  });
}
