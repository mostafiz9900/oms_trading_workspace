import 'package:broker_config/broker_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/data/services/market_feed_view.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/market/views/local_widgets/market_treemap.dart';

import '../../../../helpers/fake_socket.dart';
import '../../../../helpers/test_env.dart';

class _FakeRepo extends Fake implements HomeRepository {}

class _FakeFeed extends Fake implements MarketFeedView {
  _FakeFeed(this.quotes);

  @override
  final List<MarketModel> quotes;
}

class _FakeHomeController extends HomeController {
  _FakeHomeController(this.marketOverviewFeed)
    : super(homeRepository: _FakeRepo());

  @override
  final MarketFeedView marketOverviewFeed;

  final List<(int, Object?, ExchangeScope)> navCalls = [];
  final List<String> dividendCalls = [];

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
  void goBottomNabBarPage(
    int index,
    Object orderBookId, {
    MarketModel? selectedMarket,
    ExchangeScope sourceScope = ExchangeScope.market,
    StockExchange? targetExchange,
  }) {
    navCalls.add((index, orderBookId, sourceScope));
  }

  @override
  Future<void> loadComanyDividentEPS(String name) async {
    dividendCalls.add(name);
  }
}

List<MarketModel> _sampleQuotes() => [
  for (var i = 0; i < 12; i++)
    MarketModel(
      orderBook: 100 + i,
      shortName: 'BANK$i',
      ticker: 'BANK$i',
      sector: 'Bank ', // trailing whitespace verifies trim normalization
      group: 'PUBLIC',
      board: 'Main Board',
      val: 1000.0 + i * 100,
      chg: 1.5,
    ),
  for (var i = 0; i < 12; i++)
    MarketModel(
      orderBook: 200 + i,
      shortName: 'PHAR$i',
      ticker: 'PHAR$i',
      sector: 'Pharma',
      group: 'PUBLIC',
      board: 'Main Board',
      val: 900.0 + i * 100,
      chg: -1.2,
    ),
];

void main() {
  setUpAll(initTestAppConfig);
  tearDown(Get.reset);

  testWidgets(
    'tapping a stock in zoomed sector navigates to details and closes back to main map',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final repo = _FakeRepo();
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
      final fakeHome = _FakeHomeController(_FakeFeed(_sampleQuotes()));
      Get.put<HomeController>(fakeHome);

      await tester.pumpWidget(
        const GetMaterialApp(home: Scaffold(body: MarketMapWidget())),
      );
      await tester.pumpAndSettle();

      // Main map overview is shown initially.
      expect(find.text('Market Map Overview'), findsOneWidget);
      expect(find.text('Back'), findsNothing);

      // Tap a Bank stock tile to zoom into the Bank sector sub-section.
      await tester.tap(find.text('BANK11'));
      await tester.pumpAndSettle();

      expect(find.text('Bank'), findsOneWidget);
      expect(find.text('Back'), findsOneWidget);
      expect(fakeHome.navCalls, isEmpty);

      // Tap a stock inside the zoomed sub-section: navigates to Quote/Details
      // AND resets the sub-section back to Market Map Overview.
      await tester.tap(find.text('BANK11'));
      await tester.pumpAndSettle();

      expect(fakeHome.navCalls, [(1, 111, ExchangeScope.market)]);
      expect(fakeHome.dividendCalls, ['BANK11']);
      expect(find.text('Market Map Overview'), findsOneWidget);
      expect(find.text('Back'), findsNothing);
    },
  );
}
