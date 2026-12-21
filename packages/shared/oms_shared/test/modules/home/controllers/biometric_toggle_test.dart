import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/core/values/storage.dart';
import 'package:oms_shared/app/data/models/response/user_profile.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/market_socket_service.dart';
import 'package:oms_shared/app/data/services/socket_db_service.dart';
import 'package:oms_shared/app/data/services/storage_service.dart';
import 'package:oms_shared/app/modules/auth/controllers/biometric_controller.dart';
import 'package:oms_shared/app/modules/home/controllers/home_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/companies_controller.dart';
import 'package:oms_shared/app/modules/market/controllers/market_index_controller.dart';
import 'package:oms_shared/app/routes/app_routes.dart';
import 'package:trading_core/trading_core.dart';

import '../../../helpers/fake_socket.dart';
import '../../../helpers/fake_storage.dart';
import '../../../helpers/test_env.dart';

/// The server accepts or refuses the biometric change; records the keys.
class _BiometricRepository implements HomeRepository {
  bool accept = false;
  int logoutCalls = 0;
  final sentKeys = <String?>[];

  @override
  Future<ApiResponse<String>?> biometricActive(
    String? bioToken,
    bool isActive,
  ) async {
    sentKeys.add(bioToken);
    return accept
        ? ApiResponse.success('Biometric successfully enabled')
        : ApiResponse.error('refused');
  }

  @override
  Future<ApiResponse<dynamic>> logout() async {
    logoutCalls++;
    return ApiResponse.success(null);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The fingerprint check passes (no local_auth plugin in tests).
class _PassingBiometric extends BiometricController {
  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  Future<bool> authenticate() async => true;
}

/// HomeController without onInit / onReady (they open every socket).
class _QuietHomeController extends HomeController {
  _QuietHomeController(HomeRepository repo) : super(homeRepository: repo) {
    // The order-form fields onInit creates (onClose disposes them).
    disclosedQtyTextEditField = TextEditingController();
    qtyTextEditField = TextEditingController();
    minQtyTextEditField = TextEditingController();
    tradPriceTextEditField = TextEditingController();
    tradePriceFocusNode = FocusNode();
  }

  @override
  // ignore: must_call_super
  void onInit() {}

  @override
  // ignore: must_call_super
  Future<void> onReady() async {}
}

void main() {
  late _BiometricRepository repo;
  late BiometricController bio;
  late HomeController home;

  setUpAll(() async {
    await initTestStorage();
    initTestAppConfig();
  });
  setUp(() async {
    await clearTestStorage();
    setTestNetwork('wifi');
    await StorageService.save(StorageConstants.token, 'user-token');
    await StorageService.save(StorageConstants.refreshToken, 'refresh');
    await StorageService.save(StorageConstants.deviceSecIdKey, 'device-key');
    repo = _BiometricRepository();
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
    // Same tag HomeController uses, so it gets this one.
    bio = Get.put<BiometricController>(
      _PassingBiometric(),
      tag: 'biometric_Con',
    );
    home = Get.put<HomeController>(_QuietHomeController(repo));
  });
  tearDown(Get.reset);

  // Let Home's delayed timers finish inside the test.
  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    Get.delete<HomeController>(force: true);
    await tester.pump(const Duration(seconds: 2));
  }

  testWidgets('enable refused by the server: still off, not logged out', (
    tester,
  ) async {
    await tester.pumpWidget(const GetMaterialApp(home: SizedBox.shrink()));
    expect(identical(home.bioCon, bio), isTrue);
    home.userInfo = UserProfile(id: 1, b: false);

    final ok = await home.enableDisableBiometric();

    expect(ok, isFalse);
    expect(await bio.isBiometricEnabled(), isFalse);
    expect(repo.logoutCalls, 0);
    expect(await StorageService.read(StorageConstants.token), 'user-token');
    expect(
      await StorageService.read(StorageConstants.deviceSecIdKey),
      'device-key',
      reason: 'refused: the old key stays',
    );
    await finish(tester);
  });

  testWidgets('enable accepted: a new key is registered and kept', (
    tester,
  ) async {
    await tester.pumpWidget(
      GetMaterialApp(
        initialRoute: '/',
        getPages: [
          GetPage(name: '/', page: () => const SizedBox.shrink()),
          GetPage(name: '/drawer', page: () => const SizedBox.shrink()),
          GetPage(name: Routes.LOGIN, page: () => const SizedBox.shrink()),
        ],
      ),
    );
    Get.toNamed('/drawer'); // biometricActive closes it with Get.back()
    await tester.pumpAndSettle();
    repo.accept = true;
    home.userInfo = UserProfile(id: 2, b: false);

    final ok = await home.enableDisableBiometric();
    await tester.pumpAndSettle();

    expect(ok, isTrue);
    final saved = await StorageService.read(StorageConstants.deviceSecIdKey);
    expect(saved, isNot('device-key'), reason: 'never the shared old key');
    expect(repo.sentKeys.single, saved, reason: 'the server got that key');
    expect(await bio.isBiometricEnabled(), isTrue);
    Get.closeAllSnackbars();
    await tester.pumpAndSettle();
    await finish(tester);
  });

  testWidgets('disable refused by the server: still on, not logged out', (
    tester,
  ) async {
    await tester.pumpWidget(const GetMaterialApp(home: SizedBox.shrink()));
    await bio.enableBiometric();
    home.userInfo = UserProfile(id: 1, b: true);

    final ok = await home.enableDisableBiometric();

    expect(ok, isFalse);
    expect(await bio.isBiometricEnabled(), isTrue);
    expect(repo.logoutCalls, 0);
    await finish(tester);
  });
}
