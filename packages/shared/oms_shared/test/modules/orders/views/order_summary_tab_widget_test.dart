import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/models/response/order_summary_model.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/orders/controllers/order_summary_controller.dart';
import 'package:oms_shared/app/modules/orders/views/order_summary_tab_widget.dart';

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

/// No socket: the test sets the state the socket would.
class _StaticSummaryController extends OrderSummaryController {
  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  // ignore: must_call_super
  void onClose() {}

  @override
  void refreshData() => retries++;

  int retries = 0;
}

// The first UAT message (order_summary/BENTRDR001/all/, 2026-12-06).
OrderSummaryData _uatData() => OrderSummaryData(
  clientOrders: [
    ClientOrder(
      clientCode: '00040',
      symbol: 'GHCL',
      buyExecQty: 2,
      sellExecQty: 0,
      buyExecVal: 80.4,
      sellExecVal: 0,
      buyAvgPx: 40.2,
      sellAvgPx: 0,
      netExecVal: -80.4,
    ),
    ClientOrder(
      clientCode: '00007',
      symbol: 'GHCL',
      buyExecQty: 0,
      sellExecQty: 2,
      buyExecVal: 0,
      sellExecVal: 80.4,
      buyAvgPx: 0,
      sellAvgPx: 40.2,
      netExecVal: 80.4,
    ),
  ],
  summary: [
    Summary(side: 'SELL', orders: 1, quantity: 2, execVal: 80.4, filled: 10),
    Summary(
      side: 'TOTAL',
      orders: 2,
      quantity: 4,
      execVal: 160.8,
      filled: 18.18,
    ),
    Summary(side: 'BUY', orders: 1, quantity: 2, execVal: 80.4, filled: 100),
  ],
);

