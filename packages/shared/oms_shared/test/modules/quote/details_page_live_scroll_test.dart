import 'dart:convert';

import 'package:broker_config/broker_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/core/utils/helpers/formatter_helper.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/cse_market_service.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/quote/views/local_widgets/quote_tab_widget.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/fake_storage.dart';
import '../../helpers/test_env.dart';

class _FakeHomeRepository implements HomeRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _cseMarketUrl = 'wss://cse.test/market';
const _cseDepthUrl = 'wss://cse.test/marketdepth';

String _tick(Object orderBook, num last) => jsonEncode({
  'ob': orderBook,
  'sn': 'GP',
  'ic': 'BD0001GP0001',
  'fn': 'Grameenphone Ltd.',
  'g': 'PUBLIC',
  'b': 'Main Board',
  's': 'Telecommunication',
  'lp': last,
  'rf': 300,
  'op': 301,
  'h': 330,
  'l': 299,
  'v': 125000,
});

/// 30 price levels a side: taller than the screen, so the depth list scrolls.
String _depth(Object orderBook, num best) {
  List<Map<String, num>> side(num start, num step) {
    var cq = 0;
    return [
      for (var i = 0; i < 30; i++)
        () {
          cq += 100 + i;
          return {'p': start + step * i, 'q': 100 + i, 'o': 1 + i, 'cq': cq};
        }(),
    ];
  }

  return jsonEncode({
    '$orderBook': {'buy': side(best, -0.1), 'sell': side(best + 0.1, 0.1)},
  });
}

