import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/controller/auth/login_page_controller.dart';
import 'package:newmsdcarcheive/view/widgets/login/login_button.dart';
import 'package:newmsdcarcheive/view/widgets/login/login_text_field.dart';
import '../../core/constant/app_version.dart';
import '../../core/constant/imageasset.dart';
import '../widgets/login/custom_image.dart';
import 'package:shimmer/shimmer.dart';
import '../widgets/login/auth_screen_style.dart';
// import 'package:auto_size_text/auto_size_text.dart';

class Loginpage extends StatefulWidget {
  const Loginpage({super.key});

  @override
  State<Loginpage> createState() => _LoginpageState();
}

class _LoginpageState extends State<Loginpage> {
  late final LoginPageController controller;
  final ScrollController scrollController = ScrollController();
  double _keyboardHeight = 0.0;

  @override
  void initState() {
    super.initState();
    controller = Get.put(LoginPageController());
  }

  void _handleKeyboardVisibility() {
    final keyboardHeight = MediaQuery.of(context).viewInsets.bottom;

    if (keyboardHeight != _keyboardHeight) {
      _keyboardHeight = keyboardHeight;
      if (keyboardHeight > 0) {
        // Keyboard is open, scroll to keep form visible
        scrollController.animateTo(
          270.0, // Offset when keyboard is open
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      } else {
        // Keyboard is closed, scroll back to original position
        if (scrollController.hasClients) {
          scrollController.animateTo(
            0.0, // Original offset
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final double width = Get.width;
    final double height = Get.height;
    final theme = Theme.of(context);
    final isDark = AuthScreenStyle.isDark(context);
    final titleColor = AuthScreenStyle.primaryTextColor(context);
    final fieldIconColor = isDark ? Colors.white : AppColor.primaryColor;

    // Handle keyboard visibility changes
    _handleKeyboardVisibility();

    return SafeArea(
      bottom: true,
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        resizeToAvoidBottomInset: true,
        body: Stack(
          children: [
            Container(
              decoration: AuthScreenStyle.backgroundDecoration(context),
              child: SafeArea(
                child: Row(
                  children: [
                    Expanded(
                      flex: 1,
                      child: SingleChildScrollView(
                        controller: scrollController,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight:
                                height - MediaQuery.of(context).padding.top,
                          ),
                          child: Padding(
                            padding:
                                EdgeInsets.symmetric(horizontal: width * 0.1),
                            child: Form(
                              key: controller.formKey,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  SizedBox(height: height * 0.02),
                                  // Logo
                                  CustomImage(
                                    h: height * 0.2,
                                    w: width * 0.2,
                                    path: AppImageAsset.logo,
                                  ),
                                   const SizedBox(height: 8),
                                   // Title
                                   Text(
                                     'أرشيف القائد الإلكتروني',
                                     style: TextStyle(
                                       fontSize: 24,
                                       fontWeight: FontWeight.bold,
                                       color: titleColor,
                                     ),
                                   ),
                                  SizedBox(height: height * 0.03),
                                  // Form Fields
                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      // Username
                                      LoginTextField(
                                        hintText: 'إسم المستخدم',
                                        icon: Icons.person,
                                        iconColor: fieldIconColor,
                                        controller:
                                            controller.usernameController,
                                        validator: controller.validateUsername,
                                        focusNode: controller.usernameFocus,
                                        textInputAction: TextInputAction.next,
                                        label: "إسم المستخدم",
                                        onSubmitted: () => controller
                                            .passwordFocus
                                            .requestFocus(),
                                      ),
                                      // Password
                                      LoginTextField(
                                        hintText: 'كلمة المرور',
                                        label: "كلمة المرور",
                                        icon: Icons.lock,
                                        iconColor: fieldIconColor,
                                        obscureText: true,
                                        controller:
                                            controller.passwordController,
                                        validator: controller.validatePassword,
                                        focusNode: controller.passwordFocus,
                                        textInputAction: TextInputAction.done,
                                        showToggleVisibilityIcon: true,
                                      ),
                                      Obx(
                                        () => CheckboxListTile(
                                          value: controller.rememberMe.value,
                                          onChanged: (value) {
                                            controller.rememberMe.value =
                                                value ?? false;
                                          },
                                          controlAffinity:
                                              ListTileControlAffinity.leading,
                                          contentPadding: EdgeInsets.zero,
                                          dense: true,
                                          activeColor: AppColor.primaryColor,
                                          title: Text(
                                            'تذكر كلمة المرور',
                                            style: TextStyle(
                                              fontSize: 14,
                                              color: titleColor,
                                            ),
                                          ),
                                        ),
                                      ),
                                      SizedBox(height: height * 0.02),
                                      // Error message
                                      Obx(() => controller
                                              .error.value.isNotEmpty
                                          ? Padding(
                                              padding: const EdgeInsets.only(
                                                  bottom: 8.0),
                                              child: Text(
                                                controller.error.value,
                                                style: const TextStyle(
                                                  color: Colors.red,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            )
                                          : const SizedBox.shrink()),
                                      // Login button
                                      Obx(() => LoginButton(
                                            text: 'تسجيل الدخول',
                                            onPressed: controller
                                                    .isLoading.value
                                                ? null
                                                : () {
                                                    if (controller
                                                        .validateForm()) {
                                                      controller.isLoading
                                                          .value = true;
                                                      Future.delayed(
                                                          const Duration(
                                                              milliseconds:
                                                                  1500),
                                                          () async {
                                                        controller.login();
                                                      });
                                                    }
                                                  },
                                            color: AppColor.primaryColor,
                                            isLoading:
                                                controller.isLoading.value,
                                          )),
                                    ],
                                  ),
                                  SizedBox(height: height * 0.18),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Left SVG Illustration
                    Expanded(
                      flex: 1,
                      child: Center(
                        child: Transform.translate(
                          offset: Offset(0, -height * 0.06),
                          child: Transform.scale(
                            scale: 1.22,
                            child: CustomImage(
                              h: height,
                              w: width,
                              path: AppImageAsset.loginImage,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),


            // Footer text - positioned at bottom
            if (_keyboardHeight == 0)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  width: double.infinity,
                  color: Colors.transparent,
                  padding: const EdgeInsets.symmetric(vertical: 16.0, horizontal: 16.0),
                  child: Shimmer.fromColors(
                    highlightColor: AuthScreenStyle.shimmerHighlight(context),
                    direction: ShimmerDirection.rtl,
                    baseColor: AuthScreenStyle.shimmerBase(context),
                    period: const Duration(seconds: 3),
                    child: Text(
                      'تم التصميم والتنفيذ بواسطة إدارة نظم المعلومات ق.م - مركز إنتاج البرمجيات الرئيسي  |  الإصدار ${AppVersion.display}',
                      style: TextStyle(
                        backgroundColor: Colors.transparent,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: titleColor,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
