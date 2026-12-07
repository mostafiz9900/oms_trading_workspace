import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/exchange_service.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/portfolio/controllers/position_controller.dart';
import 'package:oms_shared/app/modules/portfolio/views/portfolio_widget.dart';

import '../../helpers/fake_socket.dart';
import '../../helpers/fake_storage.dart';
import '../../helpers/test_env.dart';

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

class _QuietPositionController extends PositionController {
  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  // ignore: must_call_super
  void onReady() {}
}

void main() {
  setUpAll(initTestStorage);

  setUp(() async {
    await clearTestStorage();
    initTestAppConfig();
  });

  tearDown(() {
    Get.reset();
    initTestAppConfig();
  });

  testWidgets(
    'mounted PortfolioWidget switches from Position (0) to Order List (1) on portfolio_tab update',
    (tester) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(milliseconds: 1));
      Get.reset();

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
      final home = Get.put<HomeController>(_QuietHomeController(repo))
        ..currentTabIndexPortfolio = 0;
      Get.put<PositionController>(_QuietPositionController());

      await tester.binding.setSurfaceSize(const Size(600, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        const ProviderScope(
          child: GetMaterialApp(
            builder: testLegacyMaterialBuilder,
            home: PortfolioWidget(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 1));

      final tabBar = tester.widget<TabBar>(find.byType(TabBar));
      final controller = tabBar.controller!;
      expect(controller.index, 0, reason: 'starts on Position tab');

      // Simulate order submit success switching Portfolio to Order List tab (1).
      home.currentTabIndexPortfolio = 1;
      home.update(['portfolio_tab']);
      await tester.pump();

      expect(
        controller.index,
        1,
        reason: 'mounted PortfolioWidget must switch to Order List tab',
      );

      // Programmatic changeTabPortfolio also stays in sync.
      home.changeTabPortfolio(2);
      await tester.pump();
      expect(controller.index, 2);
    },
  );
}
