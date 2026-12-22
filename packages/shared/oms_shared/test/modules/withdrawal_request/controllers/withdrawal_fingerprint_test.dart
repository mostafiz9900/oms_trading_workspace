import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/core/values/biometric_config.dart';
import 'package:oms_shared/app/core/values/storage.dart';
import 'package:oms_shared/app/data/models/request/withdraw_request.dart';
import 'package:oms_shared/app/data/models/response/user_balance.dart';
import 'package:oms_shared/app/data/models/response/user_profile.dart';
import 'package:oms_shared/app/data/models/response/withdraw_model.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/biometric_key_store.dart';
import 'package:oms_shared/app/data/services/device_integrity.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/data/services/storage_service.dart';
import 'package:oms_shared/app/modules/auth/controllers/biometric_controller.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/modules/withdrawal_request/controllers/withdrawal_request_controller.dart';
import 'package:oms_shared/app/routes/app_routes.dart';
import 'package:trading_core/trading_core.dart';

import '../../../helpers/fake_biometric_key_store.dart';
import '../../../helpers/fake_socket.dart';
import '../../../helpers/fake_storage.dart';
import '../../../helpers/test_env.dart';

class _Repo implements HomeRepository {
  final requests = <WithdrawRequest>[];

  @override
  Future<ApiResponse<String>> createWithdraw(
    WithdrawRequest requestData,
  ) async {
    requests.add(requestData);
    return ApiResponse.success('Withdraw request submitted');
  }

  @override
  Future<ApiResponse<List<WithdrawModel>>> getWithdrawList(
    String investorCode,
  ) async => ApiResponse.success(<WithdrawModel>[]);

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

  // Nothing was started (onInit skipped), so nothing to close; the real
  // onClose disposes fields onInit creates, after a delay.
  @override
  // ignore: must_call_super
  void onClose() {}
}

/// Money leaves the account only after a fingerprint (where the phone has
/// one).
void main() {
  late _Repo repo;
  late FakeBiometricKeyStore store;

  setUpAll(() async {
    await initTestStorage();
    initTestAppConfig();
  });
  setUp(() async {
    await clearTestStorage();
    BiometricConfig.secureMultiAccount = true;
    setTestNetwork('wifi');
    await StorageService.save('biometric_v2_installed', 'true');
    // Signed in (without a token Home's TokenController logs out and
    // replaces the routes mid-test).
    await StorageService.save(StorageConstants.token, 'user-token');
    await StorageService.save(StorageConstants.refreshToken, 'refresh');
    DeviceIntegrity.reset(check: () async => false);
    repo = _Repo();
    store = FakeBiometricKeyStore();
  });
  tearDown(() {
    Get.reset();
    DeviceIntegrity.reset();
  });

  /// The withdrawal form is its own route (success pops it).
  BuildContext form(WidgetTester tester) =>
      tester.element(find.byKey(const ValueKey('form')));

  Future<WithdrawalRequestController> open(WidgetTester tester) async {
    await tester.pumpWidget(
      GetMaterialApp(
        initialRoute: '/',
        getPages: [
          GetPage(name: '/', page: () => const Scaffold()),
          GetPage(name: Routes.LOGIN, page: () => const Scaffold()),
          GetPage(name: Routes.HOME, page: () => const Scaffold()),
        ],
      ),
    );
    Get.to<void>(() => const Scaffold(key: ValueKey('form')));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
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
      Get.put<BiometricController>(
        BiometricController(keyStore: store, wipeOnFreshInstall: false),
        tag: 'biometric_Con',
      );
      Get.put<HomeController>(_QuietHomeController(repo))
          .userInfo = UserProfile(
        userDetail: UserDetail(investorCode: 'C-1'),
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    Get.find<BiometricController>(tag: 'biometric_Con').isAvailable = true;
    // Not put: its onInit would load the withdrawal list.
    return WithdrawalRequestController()
      ..userBalance = UserBalance(amount: 5000)
      ..amountController.text = '1000'
      ..narrationController.text = 'rent';
  }

  Future<void> finish(WidgetTester tester) async {
    for (var i = 0; i < 50; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    Get.closeAllSnackbars();
    await tester.pumpAndSettle();
  }

  testWidgets('fingerprint confirmed: the request is sent', (tester) async {
    final c = await open(tester);

    await c.submitWithdrawRequest(form(tester));
    await tester.pump();

    expect(store.prompts, ['confirm']);
    expect(repo.requests.single.withdrawRequest, '1000');
    expect(c.isSubmitting, isFalse);
    await finish(tester);
  });

  testWidgets('fingerprint cancelled: nothing sent, button usable again', (
    tester,
  ) async {
    final c = await open(tester);
    store.failNext = BiometricFailure.cancelled;

    await c.submitWithdrawRequest(form(tester));
    await tester.pump();

    expect(repo.requests, isEmpty);
    expect(c.isSubmitting, isFalse);
    await finish(tester);
  });

  testWidgets('rooted device blocks withdrawal submission (SEC-H2)', (
    tester,
  ) async {
    DeviceIntegrity.reset(check: () async => true);
    final c = await open(tester);
    Get.find<BiometricController>(tag: 'biometric_Con').isAvailable = false;

    await c.submitWithdrawRequest(form(tester));
    await tester.pump();

    expect(store.prompts, isEmpty);
    expect(repo.requests, isEmpty);
    expect(c.isSubmitting, isFalse);
    await finish(tester);
  });

  testWidgets('unregistered BiometricController fails closed (SEC-H2)', (
    tester,
  ) async {
    final c = await open(tester);
    Get.delete<BiometricController>(tag: 'biometric_Con', force: true);

    await c.submitWithdrawRequest(form(tester));
    await tester.pump();

    expect(repo.requests, isEmpty);
    expect(c.isSubmitting, isFalse);
    await finish(tester);
  });

  testWidgets('previous flow (flag off): sent without a prompt', (
    tester,
  ) async {
    BiometricConfig.secureMultiAccount = false;
    final c = await open(tester);

    await c.submitWithdrawRequest(form(tester));
    await tester.pump();

    expect(store.prompts, isEmpty);
    expect(repo.requests, hasLength(1));
    BiometricConfig.secureMultiAccount = true;
    await finish(tester);
  });
}
