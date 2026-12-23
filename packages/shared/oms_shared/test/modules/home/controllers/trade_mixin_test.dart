import 'dart:convert';

import 'package:broker_config/broker_config.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:oms_shared/app/data/models/response/market_depth_model.dart';
import 'package:oms_shared/app/routes/app_routes.dart';
import 'package:oms_shared/app/core/values/storage.dart';
import 'package:oms_shared/app/data/enums/app_enum.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/models/response/user_order.dart';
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

import '../../../helpers/fake_socket.dart';
import '../../../helpers/fake_storage.dart';
import '../../../helpers/test_env.dart';

class _FakeHomeRepository implements HomeRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late List<FakeChannel> sockets;
  late HomeController home;

  setUpAll(() async {
    await initTestStorage();
    initTestAppConfig();
  });

  setUp(() async {
    await clearTestStorage();
    await StorageService.save(StorageConstants.token, 'access-token');
    setTestNetwork('wifi');
    sockets = [];
  });

  tearDown(Get.reset);

  /// Builds HomeController the way HomeBinding does, without onInit (which
  /// would open every market socket), plus a signed-in user and a stock.
  Future<void> startApp(WidgetTester tester, {bool homeRoute = false}) async {
    await tester.pumpWidget(
      homeRoute
          // The real Home route, so navigation after an order can be checked.
          ? GetMaterialApp(
              initialRoute: Routes.HOME,
              getPages: [
                GetPage(
                  name: Routes.HOME,
                  page: () => const Scaffold(body: Text('home page')),
                ),
              ],
            )
          : const GetMaterialApp(home: Scaffold()),
    );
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
    home = HomeController(homeRepository: repo)
      ..userInfo = UserProfile(
        id: 42,
        userDetail: UserDetail(
          boId: '1201234567890123',
          investorCode: 'C-100',
          traderId: 7,
          traderCode: 'TR01',
          branchId: 3,
        ),
      )
      ..marketData = const MarketModel(
        shortName: 'GP',
        ticker: 'GP',
        orderBook: 101,
        reference: 300,
        isinCode: 'BD0001GP0001',
        instrumentType: 'EQUITY',
        board: 'PUBLIC',
        shareType: 'a',
        marketType: 'MAIN',
        group: 'public',
      )
      ..selectOrderType = 'Limit';
    // The order-form fields and their total listeners, as onInit/onReady
    // create them.
    home
      ..disclosedQtyTextEditField = TextEditingController()
      ..qtyTextEditField = TextEditingController()
      ..minQtyTextEditField = TextEditingController()
      ..tradPriceTextEditField = TextEditingController();
    home.qtyTextEditField.addListener(home.calculateTotal);
    home.tradPriceTextEditField.addListener(home.calculateTotal);
    home.currentSession.value = 'CONTINUOUS';
    home.qtyTextEditField.text = '500';
    home.tradPriceTextEditField.text = '301.50';
  }

  /// Lets the order socket connect, then returns it.
  Future<FakeChannel> openOrderSocket(WidgetTester tester) async {
    await tester.pump();
    final socket = sockets.single;
    socket.open();
    await tester.pump(const Duration(milliseconds: 200));
    return socket;
  }

  Map<String, dynamic> sentOrder(FakeChannel socket) =>
      jsonDecode(socket.sent.single as String) as Map<String, dynamic>;

  /// Advances fake time in frame-sized steps so snackbar animations run
  /// exactly as on a device.
  Future<void> pumpFor(WidgetTester tester, Duration total) async {
    const step = Duration(milliseconds: 100);
    for (var t = Duration.zero; t < total; t += step) {
      await tester.pump(step);
    }
  }

  /// Ends the test cleanly: socket closed, order timeout elapsed, snackbars
  /// dismissed (GetX keeps them in a global queue across tests).
  Future<void> finish(WidgetTester tester) async {
    Get.delete<WebSocketService>(force: true);
    await pumpFor(tester, const Duration(seconds: 16));
    Get.closeAllSnackbars();
    await tester.pumpAndSettle();
  }

  group('placing a new order', () {
    testWidgets('a limit BUY sends one exact order to the gateway', (
      tester,
    ) async {
      await startApp(tester);

      home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
      expect(
        home.isOrderConfirmLoading,
        isTrue,
        reason: 'button locks at once',
      );
      final socket = await openOrderSocket(tester);

      expect(
        socket.uri.toString(),
        startsWith(
          '${testSocketBaseUrl}order/1201234567890123/?token=access-token',
        ),
      );
      final order = sentOrder(socket);
      expect(order, containsPair('action', 'NEW_ORDER_SINGLE_REQUEST'));
      expect(order, containsPair('side', 'BUY'));
      expect(order, containsPair('order_type', 'LIMIT'));
      expect(order, containsPair('qty', 500));
      expect(order, containsPair('price', 301.5));
      expect(order, containsPair('symbol', 'GP'));
      expect(order, containsPair('order_book_id', 101));
      expect(order, containsPair('bo_id', '1201234567890123'));
      expect(order, containsPair('client_code', 'C-100'));
      expect(order, containsPair('trader_pk', 7));
      expect(order, containsPair('trader_id', 'TR01'));
      expect(order, containsPair('branch_id', 3));
      expect(order, containsPair('user_id', 42));
      expect(order, containsPair('session', 'CONTINUOUS'));
      expect(order, containsPair('exchange', 'DSE'));
      expect(order, containsPair('cse_trader_code', null));
      expect(order, containsPair('category', 'A'));
      expect(order, containsPair('group', 'PUBLIC'));
      expect(order, containsPair('timeInForce', '0'));
      expect(order['displayQty'], isNull);
      expect(order['minQty'], isNull);
      expect(
        home.isOrderConfirmLoading,
        isTrue,
        reason: 'waits for the server',
      );

      await finish(tester);
    });

    testWidgets('a SELL is sent as SELL', (tester) async {
      await startApp(tester);
      home.orderConfirmSubmitted(SideType2.SELL, ActionsType.ORDER);
      final socket = await openOrderSocket(tester);
      expect(sentOrder(socket)['side'], 'SELL');
      await finish(tester);
    });

    testWidgets('disclosed and minimum quantities are sent when set', (
      tester,
    ) async {
      await startApp(tester);
      home.disclosedQtyTextEditField.text = '100';
      home.minQtyTextEditField.text = '50';
      home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
      final socket = await openOrderSocket(tester);
      expect(sentOrder(socket)['displayQty'], 100);
      expect(sentOrder(socket)['minQty'], 50);
      await finish(tester);
    });

    testWidgets('waits up to 3 s for a slow order socket, then sends', (
      tester,
    ) async {
      await startApp(tester);
      home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
      await tester.pump();
      await pumpFor(tester, const Duration(seconds: 2));
      sockets.single.open();
      await pumpFor(tester, const Duration(milliseconds: 300));

      expect(sockets.single.sent, hasLength(1));
      await finish(tester);
    });

    testWidgets('a double tap sends only one order', (tester) async {
      await startApp(tester);
      home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
      home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
      final socket = await openOrderSocket(tester);
      home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
      await tester.pump(const Duration(milliseconds: 200));

      expect(sockets, hasLength(1));
      expect(socket.sent, hasLength(1));
      await finish(tester);
    });

    testWidgets(
      'a market BUY sends bestAsk from depth (ignoring dh, matching Market At Best)',
      (tester) async {
        await startApp(tester);
        home.marketData = const MarketModel(
          shortName: 'GP',
          ticker: 'GP',
          orderBook: 101,
          reference: 300,
          dh: 330.0,
          dl: 270.0,
          isinCode: 'BD0001GP0001',
          instrumentType: 'EQUITY',
          board: 'PUBLIC',
          shareType: 'a',
          marketType: 'MAIN',
          group: 'public',
        );
        home.selectOrderType = 'Market';
        home.sells = [
          MarketDepthModel(p: 302.0, q: 10),
          MarketDepthModel(p: 301.5, q: 5),
        ];
        home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
        final socket = await openOrderSocket(tester);
        expect(sentOrder(socket)['order_type'], 'MARKET');
        expect(sentOrder(socket)['price'], 301.5);
        await finish(tester);
      },
    );

    testWidgets('a market BUY with an empty depth sends price 0', (
      tester,
    ) async {
      await startApp(tester);
      home.selectOrderType = 'Market';
      home.sells = [];
      home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
      final socket = await openOrderSocket(tester);
      expect(sentOrder(socket)['price'], 0.0);
      await finish(tester);
    });

    testWidgets('a market SELL sends the best sell price from the depth', (
      tester,
    ) async {
      await startApp(tester);
      home.selectOrderType = 'Market';
      home.buys = [
        MarketDepthModel(p: 299.0, q: 10),
        MarketDepthModel(p: 299.8, q: 5),
      ];
      home.orderConfirmSubmitted(SideType2.SELL, ActionsType.ORDER);
      final socket = await openOrderSocket(tester);
      expect(sentOrder(socket)['side'], 'SELL');
      expect(sentOrder(socket)['price'], 299.8);
      await finish(tester);
    });

    testWidgets(
      'Market At Best BUY sends bestAsk (ignoring dh) and 0 when depth is empty',
      (tester) async {
        await startApp(tester);
        home.marketData = const MarketModel(
          shortName: 'GP',
          ticker: 'GP',
          orderBook: 101,
          reference: 300,
          dh: 330.0,
          isinCode: 'BD0001GP0001',
          instrumentType: 'EQUITY',
          board: 'PUBLIC',
          shareType: 'a',
          marketType: 'MAIN',
          group: 'public',
        );
        home.selectOrderType = 'Market At Best';
        home.sells = [
          MarketDepthModel(p: 302.0, q: 10),
          MarketDepthModel(p: 301.5, q: 5),
        ];
        home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
        final socket = await openOrderSocket(tester);
        expect(sentOrder(socket)['order_type'], 'MARKET_AT_BEST');
        expect(sentOrder(socket)['price'], 301.5);
        await finish(tester);
      },
    );

    testWidgets('Market At Best BUY with empty depth sends price 0', (
      tester,
    ) async {
      await startApp(tester);
      home.selectOrderType = 'Market At Best';
      home.sells = [];
      home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
      final socket = await openOrderSocket(tester);
      expect(sentOrder(socket)['price'], 0.0);
      await finish(tester);
    });

    testWidgets(
      'Web-JS wire mapping: Validity (timeInForce) and Type (execInst) send exact FIX codes',
      (tester) async {
        // Unit-verify every Web-JS mapping table entry.
        expect(TradeMixin.orderTypePayloadValue('Limit'), 'LIMIT');
        expect(TradeMixin.orderTypePayloadValue('Market'), 'MARKET');
        expect(
          TradeMixin.orderTypePayloadValue('Market At Best'),
          'MARKET_AT_BEST',
        );

        expect(TradeMixin.timeInForcePayloadValue('Day'), '0');
        expect(TradeMixin.timeInForcePayloadValue('FOK'), '4');
        expect(TradeMixin.timeInForcePayloadValue('IOC'), '3');
        expect(TradeMixin.timeInForcePayloadValue('Session'), 'S');
        expect(TradeMixin.timeInForcePayloadValue('GTC'), '1');
        expect(TradeMixin.timeInForcePayloadValue('GTD'), '6');

        expect(TradeMixin.execInstPayloadValue('Placed'), isNull);
        expect(TradeMixin.execInstPayloadValue('Park'), 'S');
        expect(TradeMixin.execInstPayloadValue('Unpark'), 'q');

        // End-to-end socket payload check with IOC + Park + MARKET_AT_BEST.
        await startApp(tester);
        home.selectOrderType = 'Market At Best';
        home.selectValidity = 'IOC';
        home.selectType = 'Park';
        home.sells = [MarketDepthModel(p: 301.5, q: 10)];
        home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
        final socket = await openOrderSocket(tester);
        final payload = sentOrder(socket);
        expect(payload['order_type'], 'MARKET_AT_BEST');
        expect(payload['timeInForce'], '3');
        expect(payload['execInst'], 'S');
        await finish(tester);
      },
    );
  });

  group('server answer', () {
    testWidgets(
      'order_submitted unlocks the button, clears the form, opens Orders',
      (tester) async {
        await startApp(tester);
        home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
        final socket = await openOrderSocket(tester);

        socket.serverSends(
          jsonEncode({
            'message_type': 'order_submitted',
            'message': 'Order placed',
          }),
        );
        await pumpFor(tester, const Duration(seconds: 1));

        expect(sockets, hasLength(2), reason: 'refreshes the order snapshot');
        final refreshedSocket = sockets.last;
        refreshedSocket.open();
        await tester.pump(const Duration(milliseconds: 200));
        refreshedSocket.serverSends(
          jsonEncode({
            'message_type': 'connection',
            'data': [
              {
                'order_book_id': 254555,
                'clientOrderId': 'DSE-ORDER-1',
                'orderStatus': 'NEW',
                'exchange': 'DSE',
              },
            ],
          }),
        );
        await tester.pump(const Duration(milliseconds: 200));

        expect(home.isOrderConfirmLoading, isFalse);
        expect(home.userOrderList, hasLength(1));
        expect(home.userOrderList.single.orderBookId, 254555);
        expect(home.userOrderList.single.exchange, 'DSE');
        expect(home.qtyTextEditField.text, isEmpty);
        expect(home.tradPriceTextEditField.text, isEmpty);
        expect(home.currentIndex, 4);
        expect(home.currentTabIndexPortfolio, 1);
        expect(find.text('Order placed'), findsOneWidget);
        await finish(tester);
      },
    );

    testWidgets('order_error unlocks the button and keeps the form', (
      tester,
    ) async {
      await startApp(tester);
      home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
      final socket = await openOrderSocket(tester);

      socket.serverSends(
        jsonEncode({
          'message_type': 'order_error',
          'message': ['Insufficient balance'],
        }),
      );
      await pumpFor(tester, const Duration(seconds: 1));

      expect(home.isOrderConfirmLoading, isFalse);
      expect(
        home.qtyTextEditField.text,
        '500',
        reason: 'user can fix and retry',
      );
      expect(find.text('Insufficient balance'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('connection and alert messages do not unlock the button', (
      tester,
    ) async {
      await startApp(tester);
      home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
      final socket = await openOrderSocket(tester);

      socket.serverSends(
        jsonEncode({'message_type': 'connection', 'message': 'ok'}),
      );
      socket.serverSends(
        jsonEncode({
          'message_type': 'alert',
          'data': {'status': 'x'},
        }),
      );
      await pumpFor(tester, const Duration(seconds: 1));

      expect(home.isOrderConfirmLoading, isTrue);
      await finish(tester);
    });

    testWidgets('no answer in 15 s: unlock, warn, and never re-send', (
      tester,
    ) async {
      await startApp(tester);
      home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
      final socket = await openOrderSocket(tester);

      await pumpFor(tester, const Duration(seconds: 14));
      expect(home.isOrderConfirmLoading, isTrue);
      await pumpFor(tester, const Duration(seconds: 2));

      expect(home.isOrderConfirmLoading, isFalse);
      expect(find.text('No Response'), findsOneWidget);
      expect(socket.sent, hasLength(1));
      await finish(tester);
    });
  });

  group('nothing is sent when', () {
    testWidgets('there is no internet', (tester) async {
      setTestNetwork('none');
      await startApp(tester);

      home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
      await pumpFor(tester, const Duration(seconds: 1));

      expect(sockets, isEmpty);
      expect(home.isOrderConfirmLoading, isFalse);
      expect(find.text('No Internet'), findsOneWidget);
      await finish(tester);
    });

    testWidgets('the order socket does not connect within 3 s', (tester) async {
      await startApp(tester);

      home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
      await pumpFor(tester, const Duration(seconds: 4));

      expect(sockets.single.sent, isEmpty);
      expect(home.isOrderConfirmLoading, isFalse);
      expect(find.text('Connection Failed'), findsOneWidget);
      await finish(tester);
    });

    // Current behaviour, reported for review: the parse error is swallowed,
    // so the user sees the button unlock with no message.
    // User decision 2026-12-05: never send a quantity of 0 (it used to fail
    // silently when empty); the user is told why.
    for (final qty in ['', '0', '-5', 'abc']) {
      testWidgets('the quantity is "$qty": not sent, user told', (
        tester,
      ) async {
        await startApp(tester);
        home.qtyTextEditField.text = qty;

        home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
        await pumpFor(tester, const Duration(seconds: 1));

        expect(sockets, isEmpty, reason: 'order socket not even opened');
        expect(home.isOrderConfirmLoading, isFalse, reason: 'button usable');
        expect(find.text(HomeState.zeroQtyMessage), findsOneWidget);
        await finish(tester);
      });
    }

    // User report 2026-12-05: a price of 0 / 0.0 / 0.00 still went ahead.
    for (final price in ['', '0', '0.0', '0.00', '.', 'abc']) {
      testWidgets('the price is "$price": not sent, user told', (tester) async {
        await startApp(tester);
        home.tradPriceTextEditField.text = price;

        home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
        await pumpFor(tester, const Duration(seconds: 1));

        expect(sockets, isEmpty, reason: 'order socket not even opened');
        expect(home.isOrderConfirmLoading, isFalse, reason: 'button usable');
        expect(find.text(HomeState.zeroPriceMessage), findsOneWidget);
        await finish(tester);
      });
    }

    testWidgets('modify with quantity 0: not sent, user told', (tester) async {
      await startApp(tester);
      home.marketListAll.add(home.marketData);
      home.qtyTextEditField.text = '0';

      home.orderConfirmSubmittedReplaceOrder(
        SideType2.BUY,
        ActionsType.REPLACE_ORDER,
        order: UserOrder(
          orderId: 'OID-1',
          clientOrderId: 'COID-1',
          orderBookId: 101,
          side: 'BUY',
          limit: 300,
          sentQty: 100,
        ),
      );
      await pumpFor(tester, const Duration(seconds: 2));

      expect(sockets, isEmpty);
      expect(find.text(HomeState.zeroQtyMessage), findsOneWidget);
      await finish(tester);
    });

    testWidgets('duplicate of an order with quantity 0: not sent', (
      tester,
    ) async {
      await startApp(tester);
      home.marketListAll.add(home.marketData);

      home.orderDuplicateSubmitted(
        ActionsType.ORDER,
        order: UserOrder(
          orderId: 'OID-1',
          clientOrderId: 'COID-1',
          orderBookId: 101,
          side: 'BUY',
          limit: 300,
          sentQty: 0,
        ),
      );
      await pumpFor(tester, const Duration(seconds: 2));

      expect(sockets, isEmpty);
      expect(find.text(HomeState.zeroQtyMessage), findsOneWidget);
      await finish(tester);
    });

    testWidgets('quantity 1 is still sent', (tester) async {
      await startApp(tester);
      home.qtyTextEditField.text = '1';

      home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
      final socket = await openOrderSocket(tester);

      expect(sentOrder(socket), containsPair('qty', 1));
      await finish(tester);
    });
  });

  group('order form helpers', () {
    testWidgets('price +/- moves in 0.10 steps and never below 0', (
      tester,
    ) async {
      await startApp(tester);
      home.setInitialPrice(300.25);
      expect(home.tradPriceTextEditField.text, '300.25');

      home.incrementTradValue();
      expect(home.tradPriceTextEditField.text, '300.35');

      home.tradPriceTextEditField.text = '0.05';
      home.decrementTradValue();
      expect(home.tradPriceTextEditField.text, '0.00');
      await finish(tester);
    });

    testWidgets('quick-add quantity buttons add to the typed quantity', (
      tester,
    ) async {
      await startApp(tester);
      home.qtyTextEditField.text = '250';
      home.updateQuantity('1K');
      expect(home.qtyTextEditField.text, '1250');
      home.updateQuantity('100');
      expect(home.qtyTextEditField.text, '1350');
      await finish(tester);
    });

    testWidgets('total = quantity x price', (tester) async {
      await startApp(tester);
      home.qtyTextEditField.text = '200';
      home.tradPriceTextEditField.text = '12.50';
      home.calculateTotal();
      expect(home.totalAmount, 2500);
      await finish(tester);
    });
  });

  group('B+1 side-aware Limit price auto-fill', () {
    testWidgets(
      'BUY uses Best Ask, switching to SELL uses Best Bid, and back to BUY uses Best Ask',
      (tester) async {
        await startApp(tester);
        home.selectOrderType = 'Limit';
        home.buys = [
          MarketDepthModel(p: 99.80, q: 100),
          MarketDepthModel(p: 100.00, q: 250),
        ];
        home.sells = [
          MarketDepthModel(p: 100.20, q: 200),
          MarketDepthModel(p: 100.50, q: 150),
        ];

        home.setInitialPrice(100.10);
        expect(home.tradPriceTextEditField.text, '100.20'); // BUY -> Best Ask

        home.setBuySellActive(SideType2.SELL);
        expect(home.tradPriceTextEditField.text, '100.00'); // SELL -> Best Bid

        home.setBuySellActive(SideType2.BUY);
        expect(home.tradPriceTextEditField.text, '100.20'); // BUY -> Best Ask
        await finish(tester);
      },
    );

    testWidgets(
      'empty depth falls back to LTP/Ref, populates once on first depth, and does not jump on later ticks',
      (tester) async {
        await startApp(tester);
        home.selectOrderType = 'Limit';
        home.buys = [];
        home.sells = [];

        home.setInitialPrice(100.10);
        expect(home.tradPriceTextEditField.text, '100.10');

        // First depth snapshot arrives for the stock -> auto-fills Best Ask.
        home.sells = [MarketDepthModel(p: 100.30, q: 50)];
        home.buys = [MarketDepthModel(p: 99.90, q: 50)];
        home.refreshMarketDepth();
        await tester.pump(const Duration(milliseconds: 300));
        expect(home.tradPriceTextEditField.text, '100.30');

        // Later live tick changes Best Ask -> must NOT overwrite under the user.
        home.sells = [MarketDepthModel(p: 101.00, q: 50)];
        home.refreshMarketDepth();
        await tester.pump(const Duration(milliseconds: 300));
        expect(home.tradPriceTextEditField.text, '100.30');
        await finish(tester);
      },
    );

    testWidgets(
      'missing depth on one side keeps fallback LTP/Ref instead of 0.00',
      (tester) async {
        await startApp(tester);
        home.selectOrderType = 'Limit';
        home.buys = [MarketDepthModel(p: 110.00, q: 500)];
        home.sells = []; // e.g. upper circuit breaker: no sellers

        home.setInitialPrice(109.50);
        expect(home.tradPriceTextEditField.text, '109.50'); // BUY fallback

        home.setBuySellActive(SideType2.SELL);
        expect(home.tradPriceTextEditField.text, '110.00'); // SELL Best Bid

        home.setBuySellActive(SideType2.BUY);
        expect(home.tradPriceTextEditField.text, '109.50'); // BUY fallback again
        await finish(tester);
      },
    );

    testWidgets(
      'Option 1: manual edit (+/-/typing/depth tap) is preserved across Buy/Sell switch until new stock',
      (tester) async {
        await startApp(tester);
        home.selectOrderType = 'Limit';
        home.buys = [MarketDepthModel(p: 100.00, q: 100)];
        home.sells = [MarketDepthModel(p: 100.20, q: 100)];

        home.setInitialPrice(100.10);
        expect(home.tradPriceTextEditField.text, '100.20');

        // User manually steps price up (+0.10 -> 100.30).
        home.incrementTradValue();
        expect(home.tradPriceTextEditField.text, '100.30');

        // Switching to SELL preserves user's manual price.
        home.setBuySellActive(SideType2.SELL);
        expect(home.tradPriceTextEditField.text, '100.30');

        // User taps a depth row -> still preserved on switching back to BUY.
        home.onRowTapUpdatePrice(99.50);
        home.setBuySellActive(SideType2.BUY);
        expect(home.tradPriceTextEditField.text, '99.50');

        // Selecting a new stock resets manual-edit guard -> B+1 resumes.
        home.setInitialPrice(250.00);
        expect(home.tradPriceTextEditField.text, '100.20'); // BUY Best Ask
        await finish(tester);
      },
    );
  });

  group('DSE/CSE house', () {
    // One order socket trades both; each order request says which exchange.
    Future<void> onExchange(WidgetTester tester, StockExchange exchange) async {
      initTestAppConfig(exchangeMode: ExchangeMode.dseAndCse);
      addTearDown(initTestAppConfig);
      await startApp(tester);
      Get.put(ExchangeService()).select(exchange);
    }

    testWidgets('CSE selected: the order is sent to CSE with the CSE '
        'trader code', (tester) async {
      await onExchange(tester, StockExchange.cse);
      home.userInfo.userDetail!.cseTraderCode = 'CSE-TR9';
      home.marketData = home.marketData.copyWith(orderBook: 'CSE_101001288');

      home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
      final socket = await openOrderSocket(tester);

      final order = sentOrder(socket);
      expect(order, containsPair('action', 'NEW_ORDER_SINGLE_REQUEST'));
      expect(order, containsPair('exchange', 'CSE'));
      expect(order, containsPair('cse_trader_code', 'CSE-TR9'));
      expect(order, containsPair('order_book_id', 101001288));
      expect(order['order_book_id'], isA<int>());
      await finish(tester);
    });

    testWidgets('CSE integer order book IDs remain integer in the payload', (
      tester,
    ) async {
      await onExchange(tester, StockExchange.cse);
      home.userInfo.userDetail!.cseTraderCode = 'CSE-TR9';
      home.marketData = home.marketData.copyWith(orderBook: 101001288);

      home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
      final socket = await openOrderSocket(tester);

      final order = sentOrder(socket);
      expect(order['exchange'], 'CSE');
      expect(order['order_book_id'], 101001288);
      expect(order['order_book_id'], isA<int>());
      await finish(tester);
    });

    testWidgets('CSE selected, no CSE trader code: nothing is sent', (
      tester,
    ) async {
      await onExchange(tester, StockExchange.cse);

      home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
      await pumpFor(tester, const Duration(seconds: 1));

      expect(sockets, isEmpty, reason: 'order socket not even opened');
      expect(home.isOrderConfirmLoading, isFalse);
      expect(find.text(HomeState.cseTraderCodeMissingMessage), findsOneWidget);
      await finish(tester);
    });

    final dseOrder = UserOrder(
      orderId: 'OID-1',
      clientOrderId: 'COID-1',
      orderBookId: 101,
      side: 'BUY',
      limit: 300,
      sentQty: 100,
    );

    final orderActions = <String, void Function()>{
      'modify': () => home.orderConfirmSubmittedReplaceOrder(
        SideType2.BUY,
        ActionsType.REPLACE_ORDER,
        order: dseOrder,
      ),
      'cancel': () =>
          home.orderCancelSubmitted('ORDER_CANCEL_REQUEST', dseOrder),
      'duplicate': () =>
          home.orderDuplicateSubmitted(ActionsType.ORDER, order: dseOrder),
      'status': () => home.orderStatusChangeConfirmSubmitted(
        ActionsType.ORDER_STATUS,
        dseOrder,
      ),
    };

    for (final entry in orderActions.entries) {
      testWidgets('CSE selected: ${entry.key} of a DSE order sends nothing', (
        tester,
      ) async {
        await onExchange(tester, StockExchange.cse);
        home.userInfo.userDetail!.cseTraderCode = 'CSE-TR9';
        home.marketListAll.add(home.marketData);

        entry.value();
        await pumpFor(tester, const Duration(seconds: 2));

        expect(sockets, isEmpty, reason: 'order socket not even opened');
        expect(
          find.text(
            'This order is on DSE. Switch to DSE to modify, cancel or '
            'duplicate it.',
          ),
          findsOneWidget,
        );
        await finish(tester);
      });
    }

    final cseOrder = UserOrder(
      orderId: 'OID-9',
      clientOrderId: 'COID-9',
      orderBookId: 'CSE_101001288',
      side: 'BUY',
      limit: 80,
      sentQty: 10,
      exchange: 'CSE',
    );
    final cseOrderActions = <String, void Function()>{
      'modify': () => home.orderConfirmSubmittedReplaceOrder(
        SideType2.BUY,
        ActionsType.REPLACE_ORDER,
        order: cseOrder,
      ),
      'cancel': () =>
          home.orderCancelSubmitted('ORDER_CANCEL_REQUEST', cseOrder),
      'duplicate': () =>
          home.orderDuplicateSubmitted(ActionsType.ORDER, order: cseOrder),
      'status': () => home.orderStatusChangeConfirmSubmitted(
        ActionsType.ORDER_STATUS,
        cseOrder,
      ),
    };

    for (final entry in cseOrderActions.entries) {
      testWidgets('CSE selected: ${entry.key} uses the prefixed CSE feed ID', (
        tester,
      ) async {
        await onExchange(tester, StockExchange.cse);
        home.userInfo.userDetail!.cseTraderCode = 'CSE-TR9';
        home.marketListAll.add(home.marketData); // DSE GP, order book 101
        final cse = Get.put<CseMarketService>(CseMarketService());
        cse.quotes.add(
          const MarketModel(
            shortName: 'BEXIMCO',
            ticker: 'BEXIMCO',
            orderBook: 'CSE_101001288',
            reference: 80,
            isinCode: 'BD0613BXLTD6',
            instrumentType: 'EQ',
            board: 'Main Board',
            shareType: 'A',
            marketType: 'Public',
            group: 'PUBLIC',
          ),
        );
        cse.session.value = 'continuous';
        await tester.pump();

        entry.value();
        await tester.pump();
        final socket = sockets.lastWhere(
          (s) => s.uri.toString().contains('/order/'),
        )..open();
        await pumpFor(tester, const Duration(seconds: 1));

        final sent = sentOrder(socket);
        expect(sent, containsPair('symbol', 'BEXIMCO'));
        expect(sent, containsPair('exchange', 'CSE'));
        expect(sent, containsPair('cse_trader_code', 'CSE-TR9'));
        await finish(tester);
      });
    }

    testWidgets('DSE selected: actions on a CSE order send nothing', (
      tester,
    ) async {
      await onExchange(tester, StockExchange.dse);
      home.marketListAll.add(home.marketData);

      home.orderCancelSubmitted('ORDER_CANCEL_REQUEST', cseOrder);
      await pumpFor(tester, const Duration(seconds: 2));

      expect(sockets, isEmpty);
      expect(
        find.text(
          'This order is on CSE. Switch to CSE to modify, cancel or '
          'duplicate it.',
        ),
        findsOneWidget,
      );
      await finish(tester);
    });

    testWidgets('DSE selected: cancel is sent as before', (tester) async {
      await onExchange(tester, StockExchange.dse);
      home.marketListAll.add(home.marketData);

      home.orderCancelSubmitted('ORDER_CANCEL_REQUEST', dseOrder);
      final socket = await openOrderSocket(tester);
      await pumpFor(tester, const Duration(seconds: 1));

      final sent = jsonDecode(socket.sent.single as String) as Map;
      expect(sent['action'], 'ORDER_CANCEL_REQUEST');
      expect(sent['symbol'], 'GP');
      expect(sent['exchange'], 'DSE');
      expect(sent.containsKey('cse_trader_code'), isTrue);
      expect(sent['cse_trader_code'], isNull);
      await finish(tester);
    });

    testWidgets('DSE selected: the order is sent as before', (tester) async {
      await onExchange(tester, StockExchange.dse);

      home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
      final socket = await openOrderSocket(tester);

      expect(sentOrder(socket), containsPair('symbol', 'GP'));
      await finish(tester);
    });
  });

  group('single-exchange houses trade as before', () {
    for (final mode in [ExchangeMode.dseOnly, ExchangeMode.cseOnly]) {
      testWidgets('${mode.name}: a new order is sent', (tester) async {
        initTestAppConfig(exchangeMode: mode);
        addTearDown(initTestAppConfig);
        await startApp(tester);
        home.userInfo.userDetail!.cseTraderCode = 'CSE-TR9';
        Get.put(ExchangeService());

        home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
        final socket = await openOrderSocket(tester);

        final order = sentOrder(socket);
        expect(order, containsPair('symbol', 'GP'));
        final cse = mode == ExchangeMode.cseOnly;
        expect(order, containsPair('exchange', cse ? 'CSE' : 'DSE'));
        expect(order, containsPair('cse_trader_code', cse ? 'CSE-TR9' : null));
        await finish(tester);
      });

      testWidgets('${mode.name}: cancel is sent', (tester) async {
        initTestAppConfig(exchangeMode: mode);
        addTearDown(initTestAppConfig);
        await startApp(tester);
        home.userInfo.userDetail!.cseTraderCode = 'CSE-TR9';
        Get.put(ExchangeService());
        home.marketListAll.add(home.marketData);

        home.orderCancelSubmitted(
          'ORDER_CANCEL_REQUEST',
          UserOrder(
            orderId: 'OID-1',
            clientOrderId: 'C-1',
            orderBookId: 101,
            side: 'BUY',
          ),
        );
        final socket = await openOrderSocket(tester);
        await pumpFor(tester, const Duration(seconds: 1));

        final cancel = sentOrder(socket);
        expect(cancel, containsPair('action', 'ORDER_CANCEL_REQUEST'));
        final cse = mode == ExchangeMode.cseOnly;
        expect(cancel, containsPair('exchange', cse ? 'CSE' : 'DSE'));
        expect(cancel, containsPair('cse_trader_code', cse ? 'CSE-TR9' : null));
        await finish(tester);
      });
    }
  });

  group('exchange on every order request (one socket for DSE and CSE)', () {
    final order = UserOrder(
      orderId: 'OID-1',
      clientOrderId: 'COID-1',
      orderBookId: 101,
      side: 'BUY',
      limit: 300,
      sentQty: 100,
    );
    final actions = <String, void Function()>{
      'modify': () => home.orderConfirmSubmittedReplaceOrder(
        SideType2.BUY,
        ActionsType.REPLACE_ORDER,
        order: order,
      ),
      'duplicate': () =>
          home.orderDuplicateSubmitted(ActionsType.ORDER, order: order),
      'status': () => home.orderStatusChangeConfirmSubmitted(
        ActionsType.ORDER_STATUS,
        order,
      ),
    };

    for (final entry in actions.entries) {
      testWidgets('DSE: ${entry.key} sends exchange DSE, no CSE trader code', (
        tester,
      ) async {
        await startApp(tester);
        home.userInfo.userDetail!.cseTraderCode = 'CSE-TR9';
        home.marketListAll.add(home.marketData);

        entry.value();
        final socket = await openOrderSocket(tester);
        await pumpFor(tester, const Duration(seconds: 1));

        final sent = sentOrder(socket);
        expect(sent, containsPair('exchange', 'DSE'));
        expect(sent, containsPair('cse_trader_code', null));
        await finish(tester);
      });
    }

    final allActions = <String, void Function()>{
      'new order': () =>
          home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER),
      'cancel': () => home.orderCancelSubmitted('ORDER_CANCEL_REQUEST', order),
      ...actions,
    };
    for (final entry in allActions.entries) {
      testWidgets('CSE: ${entry.key} sends exchange CSE and the CSE trader '
          'code', (tester) async {
        initTestAppConfig(exchangeMode: ExchangeMode.cseOnly);
        addTearDown(initTestAppConfig);
        await startApp(tester);
        home.userInfo.userDetail!.cseTraderCode = 'CSE-TR9';
        home.marketListAll.add(home.marketData);

        entry.value();
        final socket = await openOrderSocket(tester);
        await pumpFor(tester, const Duration(seconds: 1));

        final sent = sentOrder(socket);
        expect(sent, containsPair('exchange', 'CSE'));
        expect(sent, containsPair('cse_trader_code', 'CSE-TR9'));
        await finish(tester);
      });
    }

    final cseOnlyActions = <String, void Function()>{
      'new order': () =>
          home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER),
      'cancel': () => home.orderCancelSubmitted('ORDER_CANCEL_REQUEST', order),
      ...actions,
    };
    for (final entry in cseOnlyActions.entries) {
      testWidgets('CSE without a CSE trader code: ${entry.key} sends nothing', (
        tester,
      ) async {
        initTestAppConfig(exchangeMode: ExchangeMode.cseOnly);
        addTearDown(initTestAppConfig);
        await startApp(tester);
        home.marketListAll.add(home.marketData);

        entry.value();
        await pumpFor(tester, const Duration(seconds: 2));

        expect(sockets, isEmpty, reason: 'order socket not even opened');
        expect(home.isOrderConfirmLoading, isFalse);
        expect(
          find.text(HomeState.cseTraderCodeMissingMessage),
          findsOneWidget,
        );
        await finish(tester);
      });
    }
  });

  group('order success after fast repeated taps (live report 2026-12-05)', () {
    List<String?> pageNames() => Get.rootController.rootDelegate.activePages
        .map((page) => page.route?.name)
        .toList();

    testWidgets('order succeeds with confirm screens left over: back to the '
        'one Home, Back does not hang', (tester) async {
      await startApp(tester, homeRoute: true);
      // What two quick Buy taps used to leave: two confirm screens.
      Get.to<void>(
        () => const Scaffold(body: Text('confirm 1')),
        routeName: '/confirm-1', // two real screens, not one deduped
      );
      await tester.pump(const Duration(milliseconds: 600));
      Get.to<void>(
        () => const Scaffold(body: Text('confirm 2')),
        routeName: '/confirm-2', // two real screens, not one deduped
      );
      await tester.pump(const Duration(milliseconds: 600));

      home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
      final socket = await openOrderSocket(tester);
      socket.serverSends(
        jsonEncode({'message_type': 'order_submitted', 'message': 'Placed'}),
      );
      await pumpFor(tester, const Duration(seconds: 1));

      expect(pageNames(), [Routes.HOME], reason: 'no second Home pushed');
      expect(find.text('confirm 1'), findsNothing);
      expect(find.text('confirm 2'), findsNothing);
      expect(find.text('home page'), findsOneWidget);
      expect(home.currentIndex, 4, reason: 'Orders tab, as before');
      await finish(tester);
    });
  });

  group('CSE order actions match integer order_book_id against CSE_<id> feed', () {
    for (final mode in [ExchangeMode.dseAndCse, ExchangeMode.cseOnly]) {
      testWidgets(
        '${mode.name}: Modify, Duplicate, Cancel, and Status succeed when feed uses CSE_101001288 and order uses int 101001288',
        (tester) async {
          initTestAppConfig(exchangeMode: mode);
          addTearDown(initTestAppConfig);
          await startApp(tester);
          home.userInfo.userDetail!.cseTraderCode = 'CSE-TR9';
          final exchange = Get.put(ExchangeService());
          const cseQuote = MarketModel(
            orderBook: 'CSE_101001288',
            shortName: 'GP',
            isinCode: 'BD0001GP0001',
            group: 'PUBLIC',
            marketType: 'MAIN',
            shareType: 'A',
            last: 302.0,
            reference: 300.0,
          );
          if (mode == ExchangeMode.dseAndCse) {
            final cseService = Get.put(CseMarketService());
            cseService.quotes.assignAll([cseQuote]);
            cseService.session.value = 'CSE_CONTINUOUS';
            exchange.select(StockExchange.cse, scope: ExchangeScope.portfolio);
          } else {
            home.marketListAll.add(cseQuote);
          }

          final order = UserOrder.fromJson({
            'orderId': 'CSE-OID-1',
            'clientOrderId': 'CSE-CL-1',
            'order_book_id': 101001288,
            'name': 'GP',
            'side': 'BUY',
            'ordType': 'LIMIT',
            'limit': 301.0,
            'sentQty': 50,
            'exchange': 'CSE',
          });

          // 1. Modify
          home.orderConfirmSubmittedReplaceOrder(
            SideType2.BUY,
            ActionsType.REPLACE_ORDER,
            order: order,
            scope: ExchangeScope.portfolio,
            priceText: '302.00',
            qtyText: '60',
          );
          await pumpFor(tester, const Duration(milliseconds: 50));
          final socket = sockets.singleWhere(
            (s) => s.uri.path.contains('/order/'),
          );
          socket.open();
          await pumpFor(tester, const Duration(milliseconds: 200));
          final modifyPayload =
              jsonDecode(socket.sent.last as String) as Map<String, dynamic>;
          expect(modifyPayload['action'], 'ORDER_CANCEL_REPLACE_REQUEST');
          expect(modifyPayload['symbol'], 'GP');
          expect(modifyPayload['order_book_id'], 101001288);
          expect(modifyPayload['exchange'], 'CSE');

          // 2. Duplicate
          home.orderDuplicateSubmitted(
            ActionsType.ORDER,
            order: order,
            scope: ExchangeScope.portfolio,
          );
          await pumpFor(tester, const Duration(milliseconds: 200));
          final dupPayload =
              jsonDecode(socket.sent.last as String) as Map<String, dynamic>;
          expect(dupPayload['action'], 'NEW_ORDER_SINGLE_REQUEST');
          expect(dupPayload['symbol'], 'GP');
          expect(dupPayload['order_book_id'], 101001288);

          // 3. Cancel
          home.orderCancelSubmitted(
            'ORDER_CANCEL_REQUEST',
            order,
            scope: ExchangeScope.portfolio,
          );
          await pumpFor(tester, const Duration(milliseconds: 200));
          final cancelPayload =
              jsonDecode(socket.sent.last as String) as Map<String, dynamic>;
          expect(cancelPayload['action'], 'ORDER_CANCEL_REQUEST');
          expect(cancelPayload['symbol'], 'GP');

          // 4. Order Status
          home.orderStatusChangeConfirmSubmitted(
            ActionsType.ORDER_STATUS,
            order,
            scope: ExchangeScope.portfolio,
          );
          await pumpFor(tester, const Duration(milliseconds: 200));
          final statusPayload =
              jsonDecode(socket.sent.last as String) as Map<String, dynamic>;
          expect(statusPayload['action'], 'ORDER_STATUS_REQUEST');
          expect(statusPayload['symbol'], 'GP');

          await finish(tester);
        },
      );
    }
  });

  group('Replace order safety guards (P0-3)', () {
    testWidgets(
      'blocks Limit price <= 0, disclosedQty > qty, minQty > qty, and concurrent double replace',
      (tester) async {
        await startApp(tester);
        home.marketListAll.add(home.marketData);
        final order = UserOrder(
          orderId: 'OID-9',
          clientOrderId: 'CL-9',
          orderBookId: 101,
          side: 'BUY',
          ordType: 'LIMIT',
          limit: 300.0,
          sentQty: 100,
        );

        // 1. Zero Limit price blocked.
        home.orderConfirmSubmittedReplaceOrder(
          SideType2.BUY,
          ActionsType.REPLACE_ORDER,
          order: order,
          orderType: 'Limit',
          priceText: '0.00',
          qtyText: '100',
        );
        await pumpFor(tester, const Duration(milliseconds: 100));
        expect(sockets, isEmpty);

        // 2. Disclosed Qty > Qty blocked.
        home.orderConfirmSubmittedReplaceOrder(
          SideType2.BUY,
          ActionsType.REPLACE_ORDER,
          order: order,
          orderType: 'Limit',
          priceText: '300.00',
          qtyText: '10',
          disclosedQtyText: '20',
        );
        await pumpFor(tester, const Duration(milliseconds: 100));
        expect(sockets, isEmpty);

        // 3. Min Qty > Qty blocked.
        home.orderConfirmSubmittedReplaceOrder(
          SideType2.BUY,
          ActionsType.REPLACE_ORDER,
          order: order,
          orderType: 'Limit',
          priceText: '300.00',
          qtyText: '10',
          minQtyText: '15',
        );
        await pumpFor(tester, const Duration(milliseconds: 100));
        expect(sockets, isEmpty);

        // 4. Single-flight lock: two back-to-back calls while socket connects send only once.
        home.orderConfirmSubmittedReplaceOrder(
          SideType2.BUY,
          ActionsType.REPLACE_ORDER,
          order: order,
          orderType: 'Limit',
          priceText: '301.00',
          qtyText: '100',
        );
        home.orderConfirmSubmittedReplaceOrder(
          SideType2.BUY,
          ActionsType.REPLACE_ORDER,
          order: order,
          orderType: 'Limit',
          priceText: '301.00',
          qtyText: '100',
        );
        final socket = await openOrderSocket(tester);
        await pumpFor(tester, const Duration(milliseconds: 200));
        expect(socket.sent, hasLength(1));

        await finish(tester);
      },
    );

    testWidgets(
      'Market & Market At Best modify uses matching live bestAsk/bestBid (else 0.0, never reference YCP or stale limit)',
      (tester) async {
        await startApp(tester);
        home.marketListAll.add(home.marketData);
        home.sells = [MarketDepthModel(p: 302.5, q: 50)];
        home.buys = [MarketDepthModel(p: 299.0, q: 50)];

        final buyMarketOrder = UserOrder(
          orderId: 'OID-M1',
          clientOrderId: 'CL-M1',
          orderBookId: 101,
          side: 'BUY',
          ordType: 'MARKET',
          limit: 250.0,
          sentQty: 100,
        );
        final sellMabOrder = UserOrder(
          orderId: 'OID-M2',
          clientOrderId: 'CL-M2',
          orderBookId: 101,
          side: 'SELL',
          ordType: 'MARKET_AT_BEST',
          limit: 250.0,
          sentQty: 100,
        );

        // 1. Same instrument depth loaded -> BUY Market uses bestAsk (302.5), SELL MAB uses bestBid (299.0).
        home.orderConfirmSubmittedReplaceOrder(
          SideType2.BUY,
          ActionsType.REPLACE_ORDER,
          order: buyMarketOrder,
          orderType: 'Market',
          priceText: '250.00',
          qtyText: '100',
        );
        final socket = await openOrderSocket(tester);
        await pumpFor(tester, const Duration(milliseconds: 200));
        final buySent =
            jsonDecode(socket.sent.last as String) as Map<String, dynamic>;
        expect(buySent['order_type'], 'MARKET');
        expect(buySent['price'], 302.5);

        home.orderConfirmSubmittedReplaceOrder(
          SideType2.SELL,
          ActionsType.REPLACE_ORDER,
          order: sellMabOrder,
          orderType: 'Market At Best',
          priceText: '250.00',
          qtyText: '100',
        );
        await pumpFor(tester, const Duration(milliseconds: 200));
        final sellSent =
            jsonDecode(socket.sent.last as String) as Map<String, dynamic>;
        expect(sellSent['order_type'], 'MARKET_AT_BEST');
        expect(sellSent['price'], 299.0);

        // 2. Different instrument selected on Trade -> must NOT use GP's depth or YCP (300); sends 0.0.
        home.marketData = const MarketModel(orderBook: 999, shortName: 'OTHER');
        home.orderConfirmSubmittedReplaceOrder(
          SideType2.BUY,
          ActionsType.REPLACE_ORDER,
          order: buyMarketOrder,
          orderType: 'Market',
          priceText: '250.00',
          qtyText: '100',
        );
        await pumpFor(tester, const Duration(milliseconds: 200));
        final otherDepthSent =
            jsonDecode(socket.sent.last as String) as Map<String, dynamic>;
        expect(otherDepthSent['price'], 0.0);

        await finish(tester);
      },
    );

    testWidgets(
      'comma-formatted price/qty parse cleanly and null boId/clientCode never serialize as "null"',
      (tester) async {
        await startApp(tester);
        // Keep boId so the order socket can open, but omit investorCode.
        home.userInfo = UserProfile(
          id: 1,
          userDetail: UserDetail(boId: 'BO-1', investorCode: null),
        );
        home.selectOrderType = 'Limit';
        home.qtyTextEditField.text = '1,000';
        home.tradPriceTextEditField.text = '1,250.50';
        home.onChanged('1,250.50');

        expect(home.tradPrice, 1250.50);
        expect(home.totalAmount, 1250500.0);

        home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
        final socket = await openOrderSocket(tester);
        await pumpFor(tester, const Duration(milliseconds: 200));
        final firstSent =
            jsonDecode(socket.sent.last as String) as Map<String, dynamic>;
        expect(firstSent['qty'], 1000);
        expect(firstSent['price'], 1250.5);
        expect(firstSent['client_code'], '');

        // Now with socket already open, verify null boId also serializes as ''.
        home.isOrderConfirmLoading = false;
        home.userInfo = UserProfile(id: 1, userDetail: UserDetail());
        home.orderConfirmSubmitted(SideType2.BUY, ActionsType.ORDER);
        await pumpFor(tester, const Duration(milliseconds: 200));
        final secondSent =
            jsonDecode(socket.sent.last as String) as Map<String, dynamic>;
        expect(secondSent['bo_id'], '');
        expect(secondSent['client_code'], '');

        await finish(tester);
      },
    );
  });
}
