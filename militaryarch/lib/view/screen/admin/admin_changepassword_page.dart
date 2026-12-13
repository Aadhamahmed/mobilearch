import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/admin/admin_configuration_controller.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/view/widgets/common/page_heading.dart';
import 'package:newmsdcarcheive/view/widgets/login/login_button.dart';
import 'package:newmsdcarcheive/view/widgets/login/login_text_field.dart';

class ChangeAdminPasswordPage extends StatelessWidget {
  const ChangeAdminPasswordPage({super.key});
  @override
  Widget build(BuildContext context) {
    final AdminConfigurationController controller =
        Get.find<AdminConfigurationController>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final double width = Get.width;
    final double height = Get.height;

    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(24, 16, 24, 0),
              child: PageHeading(
                icon: Icons.lock,
                title: 'تغيير كلمة المرور',
                subtitle: 'تحديث كلمة مرور حساب الإدارة',
              ),
            ),
            SizedBox(height: height * 0.01),
        
            // Lock Image at the top center
            Center(
              child: Image.asset(
                "assets/images/lock.jpg",
                height: height * 0.33,
              ),
            ),
        
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Form(
                  key: controller.formKey,
                  child: _buildAdminFields(controller, isDark, width, height)),
            ),
            SizedBox(
              height: height * 0.04,
            ),
            Obx(() => Center(
                  child: SizedBox(
                    width: width * .4,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28.0),
                      child: LoginButton(
                        text: controller.isLoading.value
                            ? '...جاري التحديث'
                            : 'تحديث البيانات',
                        onPressed: controller.isLoading.value
                            ? null
                            : () => controller.updateUserData(),
                        color: AppColor.primaryColor,
                      ),
                    ),
                  ),
                )),
          ],
        ),
      ),
    );
  }
}

Widget _buildAdminFields(
  AdminConfigurationController controller,
  bool isDark,
  double width,
  double height,
) {
  return SizedBox(
    width: width * .6,
    child: Column(
      children: [
        SizedBox(height: height * 0.02),

        // Password Field
        LoginTextField(
          hintText: 'كلمة المرور',
          label: 'كلمة المرور',
          icon: Icons.lock,
          obscureText: false,
          controller: controller.adminPasswordController,
          validator: controller.validatePassword,
          showToggleVisibilityIcon: false,
        ),
        SizedBox(height: height * 0.02),

        // Confirm Password Field
        LoginTextField(
          hintText: 'تأكيد كلمة المرور',
          label: 'تأكيد كلمة المرور',
          icon: Icons.lock_outline,
          obscureText: false,
          controller: controller.adminConfirmPasswordController,
          validator: controller.validatePassword,
        ),
      ],
    ),
  );
}
