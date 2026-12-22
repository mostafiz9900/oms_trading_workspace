import '../../../core/utils/helpers/app_helper.dart';
import '../../../core/values/biometric_config.dart';
import '../../../core/values/storage.dart';
import '../../../data/models/response/user_profile.dart';
import '../../../data/services/session_cleanup.dart';
import '../../../data/services/storage_service.dart';
import 'biometric_controller.dart';
import '../../../data/repositories/home_repository.dart';
import '../../../routes/app_routes.dart';

import 'package:material_ui/material_ui.dart';
import 'package:getxify/getxify.dart';

import '../../../core/utils/helpers/log_helper.dart';

class PasswordResetController extends GetxController {
  final HomeRepository homeRepository;
  PasswordResetController(this.homeRepository);

  // 🚀 emailController এর বদলে oldPasswordController দেওয়া হলো
  // কারণ API তে oldPassword এবং password পাঠাতে হবে
  final oldPasswordController = TextEditingController();
  final passwordController = TextEditingController();
  final confirmPasswordController = TextEditingController();

  bool isLoading = false;
  bool oldPasswordVisible = false;
  bool passwordVisible = false;
  bool confirmPasswordVisible = false;
  final formKey = GlobalKey<FormState>();

  void toggleOldPassword() {
    oldPasswordVisible = !oldPasswordVisible;
    update();
  }

  void togglePassword() {
    passwordVisible = !passwordVisible;
    update();
  }

  void toggleConfirmPassword() {
    confirmPasswordVisible = !confirmPasswordVisible;
    update();
  }

  Future<void> changePassword() async {
    isLoading = true;
    update();

    try {
      var response = await homeRepository.changePassword(
        oldPasswordController.text,
        passwordController.text,
      );

      if (response.success) {
        isLoading = false; // 🚀 FIX: এখানে true ছিল, false করা হলো
        // Best-effort server-side revocation before clearing local tokens so
        // previously registered biometric keys and refresh tokens cannot be
        // reused after a password change (OWASP MASVS-AUTH SEC-H3).
        await _revokeServerSessionAndBiometric();
        await _turnOffFingerprintLogin();
        Helpers.snackBarForSuccess2(
          titleText: "Success",
          bodyText: "${response.data}",
        );
        FocusManager.instance.primaryFocus?.unfocus();
        await SessionCleanup.clearSession();
        Get.offAllNamed(Routes.LOGIN);
      } else {
        isLoading = false; // 🚀 FIX: এখানেও false করা হলো
        Helpers.snackbarForErorr2(
          titleText: "Error",
          bodyText: "${response.errorMessage}",
        );
      }
    } catch (e) {
      isLoading = false; // 🚀 FIX
      printLog('Change password error: $e');
      Helpers.snackbarForErorr2(
        titleText: "Exception",
        bodyText: "Something went wrong!",
      );
    }
    update();
  }

  /// Best-effort server-side revocation of biometric keys and refresh token
  /// immediately after password change succeeds. Network/API failures never
  /// block local session cleanup.
  Future<void> _revokeServerSessionAndBiometric() async {
    try {
      await homeRepository.biometricActive(null, false);
    } catch (e) {
      printLog('Change password biometric revoke failed: $e');
    }
    try {
      await homeRepository.logout();
    } catch (e) {
      printLog('Change password server logout failed: $e');
    }
  }

  /// New password: this account's fingerprint login must be turned on again
  /// (the server keeps old biometric keys after a password change).
  Future<void> _turnOffFingerprintLogin() async {
    if (!Get.isRegistered<BiometricController>(tag: 'biometric_Con')) {
      return;
    }
    final bioCon = Get.find<BiometricController>(tag: 'biometric_Con');
    final info = StorageService.getMap(StorageConstants.userInfo);
    if (info == null) return;
    final user = UserProfile.fromJson(info);
    if (BiometricConfig.secureMultiAccount) {
      final boId = user.userDetail?.boId ?? user.username;
      if (boId != null && boId.isNotEmpty) {
        await bioCon.removeAccount(boId);
      }
    }
    await bioCon.clearLegacyLogin(onlyIfOwnerId: user.id);
  }

  @override
  void onClose() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      oldPasswordController.dispose();
      passwordController.dispose();
      confirmPasswordController.dispose();
    });
    super.onClose();
  }
}
