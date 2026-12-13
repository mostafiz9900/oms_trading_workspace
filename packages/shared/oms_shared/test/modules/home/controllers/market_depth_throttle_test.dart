import 'package:broker_config/broker_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/data/models/response/market_depth_model.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/cse_market_service.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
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

const _cseDepthUrl = 'wss://cse.test/marketdepth';
const _throttle = Duration(milliseconds: 250);

String _depth(int orderBook, num price) =>
    '{"$orderBook": {"buy": [{"p": $price, "q": 100}], '
    '"sell": [{"p": ${price + 1}, "q": 50}]}}';

/// Live depth ticks redraw the depth panel at most ~4×/s, always ending on
/// the latest book, for DSE-only, CSE-only and DSE+CSE houses.
void main() {
  late List<FakeChannel> sockets;
  late HomeController home;
  late int builds;

  setUpAll(initTestStorage);
  setUp(() async {
    await clearTestStorage();
    sockets = [];
    builds = 0;
  });
  tearDown(() {
    Get.reset();
    initTestAppConfig();
  });

  /// [depthSource] gives the buys the panel shows (DSE: Home, CSE: service).
  Future<void> start(
    WidgetTester tester,
    ExchangeMode mode, {
    required List<MarketDepthModel> Function() depthSource,
  }) async {
    initTestAppConfig(
      exchangeMode: mode,
      extra: const {
        'OMS_CSE_SOCKET_MARKET_URL': 'wss://cse.test/market',
        'OMS_CSE_SOCKET_MARKET_DEPTH_URL': _cseDepthUrl,
      },
    );
    final repo = _FakeHomeRepository();
    Get.put<HomeRepository>(repo);
    Get.put(ExchangeService());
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
    final showDepth = ValueNotifier(false);
    await tester.pumpWidget(
      GetMaterialApp(
        home: Scaffold(
          body: ValueListenableBuilder<bool>(
            valueListenable: showDepth,
            builder: (_, show, _) => !show
                ? const SizedBox()
                : GetBuilder<HomeController>(
                    id: 'market_depth',
                    builder: (_) {
                      builds++;
                      final buys = depthSource();
                      return Text(buys.isEmpty ? '-' : '${buys.first.p}');
                    },
                  ),
          ),
        ),
      ),
    );
    home = Get.put<HomeController>(HomeController(homeRepository: repo));
    await tester.pump();
    showDepth.value = true;
    await tester.pump();
    builds = 0;
  }

  Future<void> finish(WidgetTester tester) async {
    Get.delete<HomeController>(force: true);
    Get.delete<WebSocketService>(force: true);
    await tester.pump(const Duration(seconds: 6));
  }

  /// Socket events arrive as microtasks, so let them land, then draw.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump();
  }

  /// First tick drawn at once; a burst right after it is held back and
  /// drawn once, with the last price, after the throttle window.
  Future<void> expectBurstThrottled(
    WidgetTester tester,
    void Function(String message) send, {
    required int orderBook,
  }) async {
    send(_depth(orderBook, 1));
    await settle(tester);
    expect(builds, 1, reason: 'first tick drawn at once');
    expect(find.text('1.0'), findsOneWidget);

    for (var i = 2; i <= 10; i++) {
      send(_depth(orderBook, i));
    }
    await settle(tester);
    expect(builds, 1, reason: 'burst waits for the throttle window');
    expect(find.text('1.0'), findsOneWidget);

    await tester.pump(_throttle);
    await tester.pump();
    expect(builds, 2, reason: '9 ticks collapsed into one redraw');
    expect(find.text('10.0'), findsOneWidget, reason: 'ends on latest book');
  }

  // A CSE-only house reads CSE depth on Home's own depth socket (CSE URL).
  for (final (mode, url) in [
    (ExchangeMode.dseOnly, '${testSocketBaseUrl}depth'),
    (ExchangeMode.dseAndCse, '${testSocketBaseUrl}depth'),
    (ExchangeMode.cseOnly, _cseDepthUrl),
  ]) {
    testWidgets('${mode.name}: Home depth burst is throttled, ends on latest', (
      tester,
    ) async {
      await start(tester, mode, depthSource: () => home.buys);
      final depth = sockets.lastWhere((s) => s.uri.toString() == url)..open();
      await tester.pump();

      await expectBurstThrottled(tester, depth.serverSends, orderBook: 101);
      await finish(tester);
    });
  }

  // DSE + CSE house: CSE depth comes from CseMarketService's own socket.
  testWidgets('dseAndCse: CSE feed depth burst is throttled, ends on latest', (
    tester,
  ) async {
    CseMarketService cse() => Get.find<CseMarketService>();
    await start(tester, ExchangeMode.dseAndCse, depthSource: () => cse().buys);
    Get.find<ExchangeService>().select(StockExchange.cse);
    await tester.pump();
    expect(CseMarketService.isShown, isTrue);
    cse().sendDepth('subscribe', 7);
    builds = 0;

    await expectBurstThrottled(tester, cse().onDepthMessage, orderBook: 7);
    await finish(tester);
  });

  testWidgets('a new stock draws its first depth tick at once', (tester) async {
    await start(tester, ExchangeMode.dseOnly, depthSource: () => home.buys);
    final depth = sockets.lastWhere(
      (s) => s.uri.toString() == '${testSocketBaseUrl}depth',
    )..open();
    await tester.pump();

    depth.serverSends(_depth(101, 1));
    await settle(tester);
    depth.serverSends(_depth(101, 2)); // pending trailing redraw
    await settle(tester);
    expect(builds, 1);

    await home.manageMarketDepth(202); // user picks another stock
    await tester.pump();
    final before = builds;
    depth.serverSends(_depth(202, 55));
    await settle(tester);
    expect(builds, greaterThan(before), reason: 'no throttle wait');
    expect(find.text('55.0'), findsOneWidget);
    await finish(tester);
  });
}
