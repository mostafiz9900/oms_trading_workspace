import 'dart:async';

import 'package:email_validator/email_validator.dart';
import 'package:material_ui/material_ui.dart';
import 'package:getxify/getxify.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../../core/utils/functions/network_util.dart';
import '../../../core/utils/helpers/app_helper.dart';
import '../../../core/utils/helpers/log_helper.dart';
import '../../../core/values/storage.dart';
import '../../../data/models/request/login_request.dart';
import '../../../data/repositories/auth_repository.dart';
import '../../../data/services/storage_service.dart';
import '../../../data/services/session_cleanup.dart';
import '../../../data/services/session_timeout_service.dart';
import '../views/login_view.dart';
import '../../../routes/app_routes.dart';

import 'package:localization/localization.dart';

import '/app/modules/auth/views/otp_verify_screen.dart';
import '/app/modules/auth/views/reset_password_screen.dart';
import '/app/modules/auth/views/signup_verify.dart';
import '../../../data/models/response/forgot_password_model.dart';
import '../../../data/models/response/register_model.dart';
import '../../../data/models/response/select_media.dart';
import '../../../data/models/response/verify_boid.dart';
import '../../../data/models/response/verify_otp.dart';
import '../../../data/models/response/verify_selected_media.dart';
import '../views/signup_verify_otp.dart';
import '../views/signup_verify_input_media.dart';
import '../../../core/values/biometric_config.dart';
import '../../../data/models/biometric_account.dart';
import '../../../data/models/response/user_profile.dart';
import '../../../data/services/biometric_key_store.dart';
import 'biometric_controller.dart';
import 'token_controller.dart';

class AuthController extends GetxController {
  final AuthRepository authRepository;
  AuthController({required this.authRepository});

  static const _serverNotResponding =
      'Server not responding. Please try again.';

  static const _fieldDisposeDelay = Duration(seconds: 1);

  // ============= login ================================
  var timerCont = Get.put<TokenController>(TokenController());
  final GlobalKey<FormState> loginFormKey = GlobalKey<FormState>();
  final loginUserNameController = TextEditingController();
  final loginPasswordController = TextEditingController();
  final bioCon = Get.put(BiometricController(), tag: 'biometric_Con');

  bool isLoading = false;
  bool passwordVisible = false;
  bool isEnabled = false;
  bool rememberMe = false;

  @override
  void onInit() {
    super.onInit();
    Helpers.isBiometricEnabled().then((value) {
      isEnabled = value;
      update();
    });
    _loadRememberedUser();
  }

  Future<void> _loadRememberedUser() async {
    // Read saved data from StorageService
    final savedUser = await StorageService.read('saved_username');
    final remember = await StorageService.read('remember_me');
    if (remember == true && savedUser != null && savedUser.isNotEmpty) {
      loginUserNameController.text = savedUser;
      rememberMe = true;
    } else {
      rememberMe = false;
    }
  }

  void toggleRememberMe(bool? value) {
    rememberMe = value ?? false;
    update();
  }

  void _rememberedUserSave(String username) async {
    if (rememberMe) {
      await StorageService.save('saved_username', username);
      await StorageService.save('remember_me', true);
    } else {
      await StorageService.save('saved_username', '');
      await StorageService.save('remember_me', false);
    }
  }

