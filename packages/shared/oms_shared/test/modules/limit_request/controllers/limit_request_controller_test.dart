import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/core/utils/helpers/app_helper.dart';
import 'package:oms_shared/app/data/models/response/user_profile.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/limit_request/controllers/limit_request_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';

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

void main() {
  setUpAll(() async {
    await initTestStorage();
    initTestAppConfig();
  });

  setUp(() async {
    await clearTestStorage();
    Helpers.resetErrorSnackbar();
    setTestNetwork('none');
    final repo = _FakeHomeRepository();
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
    Get.put<HomeController>(_QuietHomeController(repo)).userInfo = UserProfile(
      userDetail: UserDetail(investorCode: 'C-100'),
    );
  });

  tearDown(Get.reset);

  testWidgets('rejects invalid, zero, negative, and comma-formatted amounts', (
    tester,
  ) async {
    await tester.pumpWidget(
      const GetMaterialApp(home: Scaffold(key: ValueKey('host'))),
    );
    final ctx = tester.element(find.byKey(const ValueKey('host')));
    final controller = LimitRequestController();

    for (final invalid in ['', '   ', '0', '-500', '50,000', 'abc']) {
      Helpers.resetErrorSnackbar();
      controller.amountController.text = invalid;
      await controller.submitLimitRequest(ctx);
      expect(controller.isSubmitting, isFalse, reason: 'input: "$invalid"');
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      Get.closeAllSnackbars();
      await tester.pumpAndSettle();
    }
  });

  test('clearForm resets selectedMarket back to public', () {
    final controller = LimitRequestController();
    controller.selectedMarket = 'block';
    controller.amountController.text = '5000';
    controller.clearForm();
    expect(controller.selectedMarket, 'public');
    expect(controller.amountController.text, '');
  });
}
