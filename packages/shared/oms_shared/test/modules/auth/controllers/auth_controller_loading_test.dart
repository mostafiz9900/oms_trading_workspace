import 'package:flutter_test/flutter_test.dart';
import 'package:getxify/getxify.dart';
import 'package:material_ui/material_ui.dart';
import 'package:oms_shared/app/core/utils/helpers/app_helper.dart';
import 'package:oms_shared/app/data/models/request/login_request.dart';
import 'package:oms_shared/app/data/models/response/user_profile.dart';
import 'package:oms_shared/app/data/repositories/auth_repository.dart';
import 'package:oms_shared/app/modules/auth/controllers/biometric_controller.dart';
import 'package:oms_shared/app/routes/app_routes.dart';
import 'package:trading_core/trading_core.dart';
import 'package:oms_shared/app/modules/auth/controllers/auth_controller.dart';

import '../../../helpers/fake_storage.dart';
import '../../../helpers/test_env.dart';

/// What the real repository does on a timeout: the provider returns a
/// response with a null body and the repository reads `res.body["message"]`,
/// which throws a NoSuchMethodError (an Error, not an Exception).
class _TimeoutRepository extends Fake implements AuthRepository {
  dynamic _nullBodyMessage() {
    const dynamic body = null;
    return body['message'];
  }

  @override
  Future<dynamic> register(String? boId) async => _nullBodyMessage();

  @override
  Future<dynamic> verifyOtp({
    String? boId,
    String? mediaType,
    String? email,
    String? otp,
  }) async => _nullBodyMessage();
}

/// Password login succeeds as [userId].
class _LoginRepository extends Fake implements AuthRepository {
  _LoginRepository(this.userId);
  final int userId;

  @override
  Future<ApiResponse<UserProfile>> login(LoginRequest data) async =>
      ApiResponse.success(UserProfile(id: userId));
}

void main() {
  setUpAll(initTestStorage);
  setUp(() {
    setTestNetwork('wifi');
    // Same message in back-to-back tests would count as a repeat tap.
    Helpers.resetErrorSnackbar();
  });
  tearDown(Get.reset);

  Future<AuthController> pump(WidgetTester tester) async {
    await tester.pumpWidget(const GetMaterialApp(home: SizedBox.shrink()));
    return AuthController(authRepository: _TimeoutRepository());
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> closeSnackbars(WidgetTester tester) async {
    Get.closeAllSnackbars();
    await tester.pumpAndSettle();
  }

  testWidgets('signup: server timeout stops the spinner and says so', (
    tester,
  ) async {
    final auth = await pump(tester);
    auth.registerBoIdController.text = '1201950000000001';

    auth.register();
    await settle(tester);

    expect(auth.isLoadingRegister, isFalse);
    expect(find.text('Server not responding. Please try again.'), findsOne);
    await closeSnackbars(tester);
  });

  testWidgets('OTP: server timeout stops the spinner', (tester) async {
    final auth = await pump(tester);
    auth.otpVerifyEditController.text = '123456';

    auth.verifyOtp();
    await settle(tester);

    expect(auth.verifyOtpLoading, isFalse);
    expect(find.text('Server not responding. Please try again.'), findsOne);
    await closeSnackbars(tester);
  });

  group('password login and the fingerprint login of another account', () {
    Future<BiometricController> loginAs(WidgetTester tester, int user) async {
      await tester.pumpWidget(
        GetMaterialApp(
          initialRoute: '/',
          getPages: [
            GetPage(name: '/', page: () => const SizedBox.shrink()),
            GetPage(name: Routes.HOME, page: () => const SizedBox.shrink()),
          ],
        ),
      );
      final auth = AuthController(authRepository: _LoginRepository(user));
      final bio = auth.bioCon;
      await bio.enableBiometric();
      await bio.rememberOwner(1); // user 1 enabled it on this phone
      auth.loginUserNameController.text = 'user';
      auth.loginPasswordController.text = 'secret';

      // login() waits 100 ms before leaving: advance the fake clock.
      auth.login();
      await settle(tester);
      return bio;
    }

    // User decision 2026-11-22: keep the other account's fingerprint login
    // (one person with two accounts on one phone).
    testWidgets('user 2 signs in: user 1 fingerprint login stays on', (
      tester,
    ) async {
      final bio = await loginAs(tester, 2);
      expect(await bio.isBiometricEnabled(), isTrue);
      await closeSnackbars(tester);
    });

    testWidgets('user 1 signs in: fingerprint stays on', (tester) async {
      final bio = await loginAs(tester, 1);
      expect(await bio.isBiometricEnabled(), isTrue);
      await closeSnackbars(tester);
    });
  });
}