  Future<dynamic> login() async {
    var loginInfo = LoginRequest(
      userName: loginUserNameController.text,
      password: loginPasswordController.text,
    );

    if (await NetworkUtil.checkInternetConnection()) {
      try {
        isLoading = true;
        update();

        var res = await authRepository.login(loginInfo);
        printLog('response;: data ');

        if (res.data != null) {
          printLog(res.data);
          printLog("res.data here it is");

          _rememberedUserSave(loginUserNameController.text);

          // 1. Storage এ সিকিউরলি সেভ করুন
          await StorageService.save(
            StorageConstants.token,
            res.data!.token?.access,
          );
          await StorageService.save(
            StorageConstants.refreshToken,
            res.data!.token?.refresh,
          );
          await StorageService.saveMap(
            StorageConstants.userInfo,
            res.data!.toJson(),
          );
          if (Get.isRegistered<SessionTimeoutService>()) {
            Get.find<SessionTimeoutService>().resetForNewSession();
          }

          SessionCleanup.prepareForNewLogin();
          await Future.delayed(const Duration(milliseconds: 100));

          isLoading =
              false; // 👈 এখানে অবশ্যই false করতে হবে, নাহলে লোডার আটকে থাকবে
          update();

          // Replace the route stack before GetX disposes the old Home route.
          Get.offAllNamed(Routes.HOME);
        } else {
          Helpers.snackbarForErorr2(bodyText: '${res.errorMessage}');
          isLoading = false;
          update();
        }
      } catch (e) {
        // Errors too: a timeout leaves the response body null and
        // res.body[...] throws an Error, which left the button spinning.
        Helpers.snackbarForErorr2(bodyText: _serverNotResponding);
        printLog('login error :: $e');
        isLoading = false;
        update();
      }
    } else {
      Helpers.snackbarForErorr2(
        bodyText: AppTranslations.noInternetConnection.tr,
      );
    }
  }

  /// [beforeHome] runs after a successful login, before Home opens (the
  /// secure flow records which account logged in).
  Future<dynamic> loginBiometric(
    String bioToken, {
    Future<void> Function(UserProfile user)? beforeHome,
  }) async {
    if (await NetworkUtil.checkInternetConnection()) {
      try {
        isLoading = true;
        update();
        var res = await authRepository.loginBiometric(bioToken);
        printLog('response;: data ');
        printLog('${res.data}');
        if (res.data != null) {
          printLog(res.data);
          printLog("res.data here it is");
          await StorageService.save(
            StorageConstants.token,
            res.data!.token?.access,
          );
          await StorageService.save(
            StorageConstants.refreshToken,
            res.data!.token?.refresh,
          );
          await StorageService.saveMap(
            StorageConstants.userInfo,
            res.data!.toJson(),
          );
          // The server says whose key this is (also records it for devices
          // that enabled biometric before owners were recorded).
          await bioCon.rememberOwner(res.data!.id);
          if (beforeHome != null) await beforeHome(res.data!);
          if (Get.isRegistered<SessionTimeoutService>()) {
            Get.find<SessionTimeoutService>().resetForNewSession();
          }
          SessionCleanup.prepareForNewLogin();
          isLoading = false;
          update();
          Get.offAllNamed(Routes.HOME);
        } else {
          Helpers.snackbarForErorr2(bodyText: '${res.errorMessage}');
          isLoading = false;
          update();
        }
      } catch (e) {
        // Errors too: a timeout leaves the response body null and
        // res.body[...] throws an Error, which left the button spinning.
        Helpers.snackbarForErorr2(bodyText: _serverNotResponding);
        printLog('login error :: $e');
        isLoading = false;
        update();
      }
    } else {
      Helpers.snackbarForErorr2(
        bodyText: AppTranslations.noInternetConnection.tr,
      );
    }
  }

  Future<bool> loginWithBiometric2() async {
    final isEnable = await bioCon.isBiometricEnabled();
    if (!isEnable) return false;
    final authenticated = await bioCon.authenticate();
    printLog('authenticated::::::: $authenticated');
    if (!authenticated) return false;
    final decureDeviceId = await Helpers.getSecureDeviceIdLogin();
    printLog('decureDeviceId ::::::::: $decureDeviceId');
    await loginBiometric(decureDeviceId);
    return authenticated;
  }

  Future<bool> loginWithBiometric() async {
    final isEnable = await bioCon.isBiometricEnabled();
    if (!isEnable) {
      Helpers.snackbarForErorr2(
        bodyText: "Biometric is not enabled for this device.",
      );
      return false;
    }

    // 1. Verify Fingerprint/Face
    final authenticated = await bioCon.authenticate();
    printLog('authenticated::::::: $authenticated');
    if (!authenticated) return false;

    // 2. Get Device ID
    final decureDeviceId = await Helpers.getSecureDeviceIdLogin();
    printLog('decureDeviceId ::::::::: $decureDeviceId');

    // 3. Authenticate with backend
    // Assuming loginBiometric returns a boolean indicating success!
    // If it doesn't return a bool, you need to adjust this to check the response.
    // loginBiometric navigates on success and shows its own error otherwise;
    // it returns nothing, and returning that null as a bool threw here.
    await loginBiometric(decureDeviceId);

    return true;
  }

