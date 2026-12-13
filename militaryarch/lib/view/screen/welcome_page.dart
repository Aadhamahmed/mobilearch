import 'dart:io';

import 'package:auto_size_text/auto_size_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/welcome_page_controller.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/utils/military_rank_formatter.dart';
import 'package:newmsdcarcheive/view/widgets/login/auth_screen_style.dart';
import 'package:newmsdcarcheive/view/widgets/login/custom_image.dart';

class Welcomepage extends StatelessWidget {
  const Welcomepage({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(WelcomePageController());
    final double width = Get.width;
    final textColor = AuthScreenStyle.primaryTextColor(context);

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final double h = constraints.maxHeight;
          return SingleChildScrollView(
            child: Container(
              height: h,
              decoration: AuthScreenStyle.backgroundDecoration(context),
              child: Stack(
                children: [
                  Positioned(
                      top: h * 0.06,
                      right: width * 0.03,
                      child: CustomImage(
                          h: h * 0.15,
                          w: h * 0.15,
                          path: 'assets/icons/logo1.png')),
                  Positioned(
                      top: h * 0.06,
                      left: width * 0.03,
                      child: CustomImage(
                          h: h * 0.2,
                          w: h * 0.2,
                          path: 'assets/images/nozomlogo.png')),
                  Positioned(
                      bottom: h * 0.04,
                      right: width * 0.03,
                      child: Obx(() {
                        final unitLogoPath =
                            controller.userData.value?['unit_logo_path'] ?? '';
                        return Image.file(
                          File(unitLogoPath),
                          height: h * 0.2,
                          width: h * 0.2,
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) => CustomImage(
                            h: h * 0.2,
                            w: h * 0.2,
                            path: 'assets/images/nozomlogo.png',
                          ),
                        );
                      })),
              Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const SizedBox(
                    height: 25,
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Obx(() {
                        final unitLogoPath =
                            controller.userData.value?['photo_path'] ?? '';
                        return Image.file(
                          File(unitLogoPath),
                          height: h * 0.55,
                          width: h * 0.55 * 0.70502,
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stackTrace) {
                            return Icon(Icons.person,
                                size: h * 0.55 * 0.70502,
                                color: textColor);
                          },
                        );
                      }),
                      Padding(
                        padding: EdgeInsets.all(width * 0.05),
                        child: Column(
                          children: [
                            Obx(() {
                              if (controller.isLoading.value) {
                                return const SpinKitThreeBounce(
                                  color: AppColor.secondaryColor,
                                  size: 28.0,
                                );
                              }

                              if (controller.errorMessage.value.isNotEmpty) {
                                return Text(
                                  controller.errorMessage.value,
                                  style: TextStyle(
                                      color: Colors.red,
                                      fontSize: width * 0.02),
                                );
                              }

                              final user = controller.userData.value;
                              if (user == null) {
                                return Text(
                                  'No user data available',
                                  style: TextStyle(color: textColor),
                                );
                              }

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  AutoSizeText(
                                    "مرحباً بسيادتك",
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: textColor,
                                        fontSize: width * 0.025),
                                    minFontSize: 10,
                                    maxLines: 1,
                                  ),
                                  const SizedBox(
                                    height: 20,
                                  ),
                                  AutoSizeText(
                                    () {
                                      final name = user['display_name']?.toString().trim() ?? '';
                                      if (name.isNotEmpty && name != 'No Name Available') {
                                        return MilitaryRankFormatter.formatRankAndName(name);
                                      }
                                      return 'القائد';
                                    }(),
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: textColor,
                                        fontSize: width * 0.025),
                                    minFontSize: 10,
                                    maxLines: 1,
                                  ),
                                  const SizedBox(
                                    height: 20,
                                  ),
                                  AutoSizeText(
                                    () {
                                      final job = user['job_name']?.toString().trim() ?? '';
                                      if (job.isNotEmpty && job != 'No Job Available') return job;
                                      final mgr = user['mgr_level']?.toString().trim() ?? '';
                                      if (mgr == '1') return 'المدير';
                                      if (mgr == '2') return 'النائب';
                                      return 'المدير';
                                    }(),
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: textColor,
                                        fontSize: width * 0.02),
                                    minFontSize: 10,
                                    maxLines: 1,
                                  ),
                                ],
                              );
                            }),
                            SizedBox(height: h * 0.06),
                            const SpinKitThreeBounce(
                              color: AppColor.secondaryColor,
                              size: 28.0,
                            ),
                          ],
                        ),
                      )
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16.0),
                    child: AutoSizeText(
                      maxLines: 1,
                      minFontSize: 10,
                      'تم التصميم والتنفيذ بواسطة إدارة نظم المعلومات ق.م - مركز إنتاج البرمجيات الرئيسي',
                      style: TextStyle(
                        backgroundColor: Colors.transparent,
                        fontSize: width * 0.012,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              )
            ],
          ),
        ),
      );
    },
  ),
);
  }
}
