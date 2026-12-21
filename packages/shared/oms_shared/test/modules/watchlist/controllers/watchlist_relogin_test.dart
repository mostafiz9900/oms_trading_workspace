import 'package:broker_config/broker_config.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/data/models/response/market_model.dart';
import 'package:oms_shared/app/data/models/response/position_response.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/portfolio/controllers/position_controller.dart';
import 'package:oms_shared/app/modules/watchlist/controllers/watchlist_controller.dart';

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

/// Logout removes the Home route, so GetX deletes HomeController (it is in
/// HomeBinding); login builds a new one. WatchListController and
/// PositionController are put by the tab views, outside the binding, so
/// they live on: they must use the new HomeController, not the closed one.
void main() {
  late HomeRepository repo;

  setUpAll(initTestStorage);

  setUp(() async {
    await clearTestStorage();
    initTestAppConfig(exchangeMode: ExchangeMode.dseOnly);
  });

  /// App first, then the services (a new GetMaterialApp clears the registry).
  Future<HomeController> start(WidgetTester tester) async {
    await tester.pumpWidget(const GetMaterialApp(home: SizedBox.shrink()));
    repo = _FakeHomeRepository();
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
    return Get.put<HomeController>(_QuietHomeController(repo));
  }

  tearDown(Get.reset);

  /// Stop sockets and let their timers finish before the test ends.
  Future<void> finish(WidgetTester tester) async {
    if (Get.isRegistered<WatchListController>()) {
      Get.delete<WatchListController>(force: true);
    }
    if (Get.isRegistered<PositionController>()) {
      Get.delete<PositionController>(force: true);
    }
    Get.delete<HomeController>(force: true);
    Get.delete<WebSocketService>(force: true);
    await tester.pump(const Duration(seconds: 6));
  }

  /// Logout + login: the old HomeController is deleted, a new one is put.
  Future<HomeController> relogin(WidgetTester tester) async {
    Get.delete<HomeController>(force: true);
    await tester.pump();
    final fresh = Get.put<HomeController>(_QuietHomeController(repo));
    await tester.pump();
    return fresh;
  }

  testWidgets('watchlist tap after re-login opens Details on the new Home', (
    tester,
  ) async {
    final first = await start(tester);
    final watchlist = Get.put(WatchListController());
    expect(identical(watchlist.homeCon, first), isTrue);

    final second = await relogin(tester);
    expect(
      Get.find<WatchListController>(),
      same(watchlist),
      reason: 'the view keeps the registered controller',
    );
    expect(identical(watchlist.homeCon, second), isTrue);

    // What the list row's onTap does.
    const stock = MarketModel(orderBook: 101, shortName: 'GP');
    watchlist.homeCon.goBottomNabBarPage(
      1,
      stock.orderBook!,
      sourceScope: ExchangeScope.watchlist,
      selectedMarket: stock,
    );
    await tester.pump();

    expect(second.currentIndex, 1, reason: 'Details tab on the live Home');
    expect(second.marketData.shortName, 'GP');
    await finish(tester);
  });

  testWidgets('position controller follows the new Home after re-login', (
    tester,
  ) async {
    await start(tester);
    final position = Get.put(PositionController());
    await tester.pump();

    final second = await relogin(tester);
    expect(identical(position.homeCont, second), isTrue);
    await finish(tester);
  });

  testWidgets('logout drops the old account\'s holdings', (tester) async {
    await start(tester);
    final position = Get.put(PositionController());
    await tester.pump();
    position
      ..positions = PositionResponse(
        data: [PositionModel(securityCode: 'GP', sellablePosition: 500)],
      )
      ..isInitialized = true;
    const gp = MarketModel(orderBook: 101, shortName: 'GP');
    expect(position.saleableQtyFor(gp), 500);

    position.clearForLogout();

    expect(position.positions.data, isNull);
    expect(position.saleableQtyFor(gp), 0);
    expect(position.isInitialized, isFalse, reason: 'next login loads again');
    await finish(tester);
  });
}