  /// Secure flow, fingerprint button: one account (or only the previous
  /// flow's login) logs in at once; several open [choose] ("Log in as").
  Future<void> startSecureBiometricLogin({
    required Future<BiometricAccountChoice?> Function() choose,
  }) async {
    final accounts = bioCon.accounts;
    final count = accounts.length + (bioCon.hasLegacyLogin ? 1 : 0);
    if (count == 0) return;
    if (count == 1) {
      return loginWithSecureBiometric(
        accounts.isEmpty ? null : accounts.single,
      );
    }
    final choice = await choose();
    if (choice != null) await loginWithSecureBiometric(choice.account);
  }

  /// Secure flow: logs in with [account]'s key, or with the previous flow's
  /// key when [account] is null (moving it into the secure store on the
  /// way). Exactly one fingerprint prompt; cancelling shows nothing.
  Future<void> loginWithSecureBiometric(BiometricAccount? account) async {
    if (account == null) return _loginWithLegacyKey();
    final String? key;
    try {
      key = await bioCon.keyFor(account, reason: 'Log in with fingerprint');
    } on BiometricException catch (e) {
      bioCon.showFailure(e.failure);
      return;
    }
    if (key == null) {
      Helpers.snackbarForErorr2(
        bodyText:
            'The fingerprints on this phone changed, so fingerprint login was '
            'turned off for ${account.label}. Log in with your password and '
            'turn it on again.',
      );
      return;
    }
    await loginBiometric(key, beforeHome: (_) => bioCon.markUsed(account.boId));
  }

  Future<void> _loginWithLegacyKey() async {
    final legacyKey = bioCon.legacyKey;
    if (legacyKey == null || legacyKey.isEmpty) return;
    final String slot;
    try {
      // The prompt that stores the key is the fingerprint check.
      slot = await bioCon.storeKey(
        legacyKey,
        reason: 'Log in with fingerprint',
      );
    } on BiometricException catch (e) {
      bioCon.showFailure(e.failure);
      return;
    }
    await loginBiometric(
      legacyKey,
      beforeHome: (user) async {
        final boId = user.userDetail?.boId ?? user.username;
        if (boId == null || boId.isEmpty) return;
        await bioCon.adoptLegacy(
          BiometricAccount(
            boId: boId,
            slot: slot,
            email: user.email,
            lastUsedAt: DateTime.now().millisecondsSinceEpoch,
          ),
        );
      },
    );
  }

  /// BiometricController function to enable or disable based on current status
  Future<void> enableDisableBiometric() async {
    try {
      final isEnable = await bioCon
          .isBiometricEnabled(); // check current status
      if (isEnable) {
        await bioCon.disableBiometric();
        printLog('Biometric disabled locally');
        // Call API to disable
      } else {
        // Currently disabled → enable
        await bioCon.enableBiometric();
        printLog('Biometric enabled locally');
        // Call API to enable
      }
    } catch (e) {
      printLog('Error in enableDisableBiometric: $e');
    }
  }

  // ============= register ================================
  bool isLoadingRegister = false;
  bool isLoadingVerifyBoId = false;
  final registerBoIdController = TextEditingController();

  RegisterModel? registerInformation;

  String? chooseName;

  void setChooseName(dynamic name) {
    chooseName = name;
    update();
  }

  String? chooseFatherName;

  void setChooseFatherName(dynamic name) {
    chooseFatherName = name;
    update();
  }

