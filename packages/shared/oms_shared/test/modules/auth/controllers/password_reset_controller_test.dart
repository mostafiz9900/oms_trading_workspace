import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/core/values/biometric_config.dart';
import 'package:oms_shared/app/core/values/storage.dart';
import 'package:oms_shared/app/data/models/biometric_account.dart';
import 'package:oms_shared/app/data/repositories/home_repository.dart';
import 'package:oms_shared/app/data/services/device_integrity.dart';
import 'package:oms_shared/app/data/services/storage_service.dart';
import 'package:oms_shared/app/modules/auth/controllers/biometric_controller.dart';
import 'package:oms_shared/app/modules/auth/controllers/password_reset_controller.dart';
import 'package:oms_shared/app/routes/app_routes.dart';
import 'package:trading_core/trading_core.dart';

import '../../../helpers/fake_biometric_key_store.dart';
import '../../../helpers/fake_storage.dart';
import '../../../helpers/test_env.dart';

class _FakeHomeRepo implements HomeRepository {
  final calls = <String>[];
  bool failRevoke = false;
  bool failLogout = false;

  @override
  Future<ApiResponse<dynamic>> changePassword(
    String oldPassword,
    String newPassword,
  ) async {
    calls.add('changePassword');
    return ApiResponse.success('Password updated');
  }

  @override
  Future<ApiResponse<String>?> biometricActive(
    String? bioToken,
    bool isActive,
  ) async {
    calls.add('biometricActive($bioToken,$isActive)');
    if (failRevoke) throw Exception('network blip');
    return ApiResponse.success('ok');
  }

  @override
  Future<ApiResponse<dynamic>> logout() async {
    calls.add('logout');
    if (failLogout) throw Exception('network blip');
    return ApiResponse.success(true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _FakeHomeRepo repo;
  late FakeBiometricKeyStore store;

  setUpAll(() async {
    await initTestStorage();
    initTestAppConfig();
  });

  setUp(() async {
    await clearTestStorage();
    BiometricConfig.secureMultiAccount = true;
    await StorageService.save('biometric_v2_installed', 'true');
    await StorageService.save(StorageConstants.token, 'jwt-access');
    await StorageService.save(StorageConstants.refreshToken, 'jwt-refresh');
    await StorageService.saveMap(StorageConstants.userInfo, {
      'id': 7,
      'username': 'client7',
      'email': 'client7@example.com',
      'user_detail': {'bo_id': '1201950000000007'},
    });
    DeviceIntegrity.reset(check: () async => false);
    repo = _FakeHomeRepo();
    store = FakeBiometricKeyStore();
  });

  tearDown(() {
    Get.reset();
    DeviceIntegrity.reset();
  });

  Future<void> drainSnackbars(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    Get.closeAllSnackbars();
    await tester.pumpAndSettle();
  }

  testWidgets(
    'changePassword revokes server biometric key, logs out server, and clears local session (SEC-H3)',
    (tester) async {
      await tester.pumpWidget(
        GetMaterialApp(
          initialRoute: '/',
          getPages: [
            GetPage(name: '/', page: () => const Scaffold()),
            GetPage(name: Routes.LOGIN, page: () => const Scaffold()),
          ],
        ),
      );
      final bio = Get.put<BiometricController>(
        BiometricController(keyStore: store, wipeOnFreshInstall: false),
        tag: 'biometric_Con',
      );
      final slot = await bio.storeKey('k7', reason: 'setup');
      await bio.saveAccount(
        BiometricAccount(
          boId: '1201950000000007',
          slot: slot,
          email: 'client7@example.com',
        ),
      );

      final ctrl = Get.put(PasswordResetController(repo));
      ctrl.oldPasswordController.text = 'OldPass1!';
      ctrl.passwordController.text = 'NewPass1!';
      ctrl.confirmPasswordController.text = 'NewPass1!';

      await ctrl.changePassword();
      await tester.pumpAndSettle();

      expect(repo.calls, [
        'changePassword',
        'biometricActive(null,false)',
        'logout',
      ]);
      expect(bio.accounts, isEmpty);
      expect(store.keys, isEmpty);
      expect(await StorageService.read(StorageConstants.token), isNull);
      expect(await StorageService.read(StorageConstants.refreshToken), isNull);
      expect(StorageService.getMap(StorageConstants.userInfo), isNull);
      await drainSnackbars(tester);
    },
  );

  testWidgets(
    'changePassword still clears local session when server revoke/logout fails',
    (tester) async {
      repo
        ..failRevoke = true
        ..failLogout = true;
      await tester.pumpWidget(
        GetMaterialApp(
          initialRoute: '/',
          getPages: [
            GetPage(name: '/', page: () => const Scaffold()),
            GetPage(name: Routes.LOGIN, page: () => const Scaffold()),
          ],
        ),
      );
      final ctrl = Get.put(PasswordResetController(repo));
      ctrl.oldPasswordController.text = 'OldPass1!';
      ctrl.passwordController.text = 'NewPass1!';
      ctrl.confirmPasswordController.text = 'NewPass1!';

      await ctrl.changePassword();
      await tester.pumpAndSettle();

      expect(await StorageService.read(StorageConstants.token), isNull);
      expect(StorageService.getMap(StorageConstants.userInfo), isNull);
      await drainSnackbars(tester);
    },
  );
}
