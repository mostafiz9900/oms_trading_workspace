import '../../../core/utils/extensions/app_context.dart';
import '../../../core/utils/helpers/app_helper.dart';
import '../../../core/utils/helpers/log_helper.dart';
import '../../../core/values/app_config.dart';
import '../../../core/values/assets.dart';
import '../../../core/values/colors.dart';
import '../../../core/values/dimens.dart';
import '../../../core/values/space.dart';
import '../../../data/services/session_cleanup.dart';
import '../../../global_widgets/custom_button.dart';
import '../../../global_widgets/custom_edit_text_form_field.dart';
import '../../../global_widgets/secure_screen.dart';
import '../../../core/values/biometric_config.dart';
import '../controllers/auth_controller.dart';
import '../controllers/biometric_controller.dart';
import 'local_widgets/biometric_account_sheet.dart';
import '../../../routes/app_routes.dart';

import 'package:localization/localization.dart';

import '/app/modules/onboarding/views/local_widgets/create_new_account.dart';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:getxify/getxify.dart';

import '../../../../generated/assets.dart';
import 'send_otp_screen.dart';

class LoginView extends GetView<AuthController> {
  const LoginView({super.key});

  @override
  Widget build(BuildContext context) {
    return SecureScreen(
      child: Scaffold(
      body: GetBuilder<AuthController>(
        builder: (authCon) {
          return Padding(
            padding: AppSpace.pagePadding,
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    //  App Logo Banner
                    SvgPicture.asset(
                      context.bannerLogo,
                      width: Get.context!.width * 0.8,
                      height: Get.context!.width * 0.20,
                      fit: BoxFit.contain,
                    ),
                    AppSpace.spaceH60,
                    Text(
                      AppTranslations.signIn.tr,
                      style: Get.context!.textTheme.titleLarge,
                    ),
                    AppSpace.spaceH10,
                    Text(
                      AppTranslations.yourAssetsAtAGlanceKeepUp.tr,
                      textAlign: TextAlign.center,
                      style: Get.context!.textTheme.titleSmall!.copyWith(
                        fontSize: 14,
                      ),
                    ),
                    AppSpace.spaceH30,

                    //  Investor ID / Gmail Field
                    CustomEditTextFormField(
                      controller: authCon.loginUserNameController,
                      hintText: AppConfig.houseId == "tkshares"
                          ? 'IN_12345 or Gmail'
                          : 'Investor ID or Gmail',
                      onChanged: (value) {},
                      keyboardType: TextInputType.emailAddress,
                      prefixIcon: AssetsConstants.userIconSvg,
                    ),
                    AppSpace.spaceH10,
                    CustomEditTextFormField(
                      controller: authCon.loginPasswordController,
                      hintText: 'Password',
                      onChanged: (value) {},
                      passwordVisible: !authCon.passwordVisible,
                      keyboardType: TextInputType.text,
                      prefixIcon: AssetsConstants.passwordIconSvg,
                      enableInteractiveSelection: authCon.passwordVisible,
                      suffixIcon: authCon.passwordVisible
                          ? AssetsConstants.passwordInvisibelSvg
                          : AssetsConstants.passwordVisibleSvg,
                      suffixOnTap: () {
                        authCon.passwordVisible = !authCon.passwordVisible;
                        authCon.update();
                      },
                    ),
                    AppSpace.spaceH30,

                    //  Login Button
                    CustomButton(
                      isLoading: authCon.isLoading,
                      onPressed: () {
                        if (authCon.loginUserNameController.text
                            .trim()
                            .isEmpty) {
                          Helpers.snackbarForErorr2(
                            bodyText: 'Please enter investor ID Or Gmail',
                          );
                        } else if (authCon.loginPasswordController.text
                            .trim()
                            .isEmpty) {
                          Helpers.snackbarForErorr2(
                            bodyText: 'Please enter password',
                          );
                        } else {
                          FocusManager.instance.primaryFocus?.unfocus();
                          authCon.login();
                        }
                      },
                      title: AppTranslations.login.tr,
                    ),
                    AppSpace.spaceH20,

                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Checkbox(
                              activeColor: ColorConstants.buttonColorDark,
                              checkColor: ColorConstants.white,
                              value: authCon.rememberMe,
                              onChanged: authCon.toggleRememberMe,
                            ),
                            Text(
                              "Remember Me",
                              style: Get.context!.textTheme.titleSmall!
                                  .copyWith(
                                    color: context.textColor,
                                    fontSize: AppDimens.fontSizeMedium,
                                    fontWeight: FontWeight.normal,
                                  ),
                            ),
                          ],
                        ),
                        CreateNewAccount(
                          alignment: Alignment.centerRight,
                          titleTwo: 'Forgot Password?',
                          recognizer: TapGestureRecognizer()
                            ..onTap = () {
                              Get.to(() => SendOTPScreen());
                            },
                        ),
                      ],
                    ),
                    AppSpace.spaceH20,

                    //  Fingerprint / Biometric Login Button
                    if (BiometricConfig.secureMultiAccount)
                      // Only when this phone can do it and has an account.
                      GetBuilder<BiometricController>(
                        tag: 'biometric_Con',
                        builder: (bio) => bio.offersSecureLogin
                            ? FingerprintButton(
                                onPressed: () =>
                                    authCon.startSecureBiometricLogin(
                                      choose: BiometricAccountSheet.show,
                                    ),
                              )
                            : const SizedBox.shrink(),
                      )
                    else
                      FingerprintButton(
                        onPressed: () async {
                          final success = await authCon.loginWithBiometric();
                          printLog('success:: $success');

                          if (!success) {
                            Helpers.snackbarForErorr2(
                              bodyText: "Biometric login failed",
                            );
                          }
                        },
                      ),
                    AppSpace.spaceH30,

                    //  Added Skip Option (Go directly to Home Page without login)
                    TextButton(
                      onPressed: () async {
                        // ১. গেস্ট মোডে যাওয়ার আগে স্টোরেজ ও কন্ট্রোলার থেকে আগের সেশন ক্লিয়ার করুন
                        await SessionCleanup.clearSession();
                        SessionCleanup.prepareForNewLogin();

                        // Clear the previous route stack; HomeBinding builds a
                        // fresh guest HomeController.
                        Get.offAllNamed(Routes.HOME);
                      },
                      child: Text(
                        "Skip & Continue",
                        style: Get.context!.textTheme.bodyMedium?.copyWith(
                          color: context.buttonColor,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
      ),
    );
  }
}

// ----------------------------------------------------------------------
//  Fingerprint Button Widget
// ----------------------------------------------------------------------
class FingerprintButton extends StatelessWidget {
  final VoidCallback onPressed;

  const FingerprintButton({super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        width: 80,
        height: 80,
        decoration: BoxDecoration(
          color: context.tapBg,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [
            BoxShadow(
              color: Colors.black26,
              blurRadius: 4,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Center(
          child: SvgPicture.asset(
            GetPlatform.isIOS
                ? Assets.svgImageFaceId
                : Assets.svgImageFingerScan,
            width: 60,
            height: 60,
            colorFilter: ColorFilter.mode(
              ColorConstants.secondaryColorLight,
              BlendMode.srcIn,
            ),
          ),
        ),
      ),
    );
  }
}
