import '../../../core/utils/extensions/app_context.dart';
import '../../../core/utils/helpers/log_helper.dart';
import '../../../core/values/assets.dart';
import '../../../core/values/colors.dart';
import '../../../core/values/dimens.dart';
import '../../../core/values/space.dart';
import '../../../global_widgets/custom_button.dart';
import '../../../global_widgets/custom_edit_text_form_field.dart';
import '../controllers/auth_controller.dart';
import 'login_view.dart';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:getxify/getxify.dart';

import '../../onboarding/views/local_widgets/create_new_account.dart';

class SignupVerifyInputMedia extends GetView<AuthController> {
  const SignupVerifyInputMedia({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Padding(
        padding: AppSpace.pagePadding,
        child: Center(
          child: GetBuilder<AuthController>(
            builder: (authCon) {
              return SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: .center,
                  mainAxisAlignment: .center,
                  children: [
                    SvgPicture.asset(AssetsConstants.logoSvg),
                    AppSpace.spaceH30,
                    Text(
                      "Verify UserSelf",
                      style: Get.context!.textTheme.titleLarge,
                    ),
                    AppSpace.spaceH30,
                    Column(
                      mainAxisAlignment: .start,
                      crossAxisAlignment: .start,
                      children: [
                        Align(
                          child: Text(
                            "Bio Id: ${authCon.verifyBoid?.boId}",
                            style: Get.context!.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        AppSpace.spaceH10,
                        Text(
                          "Select Media",
                          style: Get.context!.textTheme.titleMedium?.copyWith(
                            color: ColorConstants.gray,
                            fontSize: AppDimens.space17,
                          ),
                        ),
                        InkWell(
                          onTap: () {
                            authCon.setSelectMedia(authCon.media["email"]);
                          },
                          child: Row(
                            mainAxisAlignment: .start,
                            children: [
                              RadioGroup<String?>(
                                groupValue: authCon.selectedMedia,
                                onChanged: (value) {
                                  printLog(value);
                                  authCon.setSelectMedia(value);
                                },
                                child: Radio<String?>(
                                  value: authCon.media["email"],
                                  activeColor: context.buttonColor,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                              ),
                              Text(
                                'Email',
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(
                                      fontSize: AppDimens.space14,
                                      fontWeight: FontWeight.w400,
                                      color: ColorConstants.gray,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        InkWell(
                          onTap: () {
                            authCon.setSelectMedia(authCon.media["mobile"]);
                          },
                          child: Row(
                            mainAxisAlignment: .start,
                            children: [
                              RadioGroup<String?>(
                                groupValue: authCon.selectedMedia,
                                onChanged: (value) {
                                  authCon.setSelectMedia(value);
                                },
                                child: Radio<String?>(
                                  value: authCon.media["mobile"],
                                  activeColor: context.buttonColor,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                              ),
                              Text(
                                'Mobile',
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(
                                      fontSize: AppDimens.space14,
                                      fontWeight: FontWeight.w400,
                                      color: ColorConstants.gray,
                                    ),
                              ),
                            ],
                          ),
                        ),
                        AppSpace.spaceH10,
                        authCon.selectedMedia == null
                            ? Container()
                            : Row(
                                mainAxisAlignment: .start,
                                crossAxisAlignment: .start,
                                children: [
                                  Expanded(
                                    flex: 3,
                                    child: Column(
                                      mainAxisAlignment: .start,
                                      crossAxisAlignment: .start,
                                      children: [
                                        Text(
                                          "Available ${authCon.selectedMedia}",
                                          style: Get
                                              .context!
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                color: ColorConstants.gray,
                                                fontSize: AppDimens.space17,
                                              ),
                                        ),
                                        authCon.selectMediaLoading == true ||
                                                authCon.selectMediaInfo == null
                                            ? Container()
                                            : Column(
                                                children: List.generate(
                                                  authCon
                                                      .selectMediaInfo!
                                                      .mediaData!
                                                      .length,
                                                  (index) {
                                                    String? model = authCon
                                                        .selectMediaInfo!
                                                        .mediaData!
                                                        .elementAt(index);
                                                    return InkWell(
                                                      onTap: () {
                                                        authCon
                                                            .setSelectedAvailableEmail(
                                                              model,
                                                            );
                                                      },
                                                      child: Row(
                                                        mainAxisAlignment:
                                                            .start,
                                                        children: [
                                                          RadioGroup<String?>(
                                                            groupValue: authCon
                                                                .selectedAvailablePhoneOrEmail,
                                                            onChanged: (value) {
                                                              authCon
                                                                  .setSelectedAvailableEmail(
                                                                    value,
                                                                  );
                                                            },
                                                            child: Radio<String?>(
                                                              value: model,
                                                              activeColor: context
                                                                  .buttonColor,
                                                              materialTapTargetSize:
                                                                  MaterialTapTargetSize
                                                                      .shrinkWrap,
                                                            ),
                                                          ),
                                                          Text(
                                                            model,
                                                            maxLines: 1,
                                                            style: Theme.of(context)
                                                                .textTheme
                                                                .titleSmall
                                                                ?.copyWith(
                                                                  fontSize:
                                                                      AppDimens
                                                                          .space14,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w400,
                                                                  color:
                                                                      ColorConstants
                                                                          .gray,
                                                                ),
                                                          ),
                                                        ],
                                                      ),
                                                    );
                                                  },
                                                ),
                                              ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    flex: 2,
                                    child: Column(
                                      mainAxisAlignment: .start,
                                      crossAxisAlignment: .start,
                                      children: [
                                        Text(
                                          "Add New ${authCon.selectedMedia}",
                                          style: Get
                                              .context!
                                              .textTheme
                                              .titleMedium
                                              ?.copyWith(
                                                color: ColorConstants.gray,
                                                fontSize: AppDimens.space17,
                                              ),
                                        ),
                                        AppSpace.spaceH10,
                                        CustomEditTextFormField(
                                          controller:
                                              authCon.inputMediaEmailOrPhone,
                                          keyboardType:
                                              authCon.selectedMedia ==
                                                  authCon.media["mobile"]
                                              ? TextInputType.phone
                                              : TextInputType.emailAddress,
                                          hintText:
                                              'Enter ${authCon.selectedMedia}',
                                          onChanged: (value) {
                                            authCon
                                                .setClearSelectedAvailableEmail();
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                      ],
                    ),
                    AppSpace.spaceH10,
                    CustomButton(
                      isLoading: authCon.verifyMediaLoading,
                      onPressed: () {
                        authCon.verifyMedia();
                      },
                      title: "Submit",
                    ),
                    AppSpace.spaceH20,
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
              );
            },
          ),
        ),
      ),
    );
  }
}