  void register() async {
    if (await NetworkUtil.checkInternetConnection()) {
      if (registerBoIdController.text.isEmpty) {
        Helpers.toastError("Please enter bio");
      } else {
        try {
          isLoadingRegister = true;
          update();
          final res = await authRepository.register(
            registerBoIdController.text.toString(),
          );
          if (res != null) {
            printLog('user register information');
            registerInformation = res;
            update();
            isLoadingRegister = false;
            update();
            Get.off(() => const SignupVerify());
          } else {
            isLoadingRegister = false;
            update();
          }
        } catch (e) {
          // Errors too: a timeout leaves the response body null and
          // res.body[...] throws an Error, which left the button spinning.
          Helpers.snackbarForErorr2(bodyText: _serverNotResponding);
          printLog('register error :: $e');
          isLoadingRegister = false;
          update();
        }
      }
    } else {
      Helpers.snackbarForErorr2(
        bodyText: AppTranslations.noInternetConnection.tr,
      );
    }
  }

  VerifyBoid? verifyBoid;

  void verifyBoiId() async {
    if (await NetworkUtil.checkInternetConnection()) {
      if (chooseName == null || chooseFatherName == null) {
        Helpers.toastError("Please Choose name & Father name");
      } else {
        try {
          isLoadingVerifyBoId = true;
          update();
          final res = await authRepository.verifyBoiId(
            biId: registerInformation?.boId,
            investorName: chooseName,
            fatherName: chooseFatherName,
          );
          if (res != null) {
            printLog('user verifyBoiId information');
            verifyBoid = res;
            isLoadingVerifyBoId = false;
            update();
            Get.off(() => const SignupVerifyInputMedia());
          } else {
            isLoadingVerifyBoId = false;
            update();
          }
        } catch (e) {
          // Errors too: a timeout leaves the response body null and
          // res.body[...] throws an Error, which left the button spinning.
          Helpers.snackbarForErorr2(bodyText: _serverNotResponding);
          printLog('verifyBoiId error :: $e');
          isLoadingVerifyBoId = false;
          update();
        }
      }
    } else {
      Helpers.snackbarForErorr2(
        bodyText: AppTranslations.noInternetConnection.tr,
      );
    }
  }

  SelectMedia? selectMediaInfo;

  var media = {"email": "email", "mobile": "mobile"};

  String? selectedMedia;

  void setSelectMedia(dynamic value) {
    selectedMedia = value;
    update();
    selectMedia();
  }

  bool selectMediaLoading = false;

  void selectMedia() async {
    if (await NetworkUtil.checkInternetConnection()) {
      try {
        selectMediaLoading = true;
        update();
        final res = await authRepository.selectMedia(
          boId: verifyBoid?.boId,
          mediaType: selectedMedia,
        );
        if (res != null) {
          selectMediaLoading = false;
          update();
          printLog('user selectMediaInfo information');
          selectMediaInfo = res;
          update();
          Get.off(() => const SignupVerifyInputMedia());
        } else {
          selectMediaLoading = false;
          update();
        }
      } catch (e) {
        // Errors too: a timeout leaves the response body null and
        // res.body[...] throws an Error, which left the button spinning.
        Helpers.snackbarForErorr2(bodyText: _serverNotResponding);
        selectMediaLoading = false;
        update();
        printLog('selectMediaInfo error :: $e');
      }
    } else {
      Helpers.snackbarForErorr2(
        bodyText: AppTranslations.noInternetConnection.tr,
      );
    }
  }

  VerifySelectedMedia? verifySelectedMedia;
  bool? verifyMediaLoading = false;

  String? selectedAvailablePhoneOrEmail;

  void setSelectedAvailableEmail(dynamic value) {
    selectedAvailablePhoneOrEmail = value;
    update();
    inputMediaEmailOrPhone.clear();
    update();
  }

  void setClearSelectedAvailableEmail() {
    selectedAvailablePhoneOrEmail = null;
    update();
  }

