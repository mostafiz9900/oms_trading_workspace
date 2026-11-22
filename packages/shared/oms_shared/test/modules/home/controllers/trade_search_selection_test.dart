import 'dart:convert';

import 'package:broker_config/broker_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/core/values/storage.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/cse_market_service.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/data/services/storage_service.dart';
import 'package:oms_shared/app/global_widgets/appbar_right_search_tap.dart';
import 'package:oms_shared/app/global_widgets/exchange/exchange_switcher.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/trade/views/trade_widget.dart';

import '../../../helpers/fake_socket.dart';
import '../../../helpers/fake_storage.dart';
import '../../../helpers/test_env.dart';

class _FakeHomeRepository implements HomeRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _cseUrl = 'wss://cse.test/market';
const _cseDepthUrl = 'wss://cse.test/marketdepth';
const _cseTsUrl = 'wss://cse.test/events';
const _dseDepthUrl = '${testSocketBaseUrl}depth';
const _dseTsUrl = '${testSocketBaseUrl}news-time-sales';

const _gp = MarketModel(
  orderBook: 101,
  shortName: 'GP',
  ticker: 'GP',
  isinCode: 'BD0001GP0001',
  group: 'PUBLIC',
  board: 'Main Board',
);
const _bex = MarketModel(
  orderBook: 202,
  shortName: 'BEXIMCO',
  ticker: 'BEXIMCO',
  isinCode: 'BD0002BX0002',
  group: 'PUBLIC',
  board: 'Main Board',
);
const _cseBatbcModel = MarketModel(
  orderBook: 8,
  shortName: 'BATBC',
  ticker: 'BATBC',
  isinCode: 'BD0003BT0003',
  group: 'PUBLIC',
  board: 'Main Board',
);

/// A CSE-only listing (GP is not on CSE here), so nothing is auto-selected
/// after the switch: only the user's pick can select it.
const _cseBatbc =
    '{"ob": 8, "sn": "BATBC", "t": "BATBC", "ic": "BD0003BT0003", '
    '"g": "PUBLIC", "b": "Main Board"}';