void main() {
  late _StaticSummaryController con;

  setUpAll(() async {
    await initTestStorage();
    initTestAppConfig();
  });

  setUp(() async {
    await clearTestStorage();
    final repo = _FakeHomeRepository();
    Get.put<HomeRepository>(repo);
    Get.put(
      WebSocketService(
        connector: (uri) => FakeChannel(uri),
        onlineChanges: const Stream.empty(),
      ),
    );
    Get.put(MarketSocketService());
    Get.put(CompaniesController());
    Get.put(MarketIndexController(repo));
    Get.put<HomeController>(_QuietHomeController(repo));
    con = Get.put<OrderSummaryController>(
      _StaticSummaryController(),
    ) as _StaticSummaryController;
  });

  tearDown(Get.reset);

  Future<void> pump(
    WidgetTester tester, {
    double width = 390,
    ThemeMode mode = ThemeMode.light,
  }) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      GetMaterialApp(
        theme: ThemeData.light(),
        darkTheme: ThemeData.dark(),
        themeMode: mode,
        home: const Scaffold(body: OrderSummaryTabWidget()),
      ),
    );
    await tester.pump();
  }

  void showData([OrderSummaryData? data]) {
    con
      ..orderSummaryData = data ?? _uatData()
      ..isLoading = false
      ..hasError = false
      ..update();
  }

  /// Disposes the page and lets its short timers run out.
  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('UAT data: totals, buy / sell and every client row', (
    tester,
  ) async {
    await pump(tester);
    showData();
    await tester.pump();

    expect(find.text("Today's executed value"), findsOneWidget);
    expect(find.text('160.80'), findsOneWidget, reason: 'TOTAL exec value');
    expect(find.text('18.18%'), findsOneWidget, reason: 'TOTAL filled');
    expect(find.text('Filled 100%'), findsOneWidget, reason: 'BUY filled');
    expect(find.text('Filled 10%'), findsOneWidget, reason: 'SELL filled');
    expect(find.text('Live'), findsOneWidget);
    expect(find.text('00007'), findsOneWidget);
    expect(find.text('00040'), findsOneWidget);
    expect(find.text('+80.40'), findsOneWidget, reason: 'net cash in (sell)');
    expect(find.text('-80.40'), findsOneWidget, reason: 'net cash out (buy)');
    expect(find.text('2 @ 40.20'), findsNWidgets(2));
    expect(find.text('Executions by client'), findsOneWidget);
    expect(find.text('2 clients'), findsOneWidget);
    expect(find.text('Download PDF'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await finish(tester);
  });

  testWidgets('one client (investor): by stock, client code once', (
    tester,
  ) async {
    await pump(tester);
    final uat = _uatData();
    final data = OrderSummaryData(
      summary: uat.summary,
      clientOrders: [
        uat.clientOrders![1],
        ClientOrder(
          clientCode: '00007',
          symbol: 'BEXIMCO',
          buyExecQty: 10,
          sellExecQty: 0,
          buyExecVal: 1149,
          sellExecVal: 0,
          buyAvgPx: 114.9,
          sellAvgPx: 0,
          netExecVal: -1149,
        ),
      ],
    );
    showData(data);
    await tester.pump();

    expect(find.text('Executions by stock'), findsOneWidget);
    expect(find.text('Executions by client'), findsNothing);
    expect(find.text('Client code 00007'), findsOneWidget);
    expect(find.text('00007'), findsNothing, reason: 'no chip on each row');
    expect(find.text('BEXIMCO'), findsOneWidget);
    expect(find.text('Download PDF'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await finish(tester);
  });

  testWidgets('Download PDF asks: save to device or share', (tester) async {
    await pump(tester);
    showData();
    await tester.pump();

    await tester.tap(find.text('Download PDF'));
    await tester.pumpAndSettle();
    expect(find.text('Save to device'), findsOneWidget);
    expect(find.text('Share'), findsOneWidget);

    // Dismissed: nothing built, button ready again.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('Save to device'), findsNothing);
    expect(find.text('Download PDF'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('fits a 320 px phone in dark mode without overflow', (
    tester,
  ) async {
    await pump(tester, width: 320, mode: ThemeMode.dark);
    showData();
    await tester.pump();
    expect(tester.takeException(), isNull);
    await finish(tester);
  });

  testWidgets('loading first, then an error with Retry', (tester) async {
    await pump(tester);
    expect(find.text('Retry'), findsNothing);

    con
      ..isLoading = false
      ..hasError = true
      ..errorMessage = 'Failed to connect to the live server.'
      ..update();
    await tester.pump();

    expect(find.text('Failed to connect to the live server.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    expect(con.retries, 1);
    await finish(tester);
  });

  testWidgets('connection lost with data: data kept, badge says so', (
    tester,
  ) async {
    await pump(tester);
    showData();
    con
      ..hasError = true
      ..update();
    await tester.pump();

    expect(find.text('Reconnecting'), findsOneWidget);
    expect(find.text('00007'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('no executions: empty state', (tester) async {
    await pump(tester);
    showData(OrderSummaryData(clientOrders: [], summary: []));
    await tester.pump();

    expect(find.text('No executions today'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('search, sort toggle, and tap row navigates to stock details', (
    tester,
  ) async {
    await pump(tester);
    final home = Get.find<HomeController>();
    home.marketList.assignAll([
      const MarketModel(
        orderBook: 505,
        shortName: 'BEXIMCO',
        group: 'PUBLIC',
        last: 115.0,
      ),
    ]);
    final uat = _uatData();
    showData(
      OrderSummaryData(
        summary: uat.summary,
        clientOrders: [
          uat.clientOrders![1],
          ClientOrder(
            clientCode: '00007',
            symbol: 'BEXIMCO',
            buyExecQty: 10,
            sellExecQty: 0,
            buyExecVal: 1149,
            sellExecVal: 0,
            buyAvgPx: 114.9,
            sellAvgPx: 0,
            netExecVal: -1149,
          ),
        ],
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('order_summary_search_field')), findsOneWidget);
    expect(find.byKey(const Key('order_summary_sort_toggle')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('order_summary_search_field')),
      'bex',
    );
    await tester.pump();
    expect(find.text('BEXIMCO'), findsOneWidget);
    expect(find.text('00001'), findsNothing);

    await tester.tap(find.byKey(const Key('order_summary_sort_toggle')));
    await tester.pump();
    expect(find.text('Value'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const ValueKey('order_summary_row_BEXIMCO')),
    );
    await tester.tap(find.byKey(const ValueKey('order_summary_row_BEXIMCO')));
    await tester.pump();
    expect(home.currentIndex, 1);
    expect(home.marketData.shortName, 'BEXIMCO');

    await finish(tester);
  });
}
