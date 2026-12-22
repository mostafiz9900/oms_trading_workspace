import '../../../core/utils/helpers/log_helper.dart';
import '../../../core/values/assets.dart';
import '../../../core/values/colors.dart';
import '../../../core/values/space.dart';
import '../../../global_widgets/custom_button.dart';
import '../../../global_widgets/custom_edit_text_form_field.dart';
import '../../../global_widgets/secure_screen.dart';
import '../controllers/auth_controller.dart';
import 'login_view.dart';

import 'package:oms_shared/app/modules/onboarding/views/local_widgets/create_new_account.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:getxify/getxify.dart';

class SignupVerifyOtp extends GetView<AuthController> {
  const SignupVerifyOtp({super.key});
  @override
  Widget build(BuildContext context) {
    return SecureScreen(
      child: GetBuilder<AuthController>(
        builder: (authCon) {
        return Scaffold(
          body: Padding(
            padding: AppSpace.pagePadding,
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: .center,
                  mainAxisAlignment: .center,
                  children: [
                    SvgPicture.asset(AssetsConstants.logoSvg),
                    AppSpace.spaceH60,
                    Text("Verify Otp", style: Theme.of(context).textTheme.titleLarge),
                    AppSpace.spaceH30,
                    CustomEditTextFormField(
                      controller: authCon.otpVerifyEditController,
                      hintText: 'Enter your otp',
                      keyboardType: TextInputType.number,
                      inputFormatters: [
                        FilteringTextInputFormatter.digitsOnly,
                        LengthLimitingTextInputFormatter(6),
                      ],
                      onChanged: (value) {},
                    ),
                    AppSpace.spaceH10,
                    CustomButton(
                      isLoading: authCon.verifyOtpLoading,
                      onPressed: () {
                        if (!authCon.verifyOtpLoading) {
                          FocusManager.instance.primaryFocus?.unfocus();
                          authCon.verifyOtp();
                        }
                      },
                      title: "Submit",
                    ),
                    AppSpace.spaceH20,
                    CreateNewAccount(
                      alignment: Alignment.center,
                      titleOne: "Already Registered ",
                      titleTwo: 'Sign-in?',
                      color: ColorConstants.blueColor,
                      recognizer: TapGestureRecognizer()
                        ..onTap = () {
                          printLog('data');
                          Get.to(() => const LoginView());
                        },
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
      ),
    );
  }
}