/// Trade has two searches: the app-bar icon opens the pick in Details; the
/// stock name searches and stays on Trade. Either way Details and Trade show
/// the same stock on the same exchange (DSE or CSE).
void main() {
  late List<FakeChannel> sockets;
  late HomeController home;
  late ExchangeService exchange;

  setUpAll(initTestStorage);
  setUp(() async {
    await clearTestStorage();
    sockets = [];
  });
  tearDown(Get.reset);

  List<FakeChannel> at(String url) =>
      sockets.where((s) => s.uri.toString() == url).toList();

  List<String> sentFeeds(FakeChannel socket) => socket.sent
      .map((m) => jsonDecode(m as String) as Map)
      .where((m) => m['tp'] != null)
      .map((m) => '${m['tp']}:${m['ob']}')
      .toList();

  List<Map> sentDepth(FakeChannel socket) =>
      socket.sent.map((m) => jsonDecode(m as String) as Map).toList();

  /// Running app, logged in, DSE, Details/Trade on GP, Trade tab open.
  Future<void> start(
    WidgetTester tester, {
    Widget? screen,
    bool selectStock = true,
  }) async {
    initTestAppConfig(
      exchangeMode: ExchangeMode.dseAndCse,
      extra: const {
        'OMS_CSE_SOCKET_MARKET_URL': _cseUrl,
        'OMS_CSE_SOCKET_MARKET_DEPTH_URL': _cseDepthUrl,
        'OMS_CSE_SOCKET_NEWS_TIME_SALES_URL': _cseTsUrl,
      },
    );
    final repo = _FakeHomeRepository();
    Get.put<HomeRepository>(repo);
    exchange = Get.put(ExchangeService());
    Get.put(MarketSocketService()).marketFeedList.assignAll([_gp, _bex]);
    Get.put(CompaniesController());
    Get.put(MarketIndexController(repo));
    Get.put(
      WebSocketService(
        connector: (uri) => (sockets..add(FakeChannel(uri))).last,
        onlineChanges: const Stream.empty(),
      ),
    );
    Get.put<CseMarketService>(CseMarketService());
    home = HomeController(homeRepository: repo);
    await tester.pumpWidget(
      // Trade's order-type dropdowns are still Riverpod widgets.
      ProviderScope(
        child: GetMaterialApp(
          home: Column(
            children: [
              GetBuilder<HomeController>(
                init: home,
                builder: (_) => const SizedBox.shrink(),
              ),
              if (screen != null) Expanded(child: screen),
            ],
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 1));
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
    });
    home.marketList.addAll([_gp, _bex]);
    home.marketListAll.addAll([_gp, _bex]);
    await StorageService.save(StorageConstants.selectedQuoteOrderBookDse, 101);
    if (selectStock) await home.markerInfo();
    for (final s in sockets) {
      s.open();
    }
    await tester.pump();
    await StorageService.save(StorageConstants.token, 'test-token');
    home.currentIndex = 5;
  }

  Future<void> finish(WidgetTester tester) async {
    Get.delete<HomeController>(force: true);
    Get.delete<WebSocketService>(force: true);
    await tester.pump(const Duration(seconds: 11));
  }

  /// What the stock-name tap on Trade does after the user picks [orderBook].
  Future<void> pickFromTradeName(WidgetTester tester, int orderBook) async {
    home.goBottomNabBarPage(5, orderBook);
    await tester.pump();
    await tester.pump();
  }

  // The market socket refresh empties the feed list for a moment; a pick in
  // that window must still switch Trade (it stayed on the old stock).
  testWidgets('feed list empty for a moment: Trade still gets the pick', (
    tester,
  ) async {
    await start(tester);
    var tradeRootBuilds = 0;
    home.addListenerId('trade_root', () => tradeRootBuilds++);
    home.marketList.clear(); // what _resetMarketState does on a refresh

    home.goBottomNabBarPage(5, 202, selectedMarket: _bex);
    await tester.pump();
    await tester.pump();

    expect(home.currentIndex, 5);
    expect(home.marketData.orderBook, 202);
    expect(home.marketData.shortName, 'BEXIMCO');
    expect(tradeRootBuilds, greaterThan(0), reason: 'Trade page redrawn');
    await finish(tester);
  });

  testWidgets('feed list empty for a moment: Details still gets the pick', (
    tester,
  ) async {
    await start(tester);
    home.currentIndex = 1;
    home.marketList.clear();

    home.goBottomNabBarPage(1, 202, selectedMarket: _bex);
    await tester.pump();
    await tester.pump();

    expect(home.marketData.orderBook, 202);
    await finish(tester);
  });

  testWidgets('DSE: name search stays on Trade, Details gets the new stock', (
    tester,
  ) async {
    await start(tester);
    final dseTs = at(_dseTsUrl).single..sent.clear();
    final dseDepth = at(_dseDepthUrl).single..sent.clear();

    await pickFromTradeName(tester, 202);

    expect(home.currentIndex, 5, reason: 'stays on Trade');
    expect(home.marketData.orderBook, 202);
    expect(home.marketData.shortName, 'BEXIMCO');
    expect(
      sentFeeds(dseTs),
      containsAll(['tsm:202', 'tsb:202', 'news_hist:202']),
      reason: 'Details time & sales, history and news follow the new stock',
    );
    expect(
      sentDepth(dseDepth),
      containsAll([
        allOf(containsPair('type', 'unsubscribe'), containsPair('ob', 101)),
        allOf(containsPair('type', 'subscribe'), containsPair('ob', 202)),
      ]),
    );
    expect(exchange.exchangeFor(ExchangeScope.quoteTrade), StockExchange.dse);
    await finish(tester);
  });

  testWidgets('CSE pick from Trade name: Trade and Details both on CSE', (
    tester,
  ) async {
    await start(tester);
    final dseTs = at(_dseTsUrl).single..sent.clear();

    // Search page set to CSE; picking a stock copies it to Details/Trade
    // (what SearchHelper.open does).
    exchange.select(StockExchange.cse, scope: ExchangeScope.search);
    exchange.select(StockExchange.cse, scope: ExchangeScope.quoteTrade);
    await tester.pump();
    final cseTs = at(_cseTsUrl).single..open();
    final cseDepth = at(_cseDepthUrl).single..open();
    await tester.pump();
    Get.find<CseMarketService>().onMessage(_cseBatbc);
    await tester.pump(CseMarketService.flushInterval);

    await pickFromTradeName(tester, 8);

    expect(home.currentIndex, 5, reason: 'stays on Trade');
    expect(home.marketData.orderBook, 8);
    expect(home.marketData.shortName, 'BATBC');
    expect(exchange.exchangeFor(ExchangeScope.quoteTrade), StockExchange.cse);
    expect(home.shownMarket, same(Get.find<CseMarketService>()));
    expect(
      sentFeeds(cseTs),
      containsAll(['tsm:8', 'tsb:8', 'news_hist:8']),
      reason: 'Details feeds on the CSE socket',
    );
    expect(
      sentDepth(cseDepth),
      contains(allOf(containsPair('type', 'subscribe'), containsPair('ob', 8))),
    );
    expect(
      sentFeeds(dseTs).where((f) => f.endsWith(':8')),
      isEmpty,
      reason: 'a CSE id is never sent to DSE',
    );
    await finish(tester);
  });

  testWidgets('watchlist tap selects its listing before quote feed flush', (
    tester,
  ) async {
    await start(tester);
    exchange.select(StockExchange.cse, scope: ExchangeScope.watchlist);

    home.goBottomNabBarPage(
      1,
      _cseBatbcModel.orderBook!,
      sourceScope: ExchangeScope.watchlist,
      selectedMarket: _cseBatbcModel,
    );
    await tester.pump();
    await tester.pump();

    expect(home.currentIndex, 1);
    expect(exchange.exchangeFor(ExchangeScope.quoteTrade), StockExchange.cse);
    expect(home.marketData.orderBook, 8);
    expect(home.marketData.shortName, 'BATBC');
    expect(
      await StorageService.read(StorageConstants.selectedQuoteOrderBookCse),
      8,
    );
    await finish(tester);
  });

  // Real order: the search page switches Details/Trade to its exchange and
  // the pick follows at once, with no frame in between.
  testWidgets('Trade on DSE, CSE stock from search: Trade shows it', (
    tester,
  ) async {
    await start(tester);
    exchange.select(StockExchange.cse, scope: ExchangeScope.search);
    await tester.pump();
    final cse = Get.find<CseMarketService>()..onMessage(_cseBatbc);
    await tester.pump(CseMarketService.flushInterval);
    final picked = cse.quotes.firstWhere((q) => q.orderBook == 8);
    var tradeRootBuilds = 0;
    home.addListenerId('trade_root', () => tradeRootBuilds++);

    // SearchHelper.open, then the stock-name handler, same turn:
    exchange.select(StockExchange.cse, scope: ExchangeScope.quoteTrade);
    home.goBottomNabBarPage(5, 8, selectedMarket: picked);
    for (var i = 0; i < 6; i++) {
      await tester.pump(CseMarketService.flushInterval);
    }

    expect(exchange.exchangeFor(ExchangeScope.quoteTrade), StockExchange.cse);
    expect(home.marketData.orderBook, 8, reason: 'Trade on the CSE pick');
    expect(home.marketData.shortName, 'BATBC');
    expect(tradeRootBuilds, greaterThan(0));
    await finish(tester);
  });

  // Trade's old stock (GP) is listed on CSE too: the exchange switch starts
  // re-selecting GP on CSE in the background. It must not win over the
  // stock the user just picked.
  testWidgets('switch re-selection never overrides the picked stock', (
    tester,
  ) async {
    await start(tester); // Trade on DSE GP (101)
    exchange.select(StockExchange.cse, scope: ExchangeScope.search);
    await tester.pump();
    final cse = Get.find<CseMarketService>()
      ..onMessage(
        '{"ob": 9, "sn": "GP", "t": "GP", "ic": "BD0001GP0001", '
        '"g": "PUBLIC", "b": "Main Board"}',
      )
      ..onMessage(_cseBatbc);
    await tester.pump(CseMarketService.flushInterval);
    final picked = cse.quotes.firstWhere((q) => q.orderBook == 8);

    exchange.select(StockExchange.cse, scope: ExchangeScope.quoteTrade);
    home.goBottomNabBarPage(5, 8, selectedMarket: picked);
    for (var i = 0; i < 6; i++) {
      await tester.pump(CseMarketService.flushInterval);
    }
    // A later CSE flush must not bring GP back either.
    cse.onMessage(_cseBatbc);
    await tester.pump(CseMarketService.flushInterval);
    await tester.pump();

    expect(home.marketData.orderBook, 8, reason: 'not GP (9) again');
    expect(home.marketData.shortName, 'BATBC');
    await finish(tester);
  });

  testWidgets('back to DSE from Trade: Details is back on DSE as well', (
    tester,
  ) async {
    await start(tester);
    exchange.select(StockExchange.cse, scope: ExchangeScope.quoteTrade);
    await tester.pump();
    exchange.select(StockExchange.dse, scope: ExchangeScope.quoteTrade);
    await tester.pump();

    expect(home.shownMarket.quotes, same(home.marketList));
    expect(home.marketData.orderBook, 101, reason: 'DSE stock again');
    await finish(tester);
  });

  testWidgets('Details search still opens the pick in Details', (tester) async {
    await start(tester);
    home.currentIndex = 1;
    final dseTs = at(_dseTsUrl).single..sent.clear();

    home.goBottomNabBarPage(1, 202);
    await tester.pump();
    await tester.pump();

    expect(home.currentIndex, 1);
    expect(home.marketData.orderBook, 202);
    expect(
      sentFeeds(dseTs),
      containsAll(['tsm:202', 'tsb:202', 'news_hist:202']),
    );
    await finish(tester);
  });

  testWidgets('Trade app bar: search icon opens Details, shared switch', (
    tester,
  ) async {
    // Empty Trade keeps the screen light; the app bar is the same.
    await start(tester, screen: const TradeWidget(), selectStock: false);
    await tester.pump();
    expect(home.marketData.orderBook, isNull);

    final search = tester.widget<AppbarRightSearchTapWidget>(
      find.byType(AppbarRightSearchTapWidget).first,
    );
    expect(search.targetIndex, 1, reason: 'icon pick opens Details');
    final switcher = tester.widget<ExchangeSwitcher>(
      find.byType(ExchangeSwitcher),
    );
    expect(switcher.scope, ExchangeScope.quoteTrade);
    await finish(tester);
  });
}
