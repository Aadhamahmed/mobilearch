import 'package:flutter/material.dart';
import 'package:flutter_spinkit/flutter_spinkit.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/auth/remember_me_session.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/view/widgets/login/auth_screen_style.dart';
import 'package:newmsdcarcheive/view/widgets/login/custom_image.dart';
import 'package:shimmer/shimmer.dart';
import '../../core/constant/routes.dart';

class Splashpage extends StatefulWidget {
  const Splashpage({super.key});

  @override
  State<Splashpage> createState() => _SplashpageState();
}

class _SplashpageState extends State<Splashpage> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(seconds: 4), () async {
      final opened = await RememberMeSession.tryAutoOpen();
      if (opened) return;
      Get.offAllNamed(AppRoute.login);
    });
  }

  @override
  Widget build(BuildContext context) {
    final footerColor = AuthScreenStyle.primaryTextColor(context);

    return SafeArea(
      bottom: true,
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Container(
          decoration: AuthScreenStyle.backgroundDecoration(context),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SizedBox(height: Get.height * 0.11),
              const Column(
                children: [
                  CustomImage(
                    h: 170,
                    w: 170,
                    path: 'assets/icons/logo1.png',
                  ),
                  SpinKitThreeBounce(
                    color: AppColor.secondaryColor,
                    size: 30.0,
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 16.0),
                child: Container(
                  width: double.infinity,
                  color: Colors.transparent,
                  padding: const EdgeInsets.symmetric(vertical: 16.0),
                  child: Shimmer.fromColors(
                    highlightColor: AuthScreenStyle.shimmerHighlight(context),
                    direction: ShimmerDirection.rtl,
                    baseColor: AuthScreenStyle.shimmerBase(context),
                    period: const Duration(seconds: 3),
                    child: Text(
                      'تم التصميم والتنفيذ بواسطة إدارة نظم المعلومات ق.م - مركز إنتاج البرمجيات الرئيسي',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: footerColor,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
