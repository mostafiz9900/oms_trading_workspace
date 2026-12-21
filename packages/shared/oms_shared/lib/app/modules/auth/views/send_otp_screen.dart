import '../../../core/utils/extensions/app_context.dart';
import '../../../core/values/space.dart';
import '../../../global_widgets/custom_button.dart';
import '../../../global_widgets/custom_edit_text_form_field.dart';
import '../controllers/auth_controller.dart';

import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:getxify/getxify.dart';
import 'package:email_validator/email_validator.dart';

class SendOTPScreen extends HookWidget {
  const SendOTPScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final formKey = useMemoized(() => GlobalKey<FormState>());
    return Scaffold(
      appBar: AppBar(
        title: const Text('Forgot Password'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            FocusManager.instance.primaryFocus?.unfocus();
            Get.back(); //  সহজে আগের পেজে ব্যাক করার জন্য
          },
        ),
      ),
      body: SafeArea(
        child: GetBuilder<AuthController>(
          builder: (authCon) {
            return Center(
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(), // কীবোর্ড ওপেন হলে স্মুথ স্ক্রল হবে
                padding: AppSpace.pagePadding, // আপনার আগের ডিফল্ট প্যাডিং
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment
                        .stretch, //  ফিল্ড এবং বাটন ফুল-উইডথ করার জন্য
                    children: [
                      Center(
                        child: SvgPicture.asset(
                          context.bannerLogo,
                          height:
                              80, //  চ্যাপ্টা যেন না লাগে তাই নির্দিষ্ট সাইজ
                          width: 80,
                          fit: BoxFit.contain,
                        ),
                      ),

                      // //  Title
                      AppSpace.spaceH10,

                      //  Subtitle
                      Text(
                        "Enter your email to reset your password.",
                        textAlign: TextAlign.center,
                        style: Get.context!.textTheme.titleSmall?.copyWith(
                          fontSize: 14,
                          color:
                              Colors.grey.shade400, //  দেখতে সুন্দর লাগার জন্য
                        ),
                      ),
                      AppSpace.spaceH30,

                      //  Email Input Field (With Validation)
                      CustomEditTextFormField(
                        controller: authCon.forgotPassEditController,
                        hintText: 'Enter your email',
                        keyboardType: TextInputType.emailAddress,
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Email is required';
                          }
                          if (!EmailValidator.validate(value.trim())) {
                            return 'Enter a valid email address';
                          }
                          return null;
                        },
                        onChanged: (value) {},
                      ),
                      AppSpace.spaceH20,

                      CustomButton(
                        isLoading: authCon.loadingForgotPass,
                        onPressed: () {
                          //  শুধু ভ্যালিড ইমেইল দিলেই রিকোয়েস্ট যাবে
                          if (formKey.currentState?.validate() ?? false) {
                            FocusScope.of(context)
                                .unfocus(); // কীবোর্ড নামিয়ে দিবে
                            authCon.sentOtpForForgotPassword(
                              authCon.forgotPassEditController.text.trim(),
                            );
                          }
                        },
                        title: "Forgot Password",
                      ),
                      AppSpace.spaceH20,

                      //  "Already Registered?" অপশনটি ফিক্স করে চালু করা হলো
                      //         Get.offAll(() => const LoginView()); //  লগিন পেজে নিয়ে যাবে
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