  final inputMediaEmailOrPhone = TextEditingController();
  void verifyMedia() async {
    if (await NetworkUtil.checkInternetConnection()) {
      try {
        if (selectedMedia == null) {
          Helpers.snackbarForErorr2(bodyText: "Please select media");
        } else if (selectedAvailablePhoneOrEmail == null &&
            inputMediaEmailOrPhone.text.isEmpty) {
          Helpers.snackbarForErorr2(
            bodyText: "Please Enter available email or mobile number",
          );
        } else {
          verifyMediaLoading = true;
          update();
          final res = await authRepository.verifyMedia(
            boId: selectMediaInfo?.boId,
            mediaType: selectedMedia,
            email: selectedAvailablePhoneOrEmail ?? inputMediaEmailOrPhone.text,
          );
          if (res != null) {
            verifyMediaLoading = false;
            update();
            printLog('user verifyMedia information');
            verifySelectedMedia = res;
            update();
            Get.off(() => const SignupVerifyOtp());
          } else {
            verifyMediaLoading = false;
            update();
          }
        }
      } catch (e) {
        // Errors too: a timeout leaves the response body null and
        // res.body[...] throws an Error, which left the button spinning.
        Helpers.snackbarForErorr2(bodyText: _serverNotResponding);
        verifyMediaLoading = false;
        update();
        printLog('verifyMedia error :: $e');
      }
    } else {
      Helpers.snackbarForErorr2(
        bodyText: AppTranslations.noInternetConnection.tr,
      );
    }
  }

  bool verifyOtpLoading = false;
  final otpVerifyEditController = TextEditingController();
  VerifyOtp? verifyOtpInfo;

  void verifyOtp() async {
    if (await NetworkUtil.checkInternetConnection()) {
      try {
        if (otpVerifyEditController.text.isEmpty) {
          Helpers.snackbarForErorr2(bodyText: "Please enter valid otp");
        } else {
          verifyOtpLoading = true;
          update();
          final res = await authRepository.verifyOtp(
            boId: verifySelectedMedia?.boId,
            mediaType: verifySelectedMedia?.mediaType,
            email: verifySelectedMedia?.mediaData,
            otp: otpVerifyEditController.text,
          );
          if (res != null) {
            verifyOtpLoading = false;
            update();
            printLog('user verifyOtp information');
            verifyOtpInfo = res;
            update();
            Get.off(() => const LoginView());
          } else {
            verifyOtpLoading = false;
            update();
          }
        }
      } catch (e) {
        // Errors too: a timeout leaves the response body null and
        // res.body[...] throws an Error, which left the button spinning.
        Helpers.snackbarForErorr2(bodyText: _serverNotResponding);
        verifyOtpLoading = false;
        update();
        printLog('verifyOtp error :: $e');
      }
    } else {
      Helpers.snackbarForErorr2(
        bodyText: AppTranslations.noInternetConnection.tr,
      );
    }
  }

  // ======================= forgot password ===========================
  bool loadingForgotPass = false;
  final forgotPassEditController = TextEditingController();
  ForgotPassword? forgotPasswordInfo;

  void sentOtpForForgotPassword(String email, {bool isReset = false}) async {
    if (await NetworkUtil.checkInternetConnection()) {
      try {
        final emailAddress = email.trim().isNotEmpty
            ? email.trim()
            : forgotPassEditController.text.trim();
        final bool isValid = EmailValidator.validate(emailAddress);
        if (emailAddress.isEmpty) {
          Helpers.snackbarForErorr2(bodyText: "Enter email address");
        } else if (!isValid) {
          Helpers.snackbarForErorr2(bodyText: "Invalid email address");
        } else {
          loadingForgotPass = true;
          update();
          final res = await authRepository.forgotPassword(email: emailAddress);
          if (res != null) {
            loadingForgotPass = false;
            update();
            printLog('user forgotPassword information');
            if (isReset) {
              Get.off(() => ResetPasswordPage(email: emailAddress));
            } else {
              Get.to(() => OtpVerifyScreen(email: emailAddress));
            }
          } else {
            loadingForgotPass = false;
            update();
          }
        }
      } catch (e) {
        // Errors too: a timeout leaves the response body null and
        // res.body[...] throws an Error, which left the button spinning.
        Helpers.snackbarForErorr2(bodyText: _serverNotResponding);
        loadingForgotPass = false;
        update();
        printLog('forgotPassword error :: $e');
      }
    } else {
      Helpers.snackbarForErorr2(
        bodyText: AppTranslations.noInternetConnection.tr,
      );
    }
  }

