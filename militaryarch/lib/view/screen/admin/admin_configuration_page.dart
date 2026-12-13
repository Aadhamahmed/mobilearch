import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/controller/admin/admin_configuration_controller.dart';
import 'package:newmsdcarcheive/view/widgets/common/page_heading.dart';
import 'package:newmsdcarcheive/view/widgets/login/login_button.dart';
import 'package:newmsdcarcheive/view/widgets/login/login_text_field.dart';
import 'dart:io';

class AdminConfigurationPage extends StatelessWidget {
  AdminConfigurationPage({super.key});
  final List<String> roles = ['القائد', 'المتابعة', 'الوحدة'];
  final AdminConfigurationController controller =
      Get.find<AdminConfigurationController>();
  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final double width = Get.width;
    final double height = Get.height;

    return Scaffold(
      body: SingleChildScrollView(
        child: Padding(
          padding: EdgeInsets.all(width * 0.02),
          child: Form(
            key: controller.formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const PageHeading(
                  icon: Icons.settings,
                  title: 'تهيئة البيانات',
                  subtitle: 'بيانات القائد والمتابعة والوحدة',
                ),
                const SizedBox(height: 20),
                // Custom Tabs
                Obx(() {
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: roles.map((role) {
                      final isSelected = controller.selectedRole.value == role;

                      return GestureDetector(
                        onTap: () {
                          controller.selectedRole.value = role;
                          controller.loadUserData();
                        },
                        child: Container(
                            padding: EdgeInsets.symmetric(
                                vertical: height * .02,
                                horizontal: width * 0.06),
                            margin: const EdgeInsets.symmetric(
                                horizontal: 20, vertical: 6),
                            decoration: BoxDecoration(
                              borderRadius: const BorderRadius.only(
                                topLeft: Radius.circular(10),
                                topRight: Radius.circular(10),
                              ),
                              color: isSelected
                                  ? (!isDark
                                      ? Colors.grey.shade300
                                      : Colors.grey.shade700)
                                  : Colors.transparent,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  role == 'القائد'
                                      ? isSelected
                                          ? Icons.person
                                          : Icons.person_outline
                                      : role == 'المتابعة'
                                          ? isSelected
                                              ? Icons.supervisor_account
                                              : Icons
                                                  .supervisor_account_outlined
                                          : role == 'الوحدة'
                                              ? isSelected
                                                  ? Icons.business
                                                  : Icons.business_outlined
                                              : Icons.person,
                                  color: AppColor.primaryColor,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  role,
                                  style: TextStyle(
                                    fontSize: isSelected ? 18 : 16,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                    color: isSelected
                                        ? (!isDark
                                            ? AppColor.primaryColor
                                            : Colors.white)
                                        : Colors.grey,
                                  ),
                                ),
                              ],
                            )),
                      );
                    }).toList(),
                  );
                }),

                SizedBox(height: height * 0.03),

                // Dynamic content based on selected role
                Obx(() {
                  switch (controller.selectedRole.value) {
                    case 'القائد':
                      return _buildLeaderFields(
                          controller, isDark, width, height);
                    case 'المتابعة':
                      return _buildMonitoringFields(
                          controller, isDark, width, height);
                    case 'الوحدة':
                      return _buildUnitFields(
                          controller, isDark, width, height);
                    // case 'الأدمن':
                    //   return _buildAdminFields(
                    //       controller, isDark, width, height);
                    default:
                      return _buildLeaderFields(
                          controller, isDark, width, height);
                  }
                }),

                // Error Message
                Obx(() => controller.error.value.isNotEmpty
                    ? Padding(
                        padding: const EdgeInsets.only(bottom: 8.0),
                        child: Text(
                          controller.error.value,
                          style: const TextStyle(
                            color: Colors.red,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      )
                    : const SizedBox.shrink()),
                SizedBox(
                  height: height * 0.08,
                ),
                // Update Button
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
        ),
      ),
    );
  }

  Widget _buildLeaderFields(
    AdminConfigurationController controller,
    bool isDark,
    double width,
    double height,
  ) {
    return Column(
      children: [
        SizedBox(
          height: height * 0.06,
        ),
        Row(
          // mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: width * .4,
              child: Column(
                children: [
                  LoginTextField(
                    label: 'اسم القائد',
                    hintText: 'اسم القائد',
                    icon: Icons.person,
                    controller: controller.leaderDisplayNameController,
                  ),
                  const SizedBox(height: 16),
                  LoginTextField(
                    label: 'وظيفة القائد',
                    hintText: 'وظيفة القائد',
                    icon: Icons.work,
                    controller: controller.leaderJobController,
                  ),
                  const SizedBox(height: 16),
                  LoginTextField(
                    label: 'اسم الدخول',
                    hintText: 'اسم الدخول',
                    icon: Icons.person,
                    controller: controller.leaderUsernameController,
                    validator: controller.validateUsername,
                  ),
                  const SizedBox(height: 16),
                  LoginTextField(
                    label: 'كلمة المرور',
                    hintText: 'كلمة المرور',
                    icon: Icons.lock,
                    obscureText: false,
                    controller: controller.leaderPasswordController,
                    showToggleVisibilityIcon: false,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Container(
                width: 160,
                alignment: Alignment.topCenter,
                child: Stack(
                  children: [
                    Obx(() => CircleAvatar(
                          radius: 120,
                          backgroundColor: Colors.grey[200],
                          child: controller.leaderPhotoPath.value.isEmpty
                              ? const Icon(Icons.person,
                                  size: 60, color: Colors.grey)
                              : Image.file(
                                  File(controller.leaderPhotoPath.value),
                                  width: 160,
                                  fit: BoxFit.fill,
                                  errorBuilder: (context, error, stackTrace) =>
                                      const Icon(Icons.person,
                                          size: 80, color: Colors.grey),
                                ),
                        )),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: CircleAvatar(
                        backgroundColor: AppColor.primaryColor,
                        radius: 40,
                        child: IconButton(
                          icon:
                              const Icon(Icons.camera_alt, color: Colors.white),
                          onPressed: () => controller.pickCommanderPhoto(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildMonitoringFields(
    AdminConfigurationController controller,
    bool isDark,
    double width,
    double height,
  ) {
    return Center(
      child: SizedBox(
        width: width * .6,
        child: Column(
          children: [
            SizedBox(
              height: height * 0.17,
            ),
            // Username Field
            LoginTextField(
              hintText: 'اسم المتابعة',
              label: 'اسم المتابعة',
              icon: Icons.person,
              controller: controller.monitoringUsernameController,
              validator: controller.validateUsername,
            ),
            SizedBox(height: height * 0.02),

            // Password Field
            LoginTextField(
              hintText: 'كلمة المرور',
              label: 'كلمة المرور',
              icon: Icons.lock,
              obscureText: false,
              controller: controller.monitoringPasswordController,
              validator: controller.validatePassword,
              showToggleVisibilityIcon: false,
            ),
            SizedBox(height: height * 0.02),
          ],
        ),
      ),
    );
  }

  Widget _buildUnitFields(
    AdminConfigurationController controller,
    bool isDark,
    double width,
    double height,
  ) {
    return Column(
      children: [
        SizedBox(
          height: height * .07,
        ),
        // Unit Logo
        Center(
          child: Stack(
            children: [
              Obx(() => Container(
                    width: 160,
                    height: 160,
                    decoration: BoxDecoration(
                      color: Colors.grey[200],
                      borderRadius: BorderRadius.circular(100),
                    ),
                    child: controller.unitLogoPath.value.isNotEmpty
                        ? Image.file(
                            File(controller.unitLogoPath.value),
                            fit: BoxFit.contain,
                            errorBuilder: (context, error, stackTrace) =>
                                const Icon(
                              Icons.image,
                              size: 50,
                            ),
                          )
                        : const Icon(Icons.image,
                            size: 100, color: Colors.grey),
                  )),
              Positioned(
                bottom: 0,
                right: 0,
                child: CircleAvatar(
                  backgroundColor: AppColor.primaryColor,
                  radius: 30,
                  child: IconButton(
                    icon: const Icon(Icons.camera_alt, color: Colors.white),
                    onPressed: () => controller.pickUnitLogo(),
                  ),
                ),
              ),
            ],
          ),
        ),
        // SizedBox(height: height * 0.02),
        // Obx(() => controller.unitLogoPath.value.isNotEmpty
        //     ? Padding(
        //         padding: const EdgeInsets.symmetric(horizontal: 20),
        //         child: Text(
        //           'مسار الشعار: ${controller.unitLogoPath.value}',
        //           style: TextStyle(
        //             color: isDark ? Colors.white70 : Colors.black54,
        //             fontSize: 12,
        //           ),
        //         ),
        //       )
        //     : const SizedBox.shrink()),

        SizedBox(height: height * 0.06),
        Center(
          child: SizedBox(
            width: width * .55,
            child: LoginTextField(
              hintText: 'اسم الوحدة',
              label: 'اسم الوحدة',
              icon: Icons.business,
              controller: controller.unitNameController,
              validator: controller.validateUnitName,
              obscureText: false,
            ),
          ),
        ),
      ],
    );
  }

  // Widget _buildAdminFields(
  //   AdminConfigurationController controller,
  //   bool isDark,
  //   double width,
  //   double height,
  // ) {
  // return Column(
  //   children: [
  //     // Username Field
  //     LoginTextField(
  //       hintText: 'اسم الأدمن',
  //       icon: Icons.person,
  //       controller: controller.adminUsernameController,
  //       validator: controller.validateUsername,
  //     ),
  //     SizedBox(height: height * 0.02),

  //     // Password Field
  //     LoginTextField(
  //       hintText: 'كلمة المرور',
  //       icon: Icons.lock,
  //       obscureText: true,
  //       controller: controller.adminPasswordController,
  //       validator: controller.validatePassword,
  //       showToggleVisibilityIcon: true,
  //     ),
  //     SizedBox(height: height * 0.02),

  //     // Confirm Password Field
  //     LoginTextField(
  //       hintText: 'تأكيد كلمة المرور',
  //       icon: Icons.lock_outline,
  //       obscureText: true,
  //       controller: controller.adminConfirmPasswordController,
  //       validator: controller.validatePassword,
  //     ),
  //   ],
  // );
  // }
}
