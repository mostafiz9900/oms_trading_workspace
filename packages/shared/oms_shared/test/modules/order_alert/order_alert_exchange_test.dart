import 'package:broker_config/broker_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/data/models/market_identifier.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/models/response/order_alert_model.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/cse_market_service.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/order_alert/views/order_alert_view.dart';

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

  @override
  // ignore: must_call_super
  void loadComanyDividentEPS(String shortName) {}
}

/// Records where an alert tap wants to go instead of going there.
class _RecordingHomeController extends _QuietHomeController {
  _RecordingHomeController(super.repo);

  final opened = <({MarketIdentifier orderBook, StockExchange? exchange})>[];

  @override
  void goBottomNabBarPage(
    int index,
    MarketIdentifier orderBookId, {
    ExchangeScope sourceScope = ExchangeScope.quoteTrade,
    MarketModel? selectedMarket,
    StockExchange? targetExchange,
  }) {
    opened.add((orderBook: orderBookId, exchange: targetExchange));
  }
}

const _dseGp = MarketModel(orderBook: 101, shortName: 'GP', reference: 300);
const _cseGp = MarketModel(
  orderBook: 'CSE_101001288',
  shortName: 'GP',
  reference: 300,
);
const _cseOnlyStock = MarketModel(
  orderBook: 'CSE_101009999',
  shortName: 'CSEONLY',
  reference: 40,
);

/// Opening a stock from an order alert must land Quote / Trade on the
/// stock's own exchange, so the next order goes to the right exchange
/// (DSE + CSE house: the two exchanges have separate selections per page).
void main() {
  setUpAll(initTestStorage);
  setUp(clearTestStorage);
  tearDown(() {
    Get.reset();
    initTestAppConfig();
  });

  T setup<T extends HomeController>(
    ExchangeMode mode,
    T Function(HomeRepository repo) create, {
    StockExchange? quoteTrade,
    StockExchange? market,
  }) {
    initTestAppConfig(exchangeMode: mode);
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
    final exchange = Get.put(ExchangeService());
    if (quoteTrade != null) exchange.select(quoteTrade);
    if (market != null) exchange.select(market, scope: ExchangeScope.market);
    if (mode == ExchangeMode.dseAndCse) {
      Get.put<CseMarketService>(CseMarketService()).quotes
          .assignAll(const [_cseGp, _cseOnlyStock]);
    }
    final home = create(repo);
    Get.put<HomeController>(home);
    home.marketList.assignAll(const [_dseGp]);
    return home;
  }

  /// Opens the alerts page on top of a home page, then taps [symbol]'s alert.
  Future<void> tapAlert(WidgetTester tester, String symbol) async {
    await tester.pumpWidget(GetMaterialApp(home: Scaffold(body: Text('home'))));
    Get.find<HomeController>().orderAlertsList.add(
      OrderAlertModel(
        side: 'BUY',
        qty: 10,
        symbol: symbol,
        clientId: 'C1',
        status: 'FILLED',
        execType: 'FILLED',
        transactTime: '2026-12-15T10:15:30',
      ),
    );
    Get.to<void>(() => const OrderAlertView());
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('BUY 10 @$symbol'));
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget, reason: 'alerts page closed');
  }

  group('alert tap picks the stock\'s own exchange', () {
    testWidgets('dseAndCse, Trade on CSE: a DSE stock opens on DSE', (
      tester,
    ) async {
      final home = setup(
        ExchangeMode.dseAndCse,
        _RecordingHomeController.new,
        quoteTrade: StockExchange.cse,
        market: StockExchange.cse,
      );
      await tapAlert(tester, 'GP');
      expect(home.opened, hasLength(1));
      expect(home.opened.single.orderBook, 101);
      expect(home.opened.single.exchange, StockExchange.dse);
    });

    testWidgets('dseAndCse, Trade on DSE: a CSE-only stock opens on CSE', (
      tester,
    ) async {
      final home = setup(
        ExchangeMode.dseAndCse,
        _RecordingHomeController.new,
        quoteTrade: StockExchange.dse,
      );
      await tapAlert(tester, 'CSEONLY');
      expect(home.opened.single.orderBook, 'CSE_101009999');
      expect(home.opened.single.exchange, StockExchange.cse);
    });

    testWidgets('dseOnly: no exchange forced (the only one is used)', (
      tester,
    ) async {
      final home = setup(ExchangeMode.dseOnly, _RecordingHomeController.new);
      await tapAlert(tester, 'GP');
      expect(home.opened.single.orderBook, 101);
      expect(home.opened.single.exchange, isNull);
    });

    testWidgets('unknown symbol: stays on the alerts page', (tester) async {
      final home = setup(ExchangeMode.dseAndCse, _RecordingHomeController.new);
      await tester.pumpWidget(
        GetMaterialApp(home: Scaffold(body: Text('home'))),
      );
      home.orderAlertsList.add(
        OrderAlertModel(side: 'BUY', qty: 10, symbol: 'NOPE', status: 'NEW'),
      );
      Get.to<void>(() => const OrderAlertView());
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('BUY 10 @NOPE'));
      await tester.pumpAndSettle();
      expect(home.opened, isEmpty);
      expect(find.byType(OrderAlertView), findsOneWidget);
    });
  });

  group('goBottomNabBarPage(targetExchange:) switches Quote / Trade', () {
    Future<void> open(
      WidgetTester tester,
      HomeController home,
      MarketModel market,
      StockExchange exchange,
    ) async {
      await tester.pumpWidget(const GetMaterialApp(home: SizedBox()));
      home.goBottomNabBarPage(
        1,
        market.orderBook!,
        selectedMarket: market,
        targetExchange: exchange,
      );
      await tester.pump(const Duration(milliseconds: 100));
    }

    Future<void> finish(WidgetTester tester) async {
      Get.delete<WebSocketService>(force: true);
      await tester.pump(const Duration(seconds: 6));
    }

    testWidgets('Trade on DSE + CSE stock → orders go to CSE', (tester) async {
      final home = setup(
        ExchangeMode.dseAndCse,
        _QuietHomeController.new,
        quoteTrade: StockExchange.dse,
      );
      await open(tester, home, _cseGp, StockExchange.cse);
      expect(ExchangeService.current, StockExchange.cse);
      expect(home.orderExchange, 'CSE');
      expect(home.marketData.orderBook, 'CSE_101001288');
      await finish(tester);
    });

    testWidgets('Trade on CSE + DSE stock → orders go to DSE', (tester) async {
      final home = setup(
        ExchangeMode.dseAndCse,
        _QuietHomeController.new,
        quoteTrade: StockExchange.cse,
      );
      await open(tester, home, _dseGp, StockExchange.dse);
      expect(ExchangeService.current, StockExchange.dse);
      expect(home.orderExchange, 'DSE');
      expect(home.marketData.orderBook, 101);
      await finish(tester);
    });

    testWidgets('other pages keep their own exchange choice', (tester) async {
      final home = setup(
        ExchangeMode.dseAndCse,
        _QuietHomeController.new,
        quoteTrade: StockExchange.dse,
        market: StockExchange.dse,
      );
      await open(tester, home, _cseGp, StockExchange.cse);
      expect(
        ExchangeService.currentFor(ExchangeScope.market),
        StockExchange.dse,
      );
      await finish(tester);
    });
  });
}