/// The Details tab (Quote → Details) with live ticks and scrolling, for a
/// DSE-only, a CSE-only and a DSE + CSE house.
void main() {
  late List<FakeChannel> sockets;
  late HomeController home;

  setUpAll(initTestStorage);
  setUp(() async {
    await clearTestStorage();
    sockets = [];
  });
  tearDown(() {
    Get.reset();
    initTestAppConfig();
  });

  FakeChannel socketAt(String url) =>
      sockets.lastWhere((s) => s.uri.toString() == url);

  Finder priceText(num price) => find.textContaining(
    NumberFormatter.bdFormat(price.toDouble()),
    findRichText: true,
  );

  NestedScrollViewState nested(WidgetTester tester) =>
      tester.state<NestedScrollViewState>(find.byType(NestedScrollView));

  /// Socket events arrive as microtasks; the market list flushes every
  /// 500 ms, the CSE feed every [CseMarketService.flushInterval].
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
  }

  /// Sends to the feed the Details tab reads for [mode] / [onCse].
  late void Function(String) sendTick;
  late void Function(String) sendDepth;
  late Object orderBook;

  Future<void> start(
    WidgetTester tester,
    ExchangeMode mode, {
    bool onCse = false,
    Size size = const Size(390, 844),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    initTestAppConfig(
      exchangeMode: mode,
      extra: const {
        'OMS_CSE_SOCKET_MARKET_URL': _cseMarketUrl,
        'OMS_CSE_SOCKET_MARKET_DEPTH_URL': _cseDepthUrl,
      },
    );
    final repo = _FakeHomeRepository();
    Get.put<HomeRepository>(repo);
    final exchange = Get.put(ExchangeService());
    Get.put(MarketSocketService());
    Get.put(CompaniesController());
    Get.put(MarketIndexController(repo));
    Get.put(
      WebSocketService(
        connector: (uri) => (sockets..add(FakeChannel(uri))).last,
        onlineChanges: const Stream.empty(),
      ),
    );
    Get.put<CseMarketService>(CseMarketService());
    final show = ValueNotifier(false);
    addTearDown(show.dispose);
    await tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder<bool>(
            valueListenable: show,
            builder: (_, visible, _) =>
                visible ? const QuoteTabWidget() : const SizedBox(),
          ),
        ),
      ),
    );
    home = Get.put<HomeController>(HomeController(homeRepository: repo));
    home.currentIndex = 1; // Details tab
    await tester.pump();

    if (onCse) {
      exchange.select(StockExchange.cse);
      await tester.pump();
      final cse = Get.find<CseMarketService>();
      final market = socketAt(_cseMarketUrl)..open();
      socketAt(_cseDepthUrl).open();
      await tester.pump();
      orderBook = 7;
      sendTick = market.serverSends;
      sendDepth = cse.onDepthMessage;
      cse.sendDepth('subscribe', 7);
    } else {
      // A CSE-only house reads CSE on Home's own sockets (CSE URLs).
      final cseOnly = mode == ExchangeMode.cseOnly;
      final market = socketAt(
        cseOnly ? _cseMarketUrl : '${testSocketBaseUrl}market',
      )..open();
      final depth = socketAt(
        cseOnly ? _cseDepthUrl : '${testSocketBaseUrl}depth',
      )..open();
      await tester.pump();
      orderBook = 101;
      sendTick = market.serverSends;
      sendDepth = depth.serverSends;
    }

    sendTick(_tick(orderBook, 310));
    await settle(tester);
    home.marketData = home.shownMarket.quotes.firstWhere(
      (q) => q.orderBook == orderBook,
    );
    show.value = true;
    await tester.pump();
    sendDepth(_depth(orderBook, 310));
    await settle(tester);
  }

  Future<void> finish(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    Get.delete<HomeController>(force: true);
    Get.delete<WebSocketService>(force: true);
    await tester.pump(const Duration(seconds: 6));
  }

  final houses = <(String, ExchangeMode, bool)>[
    ('dseOnly', ExchangeMode.dseOnly, false),
    ('cseOnly', ExchangeMode.cseOnly, false),
    ('dseAndCse on DSE', ExchangeMode.dseAndCse, false),
    ('dseAndCse on CSE', ExchangeMode.dseAndCse, true),
  ];

  for (final (name, mode, onCse) in houses) {
    group(name, () {
      testWidgets('live tick updates the price; depth panel shows the book', (
        tester,
      ) async {
        await start(tester, mode, onCse: onCse);
        expect(priceText(310), findsWidgets);
        expect(find.text('Market Depth'), findsOneWidget);
        expect(home.shownMarket.buys, hasLength(30));

        sendTick(_tick(orderBook, 315.5));
        await settle(tester);
        expect(home.marketData.last, 315.5);
        expect(priceText(315.5), findsWidgets, reason: 'LTP is live');
        await finish(tester);
      });

      testWidgets(
        'scrolled down: tab bar stays pinned, live ticks do not move the page',
        (tester) async {
          await start(tester, mode, onCse: onCse);
          final tabTopBefore = tester.getTopLeft(find.text('Market Depth')).dy;

          // Scroll the whole page up: the header goes away, tabs pin on top.
          await tester.drag(
            find.byType(NestedScrollView),
            const Offset(0, -900),
          );
          await tester.pumpAndSettle();
          final outer = nested(tester).outerController.offset;
          expect(outer, greaterThan(0));
          final pinnedTop = tester.getTopLeft(find.text('Market Depth')).dy;
          expect(pinnedTop, lessThan(tabTopBefore));
          expect(pinnedTop, lessThan(60), reason: 'tab bar pinned at the top');

          // A burst of live price + depth ticks while scrolled.
          for (var i = 1; i <= 8; i++) {
            sendTick(_tick(orderBook, 310 + i));
            sendDepth(_depth(orderBook, 310 + i));
          }
          await settle(tester);

          expect(nested(tester).outerController.offset, outer);
          expect(tester.getTopLeft(find.text('Market Depth')).dy, pinnedTop);
          expect(home.marketData.last, 318);
          expect(home.shownMarket.buys.first.p, 318);

          // Back to the top: the header shows the latest price.
          await tester.drag(
            find.byType(NestedScrollView),
            const Offset(0, 2000),
          );
          await tester.pumpAndSettle();
          expect(nested(tester).outerController.offset, 0);
          expect(priceText(318), findsWidgets);
          await finish(tester);
        },
      );

      testWidgets(
        'depth list scroll is kept across live ticks and a tab round trip',
        (tester) async {
          await start(tester, mode, onCse: onCse);
          await tester.drag(
            find.byType(NestedScrollView),
            const Offset(0, -900),
          );
          await tester.pumpAndSettle();
          await tester.drag(
            find.byKey(const PageStorageKey<String>('market_depth_scroll')),
            const Offset(0, -200),
          );
          await tester.pumpAndSettle();
          final inner = nested(tester).innerController.offset;
          expect(inner, greaterThan(0), reason: 'depth list scrolled');

          for (var i = 1; i <= 5; i++) {
            sendDepth(_depth(orderBook, 320 + i));
          }
          await settle(tester);
          expect(
            nested(tester).innerController.offset,
            inner,
            reason: 'live depth does not jump the list',
          );

          // News and back to Market Depth.
          await tester.tap(find.text('News'));
          await tester.pumpAndSettle();
          expect(find.text('No news available at the moment'), findsOneWidget);
          sendDepth(_depth(orderBook, 330)); // arrives while on News
          await tester.pump();
          await tester.tap(find.text('Market Depth'));
          await tester.pumpAndSettle();
          expect(home.shownMarket.buys.first.p, 330);
          expect(
            nested(tester).innerController.offset,
            inner,
            reason: 'depth scroll position restored after the tab round trip',
          );
          // The book drawn is the one that came in while on News.
          await tester.drag(
            find.byKey(const PageStorageKey<String>('market_depth_scroll')),
            const Offset(0, 3000),
          );
          await tester.pumpAndSettle();
          expect(priceText(330), findsWidgets);
          expect(
            find.byKey(const PageStorageKey<String>('market_depth_scroll')),
            findsOneWidget,
          );
          await finish(tester);
        },
      );
    });
  }

  for (final (label, size, scale) in [
    ('small phone 320px @1.5x text', const Size(320, 640), 1.5),
    ('tablet 800px', const Size(800, 1280), 1.0),
  ]) {
    testWidgets('$label: scroll + live ticks without overflow', (tester) async {
      await start(tester, ExchangeMode.dseAndCse, size: size, textScale: scale);
      await tester.drag(find.byType(NestedScrollView), const Offset(0, -1500));
      await tester.pumpAndSettle();
      for (var i = 1; i <= 4; i++) {
        sendTick(_tick(orderBook, 400 + i * 111.25));
        sendDepth(_depth(orderBook, 400 + i * 111.25));
      }
      await settle(tester);
      await tester.drag(find.byType(NestedScrollView), const Offset(0, 3000));
      await tester.pumpAndSettle();
      expect(priceText(845), findsWidgets);
      await finish(tester);
    });
  }
}
