import 'dart:async';
import 'dart:convert';

import 'package:broker_config/broker_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/data/models/response/market_depth_model.dart';
import 'package:oms_shared/app/core/values/storage.dart';
import 'package:oms_shared/app/data/enums/app_enum.dart';
import 'package:oms_shared/app/data/models/order_confirm_holder.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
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

import '../../helpers/fake_socket.dart';
import '../../helpers/fake_storage.dart';
import '../../helpers/test_env.dart';

class _FakeHomeRepository implements HomeRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUpAll(initTestStorage);

  setUp(() async {
    await clearTestStorage();
    setTestNetwork('wifi');
    initTestAppConfig(
      exchangeMode: ExchangeMode.dseAndCse,
      extra: const {
        'OMS_CSE_SOCKET_MARKET_URL': 'wss://cse.test/market',
        'OMS_CSE_SOCKET_MARKET_DEPTH_URL': 'wss://cse.test/depth',
        'OMS_CSE_SOCKET_NEWS_TIME_SALES_URL': 'wss://cse.test/events',
      },
    );
  });

  tearDown(() {
    Get.reset();
    initTestAppConfig();
  });

  group('Trading-hours P0+P1 hardening', () {
    testWidgets(
      'WebSocketService urlBuilder picks up rotated JWT on reconnect & reconnectAuthenticatedSockets',
      (tester) async {
        final opened = <FakeChannel>[];
        var currentToken = 'token-v1';
        final service = Get.put(
          WebSocketService(
            connector: (uri) {
              final ch = FakeChannel(uri);
              opened.add(ch);
              return ch;
            },
            onlineChanges: const Stream.empty(),
          ),
        );

        unawaited(
          service.connect(
            socketId: 'order_confirm',
            url: 'wss://api.test/order/1/?token=$currentToken',
            urlBuilder: () async =>
                'wss://api.test/order/1/?token=$currentToken',
            onMessage: (_) {},
          ),
        );
        await tester.pump();
        opened.last.open();
        await tester.pump();

        expect(opened.length, 1);
        expect(opened.last.uri.queryParameters['token'], 'token-v1');

        // Rotate token and trigger reconnectAuthenticatedSockets (as TokenController does).
        currentToken = 'token-v2';
        service.reconnectAuthenticatedSockets();
        await tester.pump();
        opened.last.open();
        await tester.pump();

        expect(opened.length, 2);
        expect(opened.last.uri.queryParameters['token'], 'token-v2');
      },
    );

    testWidgets(
      'WebSocketService force-reconnects active sockets after >= 15s iOS background pause',
      (tester) async {
        final opened = <FakeChannel>[];
        var clockNow = DateTime(2026, 12, 7, 10, 30, 0);
        final service = Get.put(
          WebSocketService(
            connector: (uri) {
              final ch = FakeChannel(uri);
              opened.add(ch);
              return ch;
            },
            onlineChanges: const Stream.empty(),
            now: () => clockNow,
          ),
        );

        unawaited(
          service.connect(
            socketId: 'market',
            url: 'wss://api.test/market',
            onMessage: (_) {},
          ),
        );
        await tester.pump();
        opened.last.open();
        await tester.pump();
        expect(opened.length, 1);
        expect(service.isConnected('market'), isTrue);

        // Short pause (5s): active healthy socket should NOT be torn down.
        service.didChangeAppLifecycleState(AppLifecycleState.paused);
        clockNow = clockNow.add(const Duration(seconds: 5));
        service.didChangeAppLifecycleState(AppLifecycleState.resumed);
        await tester.pump();
        expect(opened.length, 1);

        // Simulate a 20s background pause where iOS did not fire onDone.
        service.didChangeAppLifecycleState(AppLifecycleState.paused);
        clockNow = clockNow.add(const Duration(seconds: 20));
        service.didChangeAppLifecycleState(AppLifecycleState.resumed);
        await tester.pump();

        expect(
          opened.length,
          2,
          reason:
              'active socket must be refreshed after >= 15s background pause',
        );
      },
    );

    testWidgets(
      'live DSE and CSE ticks update home.marketData and notify trade_ticker_data',
      (tester) async {
        final sockets = <FakeChannel>[];
        final repo = _FakeHomeRepository();
        Get.put<HomeRepository>(repo);
        final exchange = Get.put(ExchangeService());
        Get.put(MarketSocketService());
        Get.put(CompaniesController());
        Get.put(MarketIndexController(repo));
        Get.put(
          WebSocketService(
            connector: (uri) {
              final ch = FakeChannel(uri);
              sockets.add(ch);
              return ch;
            },
            onlineChanges: const Stream.empty(),
          ),
        );
        final cse = Get.put(CseMarketService());

        await tester.pumpWidget(const GetMaterialApp(home: Scaffold()));
        final home = Get.put<HomeController>(
          HomeController(homeRepository: repo),
        );
        await tester.pump();

        var tickerRedraws = 0;
        final disposeListener = home.addListenerId(
          'trade_ticker_data',
          () => tickerRedraws++,
        );
        addTearDown(disposeListener);

        // 1. DSE live tick updates selected home.marketData.
        home.marketData = const MarketModel(
          orderBook: 101,
          shortName: 'GP',
          last: 250,
          group: 'PUBLIC',
        );
        final dseMarket = sockets.firstWhere(
          (s) => s.uri.toString().endsWith('/market'),
        );
        dseMarket.open();
        await tester.pump();

        dseMarket.serverSends(
          '{"ob": 101, "sn": "GP", "g": "PUBLIC", "lp": 262.5, "v": 12000}',
        );
        await tester.pump(const Duration(milliseconds: 600));

        expect(home.marketData.last, 262.5);
        expect(home.marketData.volume, 12000);
        expect(tickerRedraws, greaterThan(0));

        // 2. Market tab stays on DSE, Quote/Trade switches to CSE -> CSE tick
        // still updates home.marketData and trade_ticker_data!
        exchange.select(StockExchange.cse, scope: ExchangeScope.quoteTrade);
        await tester.pump();
        home.marketData = const MarketModel(
          orderBook: 7,
          shortName: 'GP',
          last: 250,
          group: 'PUBLIC',
        );
        final beforeCseRedraws = tickerRedraws;

        cse.onMessage(
          '{"ob": 7, "sn": "GP", "g": "PUBLIC", "lp": 271.0, "v": 9000}',
        );
        await tester.pump(CseMarketService.flushInterval);

        expect(home.marketData.last, 271.0);
        expect(tickerRedraws, greaterThan(beforeCseRedraws));

        Get.delete<CseMarketService>(force: true);
        Get.delete<HomeController>(force: true);
        Get.delete<WebSocketService>(force: true);
        await tester.pump(const Duration(seconds: 6));
      },
    );

    testWidgets(
      'Market BUY order sends the best buy price shown on the confirm screen',
      (tester) async {
        final sockets = <FakeChannel>[];
        final repo = _FakeHomeRepository();
        Get.put<HomeRepository>(repo);
        Get.put(ExchangeService());
        Get.put(MarketSocketService());
        Get.put(CompaniesController());
        Get.put(MarketIndexController(repo));
        Get.put(
          WebSocketService(
            connector: (uri) {
              final ch = FakeChannel(uri);
              sockets.add(ch);
              if (uri.path.contains('/order/')) {
                Future.microtask(ch.open);
              }
              return ch;
            },
            onlineChanges: const Stream.empty(),
          ),
        );

        await tester.pumpWidget(const GetMaterialApp(home: Scaffold()));
        final home = Get.put<HomeController>(
          HomeController(homeRepository: repo),
        );
        await tester.pump();

        // Save token after onReady so TokenController doesn't clear it as invalid.
        await StorageService.save(StorageConstants.token, 'jwt-test');

        home.userInfo = UserProfile(
          id: 9,
          userDetail: UserDetail(
            investorCode: 'INV1',
            boId: '123456',
            traderCode: 'TR1',
          ),
        );
        const gp = MarketModel(
          orderBook: 101,
          shortName: 'GP',
          ticker: 'GP',
          isinCode: 'BD0001GP0001',
          board: 'Main Board',
          group: 'PUBLIC',
          reference: 255.5,
          last: 260.0,
        );
        home.marketData = gp;
        // The depth moved after Buy was tapped (best buy then: 256.2).
        home.sells = [MarketDepthModel(p: 258.0, q: 10)];

        home.orderConfirmSubmitted(
          SideType2.BUY,
          ActionsType.ORDER,
          confirmData: OrderConfirmHolder(
            marketData: gp,
            sideType: SideType2.BUY,
            qty: '10',
            price: 256.2, // best buy price when Buy was tapped
            orderType: 'Market',
            exchange: 'DSE',
            session: 'CONTINUOUS',
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 200));

        final orderSock = sockets.firstWhere(
          (s) => s.uri.path.contains('/order/'),
        );
        expect(orderSock.sent, hasLength(1));
        final payload = jsonDecode(orderSock.sent.single as String) as Map;
        expect(
          payload['price'],
          256.2,
          reason: 'the price on the confirm screen is sent',
        );

        Get.delete<HomeController>(force: true);
        Get.delete<WebSocketService>(force: true);
        await tester.pump(const Duration(seconds: 6));
      },
    );

    testWidgets(
      'refreshUserOrderList clears loading spinner after 12s timeout if socket does not reply',
      (tester) async {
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

        await tester.pumpWidget(const GetMaterialApp(home: Scaffold()));
        final home = Get.put<HomeController>(
          HomeController(homeRepository: repo),
        );
        await tester.pump();

        home.refreshUserOrderList();
        expect(home.isLoadingUserOrder, isTrue);

        await tester.pump(const Duration(seconds: 12));
        expect(home.isLoadingUserOrder, isFalse);

        Get.delete<HomeController>(force: true);
        Get.delete<WebSocketService>(force: true);
        await tester.pump(const Duration(seconds: 6));
      },
    );
  });
}