  void verifyOtpForgot(String email, otp) async {
    if (await NetworkUtil.checkInternetConnection()) {
      try {
        verifyOtpLoading = true;
        update();
        final res = await authRepository.verifyOtpForgot(
          email: email,
          otp: otp,
        );
        if (res != null) {
          verifyOtpLoading = false;
          update();
          printLog('user verifyOtp information');
          Get.off(() => ResetPasswordPage(email: email));
        } else {
          verifyOtpLoading = false;
          update();
        }
      } catch (e) {
        // Errors too: a timeout leaves the response body null and
        // res.body[...] throws an Error, which left the button spinning.
        Helpers.snackbarForErorr2(bodyText: _serverNotResponding);
        verifyOtpLoading = false;
        update();
        printLog('verifyOtp error :: $e');
      }
    } else {
      Helpers.snackbarForErorr2(
        bodyText: AppTranslations.noInternetConnection.tr,
      );
    }
  }

  void resetPassword({required String email, required String password}) async {
    if (await NetworkUtil.checkInternetConnection()) {
      try {
        verifyOtpLoading = true;
        update();

        // 🚀 Repository থেকে true/false রিসিভ করছে
        final bool isSuccess = await authRepository.resetPassword(
          email: email,
          password: password,
        );

        if (isSuccess) {
          verifyOtpLoading = false;
          update();
          // New password: fingerprint login of this account must be turned
          // on again (the server keeps old keys after a reset).
          if (BiometricConfig.secureMultiAccount) {
            await bioCon.removeByEmail(email);
          }
          await bioCon.clearLegacyLogin();

          // 🚀 ফিক্স ১: গ্লোবালি ফোকাস এবং কীবোর্ড হাইড করা হলো
          FocusManager.instance.primaryFocus?.unfocus();

          // 🚀 ফিক্স ২: ফোকাস রিলিজ হওয়ার জন্য ২০০ মিলি-সেকেন্ড অপেক্ষা করে তারপর নেভিগেট করা হলো
          Future.delayed(const Duration(milliseconds: 200), () {
            Get.off(() => const LoginView());
          });
        } else {
          verifyOtpLoading = false;
          update();
        }
      } catch (e) {
        // Errors too: a timeout leaves the response body null and
        // res.body[...] throws an Error, which left the button spinning.
        Helpers.snackbarForErorr2(bodyText: _serverNotResponding);
        verifyOtpLoading = false;
        update();
        printLog('resetPassword error :: $e');
      }
    } else {
      Helpers.snackbarForErorr2(
        bodyText: AppTranslations.noInternetConnection.tr,
      );
    }
  }

  @override
  void onClose() {
    super.onClose();
    // A Login route can be created while the previous auth route is still
    // transitioning out. If GetX reuses this controller for the new route,
    // keep its text fields alive for that route.
    Future.delayed(_fieldDisposeDelay, () {
      if (Get.isRegistered<AuthController>() &&
          identical(Get.find<AuthController>(), this)) {
        return;
      }
      closeController();
    });
  }

  void closeController() {
    registerBoIdController.dispose();
    loginUserNameController.dispose();
    loginPasswordController.dispose();
    inputMediaEmailOrPhone.dispose();
    otpVerifyEditController.dispose();
    forgotPassEditController.dispose();
  }
}

final otpDurationProvider = FutureProvider<int>((ref) async {
  return 2; // default if API fails
});

/// Notifier that receives the `minutes` via constructor (family arg).
class CountDownNotifier extends Notifier<int> {
  final int minutes;
  Timer? _timer;
  late final int _initialSeconds;

  CountDownNotifier(this.minutes);

  @override
  int build() {
    _initialSeconds = minutes * 60;

    // Clean when provider is disposed
    ref.onDispose(() {
      _timer?.cancel();
      _timer = null;
    });

    return _initialSeconds;
  }

  void start() {
    if (_timer != null) return; // prevent multiple timers

    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (state > 0) {
        state = state - 1;
      } else {
        timer.cancel();
        _timer = null;
      }
    });
  }

  void reset() {
    _timer?.cancel();
    _timer = null;
    state = _initialSeconds;
  }

  bool get isRunning => state > 0;

  /// Seconds left; lets widgets read the value without touching [state].
  int get seconds => state;
}

final countDownProvider = NotifierProvider.family<CountDownNotifier, int, int>(
  (int minutes) => CountDownNotifier(minutes),
);
