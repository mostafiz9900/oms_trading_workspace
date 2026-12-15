import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/data/models/response/historical_volume.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/models/response/position_response.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/repositories/market_chart_repository.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/portfolio/controllers/position_controller.dart';
import 'package:oms_shared/app/modules/portfolio/views/local_widgets/position_tab_widget.dart';
import 'package:oms_shared/app/modules/quote/controllers/historical_volume_controller.dart';
import 'package:oms_shared/app/modules/quote/views/local_widgets/price_table_tab_widget.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/fake_storage.dart';
import '../../helpers/test_env.dart';

class _FakeRepo implements HomeRepository, MarketChartRepository {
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

class _QuietPositionController extends PositionController {
  @override
  // ignore: must_call_super
  void onInit() {}
}

class _QuietHistoryController extends HistoricalVolumeController {
  _QuietHistoryController(MarketChartRepository repo) : super(repository: repo);

  @override
  // ignore: must_call_super
  void onInit() {}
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

  group('Phase 2 performance optimizations', () {
    test(
      'PositionController.getMarketData uses O(1) ISIN index and refreshes next microtask',
      () async {
        final repo = _FakeRepo();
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
        final home = Get.put<HomeController>(_QuietHomeController(repo));
        final positions = Get.put<PositionController>(
          _QuietPositionController(),
        );

        home.marketList.assignAll(const [
          MarketModel(
            orderBook: 1,
            shortName: 'GP',
            isinCode: 'BD0001GP0001',
            group: 'BLOCK',
            last: 999,
          ),
          MarketModel(
            orderBook: 2,
            shortName: 'GP',
            isinCode: ' BD0001GP0001 ',
            group: 'PUBLIC',
            last: 250,
          ),
        ]);

        expect(positions.getMarketData('BD0001GP0001').last, 250);
        expect(positions.getMarketData('UNKNOWN').orderBook, isNull);

        // Next microtask invalidates the per-turn index so direct feed updates
        // are always reflected immediately.
        await Future<void>.delayed(Duration.zero);
        home.marketList.assignAll(const [
          MarketModel(
            orderBook: 2,
            shortName: 'GP',
            isinCode: 'BD0001GP0001',
            group: 'PUBLIC',
            last: 265,
          ),
        ]);
        expect(positions.getMarketData('BD0001GP0001').last, 265);
      },
    );

    testWidgets(
      'PositionTabWidget uses SliverList in compact view and switches to All view cleanly',
      (tester) async {
        final repo = _FakeRepo();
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
        final home = Get.put<HomeController>(_QuietHomeController(repo));
        home.marketList.assignAll(const [
          MarketModel(
            orderBook: 101,
            shortName: 'GP',
            isinCode: 'ISIN-GP',
            group: 'PUBLIC',
            last: 260,
            reference: 250,
            d: 4.0,
          ),
          MarketModel(
            orderBook: 102,
            shortName: 'ROBI',
            isinCode: 'ISIN-ROBI',
            group: 'PUBLIC',
            last: 35,
            reference: 34,
            d: 2.9,
          ),
        ]);
        final positions = Get.put<PositionController>(
          _QuietPositionController(),
        );
        positions.positions = PositionResponse(
          data: [
            PositionModel(
              id: 1,
              securityCode: 'GP',
              isin: 'ISIN-GP',
              totalQty: 10,
              sellablePosition: 10,
              avgPrice: 240,
              totalCost: 2400,
            ),
            PositionModel(
              id: 2,
              securityCode: 'ROBI',
              isin: 'ISIN-ROBI',
              totalQty: 100,
              sellablePosition: 100,
              avgPrice: 30,
              totalCost: 3000,
            ),
          ],
        );

        await tester.binding.setSurfaceSize(const Size(400, 750));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        await tester.pumpWidget(
          const GetMaterialApp(
            builder: testLegacyMaterialBuilder,
            home: Scaffold(body: PositionTabWidget()),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('position_search_field')), findsOneWidget);
        expect(find.text('GP'), findsOneWidget);
        expect(find.text('ROBI'), findsOneWidget);
        // Compact view renders via SliverList directly inside CustomScrollView
        // (no nested shrinkWrap ListView).
        expect(find.byType(SliverList), findsOneWidget);
        expect(find.byType(ListView), findsNothing);

        // Switch to 'All' horizontal view (mode 0) cleanly.
        positions.selectedViewMode.value = 0;
        await tester.pumpAndSettle();
        expect(find.text('Weight %'), findsOneWidget);
        expect(find.byType(ListView), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('PriceTableTabWidget renders stats without GridView shrinkWrap', (
      tester,
    ) async {
      final repo = _FakeRepo();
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
      Get.put<HomeController>(_QuietHomeController(repo));
      final history = Get.put<HistoricalVolumeController>(
        _QuietHistoryController(repo),
      );
      history.allData = [
        HistoricalVolume(
          date: '2026-12-06',
          open: 100,
          high: 110,
          low: 98,
          close: 108,
          volume: 15000,
        ),
        HistoricalVolume(
          date: '2026-12-05',
          open: 95,
          high: 102,
          low: 94,
          close: 100,
          volume: 12000,
        ),
      ];
      history.filteredData = List.of(history.allData);

      await tester.binding.setSurfaceSize(const Size(420, 750));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const GetMaterialApp(
          builder: testLegacyMaterialBuilder,
          home: Scaffold(body: PriceTableTabWidget()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Avg Price'), findsOneWidget);
      expect(find.text('Change(%)'), findsOneWidget);
      expect(find.byType(GridView), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
