import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'package:broker_config/broker_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/core/utils/helpers/app_helper.dart';
import 'package:oms_shared/app/core/values/storage.dart';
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
import 'package:oms_shared/app/global_widgets/exchange/exchange_switcher.dart';
import 'package:oms_shared/app/global_widgets/select_instrument_empty_state.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/quote/views/local_widgets/market_depth_single_widget.dart';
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

/// One house setup of the Trade page and what an order from it must carry.
class _Case {
  const _Case({
    required this.label,
    required this.mode,
    required this.market,
    required this.exchange,
    required this.session,
    required this.orderBookSent,
    this.select,
    this.cseFeed = false,
  });

  final String label;
  final ExchangeMode mode;
  final StockExchange? select;
  final bool cseFeed;
  final MarketModel market;
  final String exchange;
  final String session;
  final int orderBookSent;

  bool get isCse => exchange == 'CSE';
}

const _dseGp = MarketModel(
  shortName: 'GP',
  fullName: 'Grameenphone Ltd',
  ticker: 'GP',
  orderBook: 101,
  reference: 300,
  last: 301.5,
  dh: 330,
  dl: 270,
  isinCode: 'BD0001GP0001',
  instrumentType: 'EQUITY',
  board: 'PUBLIC',
  shareType: 'A',
  marketType: 'MAIN',
  group: 'PUBLIC',
);

const _cseGp = MarketModel(
  shortName: 'GP',
  fullName: 'Grameenphone Ltd',
  ticker: 'GP',
  orderBook: 'CSE_101001288',
  reference: 300,
  last: 301.5,
  dh: 330,
  dl: 270,
  isinCode: 'BD0001GP0001',
  instrumentType: 'EQUITY',
  board: 'PUBLIC',
  shareType: 'A',
  marketType: 'MAIN',
  group: 'PUBLIC',
);

const _cases = [
  _Case(
    label: 'dseOnly',
    mode: ExchangeMode.dseOnly,
    market: _dseGp,
    exchange: 'DSE',
    session: 'DSE_CONTINUOUS',
    orderBookSent: 101,
  ),
  _Case(
    label: 'cseOnly',
    mode: ExchangeMode.cseOnly,
    market: _cseGp,
    exchange: 'CSE',
    // One feed (Home's own) on a CSE-only house.
    session: 'CSE_CONTINUOUS',
    orderBookSent: 101001288,
  ),
  _Case(
    label: 'dseAndCse on DSE',
    mode: ExchangeMode.dseAndCse,
    select: StockExchange.dse,
    cseFeed: true,
    market: _dseGp,
    exchange: 'DSE',
    session: 'DSE_CONTINUOUS',
    orderBookSent: 101,
  ),
  _Case(
    label: 'dseAndCse on CSE',
    mode: ExchangeMode.dseAndCse,
    select: StockExchange.cse,
    cseFeed: true,
    market: _cseGp,
    exchange: 'CSE',
    session: 'CSE_SESSION_FEED',
    orderBookSent: 101001288,
  ),
];

