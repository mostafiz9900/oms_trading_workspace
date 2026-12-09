import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/watchlist/controllers/watchlist_controller.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/fake_storage.dart';
import '../../helpers/test_env.dart';

class _FakeHomeRepository implements HomeRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _CountingWatchListController extends WatchListController {
  int filterCalls = 0;

  @override
  void applyFilters() {
    filterCalls++;
    super.applyFilters();
  }
}

void main() {
  setUpAll(() async {
    await initTestStorage();
    initTestAppConfig();
  });

  setUp(() async {
    await clearTestStorage();
    initTestAppConfig();
  });

  tearDown(() {
    Get.reset();
    initTestAppConfig();
  });

  group('Phase 1 runtime optimizations', () {
    testWidgets(
      'WatchListController debounces rapid search typing and clears immediately',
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
        home.marketList.assignAll(const [
          MarketModel(
            orderBook: 1,
            shortName: 'GP',
            group: 'PUBLIC',
            board: 'Main Board',
          ),
          MarketModel(
            orderBook: 2,
            shortName: 'SQURPHARMA',
            group: 'PUBLIC',
            board: 'Main Board',
          ),
          MarketModel(
            orderBook: 3,
            shortName: 'BRACBANK',
            group: 'PUBLIC',
            board: 'Main Board',
          ),
        ]);

        final watch = Get.put<WatchListController>(
          _CountingWatchListController(),
        ) as _CountingWatchListController;
        await tester.pump();
        watch.filterCalls = 0;

        // Rapid keystrokes coalesce into a single filter pass.
        watch.searchController.text = 'S';
        watch.searchController.text = 'SQ';
        watch.searchController.text = 'SQU';
        expect(
          watch.filterCalls,
          0,
          reason: 'typing should wait for debounce window',
        );

        await tester.pump(WatchListController.searchDebounceDuration);
        expect(watch.filterCalls, 1);
        expect(watch.filteredItems.map((e) => e.shortName), ['SQURPHARMA']);

        // Clearing search runs immediately without waiting for debounce.
        watch.searchController.text = '';
        expect(watch.filterCalls, 2);
        expect(watch.filteredItems.length, 3);

        Get.delete<WatchListController>(force: true);
        Get.delete<HomeController>(force: true);
        Get.delete<WebSocketService>(force: true);
        await tester.pump(const Duration(seconds: 6));
      },
    );

    testWidgets(
      'market ticks skip off-tab Watchlist and analytics work and flush on tab visit',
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
              return ch;
            },
            onlineChanges: const Stream.empty(),
          ),
        );

        await tester.pumpWidget(const GetMaterialApp(home: Scaffold()));
        final home = Get.put<HomeController>(
          HomeController(homeRepository: repo),
        );
        final watch = Get.put<WatchListController>(
          _CountingWatchListController(),
        ) as _CountingWatchListController;
        await tester.pump();

        final marketSocket = sockets.firstWhere(
          (s) => s.uri.toString().endsWith('/market'),
        );
        marketSocket.open();
        await tester.pump();

        // Initial snapshot loads while on Market (tab 0).
        marketSocket.serverSends(
          '{"ob": 101, "sn": "GP", "g": "PUBLIC", "b": "Main Board", "s": "Telecom", "lp": 250, "c": 240, "chg": 10}',
        );
        await tester.pump(const Duration(milliseconds: 600));

        // Move to Trade tab (5) and reset counters.
        home.currentIndex = 5;
        final chartBefore = home.chartData;
        watch.filterCalls = 0;

        // Send a new tick well after throttle windows while on Trade tab.
        await tester.pump(const Duration(seconds: 3));
        marketSocket.serverSends(
          '{"ob": 102, "sn": "BRACBANK", "g": "PUBLIC", "b": "Main Board", "s": "Bank", "lp": 50, "c": 48, "chg": 2}',
        );
        await tester.pump(const Duration(milliseconds: 600));

        expect(
          watch.filterCalls,
          0,
          reason: 'Watchlist must not filter while hidden on Trade tab',
        );
        expect(
          identical(home.chartData, chartBefore),
          isTrue,
          reason: 'Market analytics must defer while hidden on Trade tab',
        );

        // Switching to Watchlist (tab 2) flushes the deferred Watchlist filter.
        home.changeCurrentIndex(2);
        await tester.pump();
        expect(watch.filterCalls, 1);
        expect(
          watch.filteredItems.map((e) => e.shortName),
          containsAll(['GP', 'BRACBANK']),
        );

        // Switching back to Market (tab 0) flushes the deferred analytics.
        home.changeCurrentIndex(0);
        await tester.pump();
        expect(identical(home.chartData, chartBefore), isFalse);

        Get.delete<WatchListController>(force: true);
        Get.delete<HomeController>(force: true);
        Get.delete<WebSocketService>(force: true);
        await tester.pump(const Duration(seconds: 6));
      },
    );
  });
}