/// Real glyph widths (Roboto from the Flutter SDK), so layout checks match a
/// phone instead of the wide test font.
Future<void> _loadRoboto() async {
  final root = Platform.environment['FLUTTER_ROOT'];
  if (root == null) return;
  final dir = '$root/bin/cache/artifacts/material_fonts';
  final roboto = FontLoader('Roboto');
  for (final name in ['Regular', 'Medium', 'Bold']) {
    final bytes = File('$dir/Roboto-$name.ttf').readAsBytesSync();
    roboto.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await roboto.load();
}

/// The Trade page as the user sees it, per house setup: what is shown, what
/// survives live ticks, and the exact order that leaves the app.
void main() {
  late List<FakeChannel> sockets;
  late HomeController home;

  setUpAll(() async {
    await initTestStorage();
    await _loadRoboto();
  });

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

  Future<void> resetApp(WidgetTester tester) async {
    // A failed test can leave the confirm screen (and its guard) open.
    if (TradeConfirmOrders.isOpen) {
      Get.back<void>();
      await tester.pumpAndSettle();
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(milliseconds: 1));
    Get.reset();
  }

  HomeController setup(_Case c, {MarketModel? market, bool balance = true}) {
    initTestAppConfig(exchangeMode: c.mode);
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
    final exchange = Get.put(ExchangeService());
    if (c.select != null) exchange.select(c.select!);
    if (c.cseFeed) {
      Get.put<CseMarketService>(CseMarketService()).session.value =
          'CSE_SESSION_FEED';
    }
    final controller = Get.put<HomeController>(_QuietHomeController(repo))
      ..userInfo = UserProfile(
        id: 42,
        userDetail: UserDetail(
          boId: '1201234567890123',
          investorCode: 'C-100',
          traderId: 7,
          traderCode: 'TR01',
          cseTraderCode: 'CSE-TR9',
          branchId: 3,
        ),
      )
      ..marketData = market ?? c.market
      ..selectOrderType = 'Limit'
      ..selectType = 'Placed'
      ..selectValidity = 'Day'
      ..disclosedQtyTextEditField = TextEditingController()
      ..qtyTextEditField = TextEditingController()
      ..minQtyTextEditField = TextEditingController()
      ..tradPriceTextEditField = TextEditingController(text: '301.5')
      ..tradePriceFocusNode = FocusNode();
    if (balance) controller.userBalanceData = UserBalance(amount: 1000000);
    controller.currentSession.value = c.mode == ExchangeMode.cseOnly
        ? 'CSE_CONTINUOUS'
        : 'DSE_CONTINUOUS';
    controller.qtyTextEditField.addListener(controller.calculateTotal);
    controller.tradPriceTextEditField.addListener(controller.calculateTotal);
    return controller;
  }

  void setDepth(
    HomeController home, {
    List<double>? buyPrices,
    List<double>? sellPrices,
  }) {
    final buys = [
      for (final (i, p) in (buyPrices ?? [300.0, 299, 298, 297, 296]).indexed)
        MarketDepthModel(q: 100 + i, p: p),
    ];
    final sells = [
      for (final (i, p) in (sellPrices ?? [302.0, 303, 304, 305, 306]).indexed)
        MarketDepthModel(q: 90 + i, p: p),
    ];
    if (CseMarketService.isShown) {
      Get.find<CseMarketService>()
        ..buys = buys
        ..sells = sells;
    } else {
      home
        ..buys = buys
        ..sells = sells;
    }
  }

  Future<void> pumpTrade(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
    ThemeMode themeMode = ThemeMode.light,
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        child: GetMaterialApp(
          theme: ThemeData(fontFamily: 'Roboto'),
          darkTheme: ThemeData(
            fontFamily: 'Roboto',
            brightness: Brightness.dark,
          ),
          themeMode: themeMode,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: testLegacyMaterialBuilder(context, child),
          ),
          home: const TradeWidget(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }

  /// Opens the order socket the confirm screen asked for, returns what it sent.
  Future<Map<String, dynamic>> sentOrder(WidgetTester tester) async {
    await tester.pump();
    // Trade also opens the order-confirm socket; open them all and take the
    // one the order was sent on.
    final orderSockets = sockets
        .where((s) => s.uri.path.contains('/order/'))
        .toList();
    for (final socket in orderSockets) {
      socket.open();
    }
    await tester.pump(const Duration(milliseconds: 200));
    final sent = [
      for (final socket in orderSockets)
        for (final message in socket.sent)
          jsonDecode(message as String) as Map<String, dynamic>,
    ].where((m) => m.containsKey('side')).toList();
    expect(sent, hasLength(1), reason: 'exactly one order leaves the app');
    return sent.single;
  }

  Future<void> finish(WidgetTester tester) async {
    // Leave the confirm screen the way a user does (Back), so its one-at-a-
    // time guard is free for the next test.
    if (TradeConfirmOrders.isOpen) {
      Get.back<void>();
      await tester.pumpAndSettle();
    }
    Get.delete<WebSocketService>(force: true);
    const step = Duration(milliseconds: 100);
    for (var t = Duration.zero; t < const Duration(seconds: 16); t += step) {
      await tester.pump(step);
    }
    Get.closeAllSnackbars();
    await tester.pumpAndSettle();
  }

  Future<void> fill(WidgetTester tester, {String? qty, String? price}) async {
    if (price != null) {
      await tester.enterText(find.byKey(TradeOrderForm.priceFieldKey), price);
    }
    if (qty != null) {
      await tester.enterText(find.byKey(TradeOrderForm.qtyFieldKey), qty);
    }
    await tester.pump();
  }

  for (final c in _cases) {
    group(c.label, () {
      testWidgets('Buy: form → confirm → socket carries exactly the form', (
        tester,
      ) async {
        await resetApp(tester);
        home = setup(c);
        await pumpTrade(tester);
        expect(tester.takeException(), isNull);

        await fill(tester, qty: '120', price: '299.5');
        expect(find.text('Buy GP'), findsOneWidget);
        await tester.tap(find.text('Buy GP'));
        await tester.pumpAndSettle();
        expect(TradeConfirmOrders.isOpen, isTrue);

        await tester.tap(find.text('Confirm Order').last);
        final sent = await sentOrder(tester);
        expect(sent['side'], 'BUY');
        expect(sent['symbol'], 'GP');
        expect(sent['qty'], 120);
        expect(sent['price'], 299.5);
        expect(sent['order_book_id'], c.orderBookSent);
        expect(sent['exchange'], c.exchange);
        expect(sent['session'], c.session);
        expect(sent['cse_trader_code'], c.isCse ? 'CSE-TR9' : isNull);
        await finish(tester);
      });

      testWidgets('Sell: switch side, label follows, socket says SELL', (
        tester,
      ) async {
        await resetApp(tester);
        home = setup(c);
        await pumpTrade(tester);

        await tester.tap(find.text('Sell').first);
        await tester.pump();
        expect(find.text('Sell GP'), findsOneWidget);
        expect(find.text('Buy GP'), findsNothing);

        await fill(tester, qty: '50', price: '302');
        await tester.tap(find.text('Sell GP'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirm Order').last);
        final sent = await sentOrder(tester);
        expect(sent['side'], 'SELL');
        expect(sent['qty'], 50);
        expect(sent['price'], 302.0);
        expect(sent['exchange'], c.exchange);
        await finish(tester);
      });

      testWidgets('live ticks update the price card, never the typed order', (
        tester,
      ) async {
        await resetApp(tester);
        home = setup(c);
        await pumpTrade(tester);
        await fill(tester, qty: '250', price: '299.5');

        for (final last in [303.0, 305.25, 298.75]) {
          home.marketData = c.market.copyWith(last: last);
          home.update(['trade_ticker_data', 'market_depth']);
          await tester.pump(const Duration(milliseconds: 300));
        }

        expect(find.textContaining('298.75'), findsWidgets);
        expect(home.qtyTextEditField.text, '250');
        expect(home.tradPriceTextEditField.text, '299.5');
        expect(home.totalAmount, 250 * 299.5);
        expect(tester.takeException(), isNull);
      });

      testWidgets('market depth: shown from the right feed, row tap = price', (
        tester,
      ) async {
        await resetApp(tester);
        home = setup(c);
        setDepth(home);
        await pumpTrade(tester);

        expect(find.byType(AskRowItem), findsWidgets);
        expect(find.byType(BidRowItem), findsWidgets);

        await tester.tap(find.byType(AskRowItem).first);
        await tester.pump();
        expect(home.tradPriceTextEditField.text, '302.00');

        await tester.tap(find.byType(BidRowItem).first);
        await tester.pump();
        expect(home.tradPriceTextEditField.text, '300.00');
        expect(tester.takeException(), isNull);
      });

      for (final type in ['Market', 'Market At Best']) {
        for (final sell in [false, true]) {
          final side = sell ? 'Sell' : 'Buy';
          // Both Market & Market At Best use touchline depth price:
          // BUY -> Best Ask (302.0), SELL -> Best Bid (300.0).
          final expectedPrice = sell ? 300.0 : 302.0;
          testWidgets(
            '$type $side: no price input, expected ${side.toLowerCase()} price is sent',
            (tester) async {
              await resetApp(tester);
              home = setup(c);
              setDepth(home);
              await pumpTrade(tester);
              await fill(tester, price: '310');
              if (sell) await tester.tap(find.text('Sell').first);

              await tester.tap(find.text(type).first);
              await tester.pump();
              expect(home.selectOrderType, type);
              expect(find.byKey(TradeOrderForm.priceFieldKey), findsNothing);
              expect(find.text('Price (BDT)'), findsNothing);
              expect(
                find.byKey(const Key('trade_auto_price_banner')),
                findsOneWidget,
              );

              await fill(tester, qty: '10');
              expect(home.totalAmount, expectedPrice * 10);

              await tester.tap(find.text('$side GP'));
              await tester.pumpAndSettle();
              expect(TradeConfirmOrders.isOpen, isTrue);
              // Confirm page displays Price = 0 for Market / Market At Best,
              // exact Order Type, and Option 1 Estimated Amount.
              expect(find.text('0'), findsWidgets);
              expect(find.text(type), findsWidgets);
              expect(
                find.text((expectedPrice * 10).toStringAsFixed(2)),
                findsOneWidget,
              );

              await tester.tap(find.text('Confirm Order').last);
              final sent = await sentOrder(tester);
              expect(sent['side'], side.toUpperCase());
              expect(sent['price'], expectedPrice);
              expect(sent['order_type'], TradeMixin.orderTypePayloadValue(type));
              expect(sent['exchange'], c.exchange);
              expect(sent['order_book_id'], c.orderBookSent);
              await finish(tester);
            },
          );
        }
      }

      for (final sell in [false, true]) {
        testWidgets(
          'Market ${sell ? 'SELL' : 'BUY'} with an empty depth: price 0 is sent',
          (tester) async {
            await resetApp(tester);
            home = setup(c);
            setDepth(home, buyPrices: [], sellPrices: []);
            await pumpTrade(tester);
            if (sell) await tester.tap(find.text('Sell').first);
            await tester.tap(find.text('Market').first);
            await tester.pump();
            expect(find.byKey(TradeOrderForm.priceFieldKey), findsNothing);

            await fill(tester, qty: '10');
            await tester.tap(find.text('${sell ? 'Sell' : 'Buy'} GP'));
            await tester.pumpAndSettle();
            expect(
              TradeConfirmOrders.isOpen,
              isTrue,
              reason: 'no price needed',
            );
            expect(find.text('Market (TBD)'), findsOneWidget);
            expect(find.text('Est. Remaining Cash'), findsNothing);
            await tester.tap(find.text('Confirm Order').last);
            final sent = await sentOrder(tester);
            expect(sent['side'], sell ? 'SELL' : 'BUY');
            expect(sent['price'], 0.0);
            expect(sent['order_type'], 'MARKET');
            await finish(tester);
          },
        );
      }

      for (final sell in [false, true]) {
        testWidgets(
          'Market At Best ${sell ? 'SELL' : 'BUY'} with an empty depth: price 0 is sent',
          (tester) async {
            await resetApp(tester);
            home = setup(c);
            setDepth(home, buyPrices: [], sellPrices: []);
            await pumpTrade(tester);
            if (sell) await tester.tap(find.text('Sell').first);
            await tester.tap(find.text('Market At Best').first);
            await tester.pump();
            expect(find.byKey(TradeOrderForm.priceFieldKey), findsNothing);

            await fill(tester, qty: '10');
            await tester.tap(find.text('${sell ? 'Sell' : 'Buy'} GP'));
            await tester.pumpAndSettle();
            expect(TradeConfirmOrders.isOpen, isTrue);
            await tester.tap(find.text('Confirm Order').last);
            final sent = await sentOrder(tester);
            expect(sent['side'], sell ? 'SELL' : 'BUY');
            expect(sent['price'], 0.0);
            expect(sent['order_type'], 'MARKET_AT_BEST');
            await finish(tester);
          },
        );
      }

      testWidgets(
        'Market: depth moves on the confirm screen, shown price is sent',
        (tester) async {
          await resetApp(tester);
          home = setup(c);
          setDepth(home);
          await pumpTrade(tester);
          await tester.tap(find.text('Sell').first);
          await tester.tap(find.text('Market').first);
          await tester.pump();
          await fill(tester, qty: '10');
          await tester.tap(find.text('Sell GP'));
          await tester.pumpAndSettle();
          expect(find.text('0'), findsWidgets);
          expect(find.text('3000.00'), findsOneWidget);

          setDepth(home, buyPrices: [295, 294]);
          home.refreshMarketDepth();
          await tester.pump(const Duration(milliseconds: 300));

          await tester.tap(find.text('Confirm Order').last);
          final sent = await sentOrder(tester);
          expect(sent['side'], 'SELL');
          expect(sent['price'], 300.0);
          await finish(tester);
        },
      );

      testWidgets('Limit SELL keeps the price field and the typed price', (
        tester,
      ) async {
        await resetApp(tester);
        home = setup(c);
        setDepth(home);
        await pumpTrade(tester);
        await tester.tap(find.text('Sell').first);
        await tester.pump();
        expect(find.byKey(TradeOrderForm.priceFieldKey), findsOneWidget);
        await fill(tester, qty: '10', price: '305');
        await tester.tap(find.text('Sell GP'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirm Order').last);
        final sent = await sentOrder(tester);
        expect(sent['price'], 305.0);
        expect(sent['order_type'], 'LIMIT');
        await finish(tester);
      });

      testWidgets('Limit BUY / SELL ignore the depth: typed price is sent', (
        tester,
      ) async {
        await resetApp(tester);
        home = setup(c);
        setDepth(home);
        await pumpTrade(tester);
        expect(find.byKey(TradeOrderForm.priceFieldKey), findsOneWidget);
        expect(find.text('Price (BDT)'), findsOneWidget);
        await fill(tester, qty: '10', price: '299.5');
        await tester.tap(find.text('Buy GP'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Confirm Order').last);
        final sent = await sentOrder(tester);
        expect(sent['price'], 299.5);
        expect(sent['order_type'], 'LIMIT');
        await finish(tester);
      });

      testWidgets('Market ⇄ Limit and Buy ⇄ Sell: input and value follow', (
        tester,
      ) async {
        await resetApp(tester);
        home = setup(c);
        setDepth(home);
        await pumpTrade(tester);
        await fill(tester, qty: '10', price: '310');
        expect(home.totalAmount, 3100);

        await tester.tap(find.text('Market').first);
        await tester.pump();
        expect(find.byKey(TradeOrderForm.priceFieldKey), findsNothing);
        expect(home.totalAmount, 3020, reason: 'BUY Market = best ask');

        await tester.tap(find.text('Market At Best').first);
        await tester.pump();
        expect(home.totalAmount, 3020, reason: 'Market At Best BUY = best ask');

        await tester.tap(find.text('Sell').first);
        await tester.pump();
        expect(find.byKey(TradeOrderForm.priceFieldKey), findsNothing);
        expect(home.totalAmount, 3000, reason: 'best sell');

        await tester.tap(find.text('Limit').first);
        await tester.pump();
        expect(find.byKey(TradeOrderForm.priceFieldKey), findsOneWidget);
        expect(home.tradPriceTextEditField.text, '310', reason: 'kept');
        expect(home.totalAmount, 3100);
        expect(tester.takeException(), isNull);
      });

      testWidgets('Market At Best: live depth moves the order value', (
        tester,
      ) async {
        await resetApp(tester);
        home = setup(c);
        setDepth(home);
        await pumpTrade(tester);
        await tester.tap(find.text('Market At Best').first);
        await tester.pump();
        await fill(tester, qty: '10');
        expect(home.totalAmount, 3020);

        setDepth(home, sellPrices: [304, 303.5]);
        home.refreshMarketDepth();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.pump(const Duration(milliseconds: 300));
        expect(home.totalAmount, 3035);
        expect(tester.takeException(), isNull);
      });

      testWidgets('best BUY / SELL price from the depth (printed)', (
        tester,
      ) async {
        await resetApp(tester);
        home = setup(c);
        // Unsorted on purpose: best buy = lowest ask, best sell = highest bid.
        setDepth(
          home,
          buyPrices: [298, 300.5, 0, 299],
          sellPrices: [303, 302.5],
        );
        await pumpTrade(tester);
        expect(home.bestBuyPrice, 302.5);
        expect(home.bestSellPrice, 300.5);
      });

      testWidgets('best prices with an empty depth are null', (tester) async {
        await resetApp(tester);
        home = setup(c);
        setDepth(home, buyPrices: [], sellPrices: []);
        await pumpTrade(tester);
        expect(home.bestBuyPrice, isNull);
        expect(home.bestSellPrice, isNull);
      });

      testWidgets('layout: Market on a 320 px phone, 1.5x font', (
        tester,
      ) async {
        await resetApp(tester);
        home = setup(c);
        setDepth(home);
        await pumpTrade(tester, size: const Size(320, 640), textScale: 1.5);
        await tester.tap(find.text('Market').first);
        await tester.pump();
        expect(find.byKey(TradeOrderForm.priceFieldKey), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('DSE | CSE switch only on a house with both exchanges', (
        tester,
      ) async {
        await resetApp(tester);
        home = setup(c);
        await pumpTrade(tester);
        final switcherText = find.descendant(
          of: find.byType(ExchangeSwitcher),
          matching: find.text('CSE'),
        );
        expect(
          switcherText,
          c.mode == ExchangeMode.dseAndCse ? findsWidgets : findsNothing,
        );
      });

      testWidgets('invalid orders stop before the confirm screen', (
        tester,
      ) async {
        await resetApp(tester);
        home = setup(c);
        await pumpTrade(tester);

        Future<void> expectBlocked(String message) async {
          await tester.tap(find.text('Buy GP'));
          await tester.pump(const Duration(milliseconds: 200));
          expect(TradeConfirmOrders.isOpen, isFalse, reason: message);
          expect(find.text(message), findsOneWidget);
          Get.closeAllSnackbars();
          Helpers.resetErrorSnackbar();
          await tester.pump(const Duration(seconds: 4));
          await tester.pumpAndSettle();
        }

        await fill(tester, qty: '', price: '301.5');
        await expectBlocked('Input qty');

        await fill(tester, qty: '0');
        await expectBlocked('Input qty');

        await fill(tester, qty: '10', price: '0');
        await expectBlocked('Input price');

        await fill(tester, qty: '10', price: '301.5');
        await tester.enterText(
          find.byKey(TradeOrderForm.disclosedQtyFieldKey),
          '20',
        );
        await tester.pump();
        await expectBlocked('Qty. cannot be less than Disclosed Qty. (20)');
        // Nothing that looks like an order went out on any socket.
        for (final socket in sockets) {
          for (final message in socket.sent) {
            expect('$message', isNot(contains('"side"')));
          }
        }
      });

      for (final layout in [
        (
          name: '320 px phone, 1.5x font',
          size: const Size(320, 640),
          scale: 1.5,
          dark: false,
        ),
        (
          name: '320 px phone, dark',
          size: const Size(320, 640),
          scale: 1.0,
          dark: true,
        ),
        (
          name: 'tablet landscape',
          size: const Size(1180, 820),
          scale: 1.0,
          dark: false,
        ),
      ]) {
        testWidgets(
          'layout: ${layout.name}, depth + advanced open: no overflow',
          (tester) async {
            await resetApp(tester);
            home = setup(c);
            setDepth(home);
            await pumpTrade(
              tester,
              size: layout.size,
              textScale: layout.scale,
              themeMode: layout.dark ? ThemeMode.dark : ThemeMode.light,
            );
            await tester.tap(find.text('Advanced options'));
            await tester.pump(const Duration(milliseconds: 300));
            await tester.drag(
              find.byType(CustomScrollView),
              const Offset(0, -600),
            );
            await tester.pump(const Duration(milliseconds: 300));
            expect(tester.takeException(), isNull);
            expect(find.byType(TradeOrderBar), findsOneWidget);
          },
        );
      }

      testWidgets('no instrument: empty state, no order bar, no crash', (
        tester,
      ) async {
        await resetApp(tester);
        home = setup(c, market: const MarketModel());
        await pumpTrade(tester);
        expect(find.byType(SelectInstrumentEmptyState), findsOneWidget);
        expect(find.byType(TradeOrderBar), findsNothing);
        expect(tester.takeException(), isNull);
      });

      testWidgets('balance not loaded yet: page still works', (tester) async {
        await resetApp(tester);
        home = setup(c, balance: false);
        await pumpTrade(tester);
        expect(find.byType(TradeOrderForm), findsOneWidget);
        expect(find.text('Buy GP'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    });
  }

  testWidgets('dseAndCse: switching DSE → CSE sends the next order to CSE', (
    tester,
  ) async {
    await resetApp(tester);
    home = setup(_cases[2]);
    await pumpTrade(tester);
    expect(home.orderExchange, 'DSE');

    Get.find<ExchangeService>().select(
      StockExchange.cse,
      scope: ExchangeScope.quoteTrade,
    );
    home.marketData = _cseGp;
    home.update(['trade_root']);
    await tester.pump(const Duration(milliseconds: 100));
    expect(home.orderExchange, 'CSE');

    await fill(tester, qty: '10', price: '301.5');
    await tester.tap(find.text('Buy GP'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm Order').last);
    final sent = await sentOrder(tester);
    expect(sent['exchange'], 'CSE');
    expect(sent['session'], 'CSE_SESSION_FEED');
    expect(sent['order_book_id'], 101001288);
    expect(sent['cse_trader_code'], 'CSE-TR9');
    await finish(tester);
  });
}
