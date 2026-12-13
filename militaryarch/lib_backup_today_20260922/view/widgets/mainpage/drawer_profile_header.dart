import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/core/api/app_mode.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/constant/imageasset.dart';
import 'package:newmsdcarcheive/core/services/connection_service.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/core/utils/military_rank_formatter.dart';

/// ترويسة الـ Sidebar: شعار واسم التطبيق، وتظهر بطاقة القائد ومؤشر الاتصال للمدير والنائب فقط
class DrawerProfileHeader extends StatelessWidget {
  final bool extended;
  final bool isDark;

  const DrawerProfileHeader({
    super.key,
    required this.extended,
    required this.isDark,
  });

  Map<String, dynamic>? _getUserData() {
    try {
      if (!Get.isRegistered<MyServices>()) return null;
      final services = Get.find<MyServices>();
      final str = services.sharedPreferences.getString('user_data');
      if (str != null && str.isNotEmpty) {
        final decoded = json.decode(str);
        if (decoded is Map<String, dynamic>) return decoded;
      }
    } catch (_) {}
    return null;
  }

  /// التحقق من أن المستخدم الحالي هو المدير أو النائب فقط (استبعاد Admin و Office)
  bool _isManagerOrDeputy(Map<String, dynamic>? userData) {
    if (userData == null) return false;

    dynamic roleVal = userData['role'];
    if (roleVal == null && Get.isRegistered<MainPageController>()) {
      roleVal = Get.find<MainPageController>().userRole.value;
    }
    final int? roleInt =
        roleVal is int ? roleVal : int.tryParse(roleVal?.toString() ?? '');

    // 1. استبعاد صريح للـ Admin (1) والـ Office (2)
    if (roleInt == 1 || roleInt == 2) {
      return false;
    }

    // 2. دور المدير والنائب في النظام هو role == 3
    if (roleInt == 3) {
      return true;
    }

    // 3. فحص مستوى الإدارة (1: مدير، 2: نائب)
    final mgr = (userData['mgr_level'] ??
            (Get.isRegistered<MyServices>()
                ? Get.find<MyServices>()
                    .sharedPreferences
                    .getString('mgr_level')
                : null))
        ?.toString()
        .trim();
    if (mgr == '1' || mgr == '2') {
      return true;
    }

    // 4. فحص المسمى الوظيفي
    final job = userData['job_name']?.toString().trim() ?? '';
    if (job.contains('مدير') || job.contains('نائب') || job.contains('قائد')) {
      return true;
    }

    return false;
  }

  @override
  Widget build(BuildContext context) {
    final userData = _getUserData();
    final bool showProfile = _isManagerOrDeputy(userData);

    var photoPath = userData?['photo_path']?.toString().trim() ?? '';
    if (photoPath.isEmpty ||
        photoPath == 'commandor.png' ||
        !File(photoPath).existsSync()) {
      if (Get.isRegistered<MyServices>()) {
        final adminBackupPhoto = Get.find<MyServices>()
                .sharedPreferences
                .getString('admin_configured_commander_photo') ??
            '';
        if (adminBackupPhoto.isNotEmpty && File(adminBackupPhoto).existsSync()) {
          photoPath = adminBackupPhoto;
        }
      }
    }
    final rawName = userData?['display_name']?.toString().trim() ?? '';
    final displayName = (rawName.isNotEmpty && rawName != 'No Name Available')
        ? MilitaryRankFormatter.formatRankAndName(rawName)
        : 'القائد';

    var jobName = userData?['job_name']?.toString().trim() ?? '';
    if (jobName.isEmpty || jobName == 'No Job Available') {
      final mgr = (userData?['mgr_level'] ??
              (Get.isRegistered<MyServices>()
                  ? Get.find<MyServices>()
                      .sharedPreferences
                      .getString('mgr_level')
                  : null))
          ?.toString()
          .trim() ?? '';
      if (mgr == '1') {
        jobName = 'المدير';
      } else if (mgr == '2') {
        jobName = 'النائب';
      } else {
        jobName = 'أرشيف القائد';
      }
    }

    File? imageFile;
    if (photoPath.isNotEmpty) {
      final file = File(photoPath);
      if (file.existsSync()) {
        imageFile = file;
      }
    }

    final headerBgColor =
        isDark ? const Color(0xFF002B46) : AppColor.thirdColor;
    final cardBorderColor = (isDark ? Colors.white : AppColor.primaryColor)
        .withValues(alpha: 0.12);

    final double avatarSize = extended ? 40.0 : 32.0;
    final double logoSize = extended ? 46.0 : 36.0;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.symmetric(
        horizontal: extended ? 14.0 : 8.0,
        vertical: 14.0,
      ),
      margin: const EdgeInsets.only(bottom: 14.0),
      decoration: BoxDecoration(
        color: headerBgColor,
        border: Border(
          bottom: BorderSide(color: cardBorderColor, width: 1.0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.06),
            offset: const Offset(0, 2),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 1. الشعار واسم التطبيق في الأعلى دائماً
          Image.asset(
            AppImageAsset.logo,
            height: logoSize,
            width: logoSize,
            fit: BoxFit.contain,
          ),
          if (extended) ...[
            const SizedBox(height: 6),
            Text(
              'الأرشيف الإلكتروني',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15,
                color: isDark ? Colors.white : AppColor.primaryColor,
                fontFamily: 'cairo',
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'أرشيف القائد',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white70 : AppColor.secondaryColor,
                fontFamily: 'cairo',
              ),
            ),
          ],

          // 2. بطاقة القائد والنائب فقط (لا تظهر للـ admin أو الـ office)
          if (showProfile) ...[
            Container(
              margin: EdgeInsets.symmetric(
                vertical: extended ? 7.0 : 5.0,
                horizontal: extended ? 20.0 : 8.0,
              ),
              height: 1.0,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(1),
                gradient: LinearGradient(
                  colors: [
                    Colors.transparent,
                    (isDark ? Colors.white : AppColor.primaryColor)
                        .withValues(alpha: isDark ? 0.35 : 0.22),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 0.5, 1.0],
                ),
              ),
            ),
            Obx(() {
              final isRegistered = Get.isRegistered<ConnectionService>();
              final isOnline = isRegistered
                  ? Get.find<ConnectionService>().currentMode.value ==
                      AppMode.online
                  : false;

              final avatarWidget = _buildAvatarWithStatus(
                context: context,
                imageFile: imageFile,
                isOnline: isOnline,
                size: avatarSize,
                indicatorOnTop: true,
              );

              if (!extended) {
                return Tooltip(
                  message: '$displayName\n$jobName',
                  preferBelow: false,
                  child: avatarWidget,
                );
              }

              return Row(
                children: [
                  avatarWidget,
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // السطر الأول: الرتبة والاسم مع تقليص تلقائي للحجم
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            displayName,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                              color:
                                  isDark ? Colors.white : AppColor.primaryColor,
                              fontFamily: 'cairo',
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        // السطر الثاني: الوظيفة (المدير / النائب)
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            jobName,
                            maxLines: 1,
                            style: TextStyle(
                              fontSize: 11,
                              color:
                                  (isDark ? Colors.white70 : Colors.black54),
                              fontFamily: 'cairo',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            }),
          ],
        ],
      ),
    );
  }

  /// بناء الصورة مع نقطة الحالة المتوهجة
  Widget _buildAvatarWithStatus({
    required BuildContext context,
    required File? imageFile,
    required bool isOnline,
    required double size,
    required bool indicatorOnTop,
  }) {
    final ledColor =
        isOnline ? const Color(0xFF22C55E) : const Color(0xFFEF4444);
    final borderColor = isDark ? const Color(0xFF002B46) : AppColor.thirdColor;

    return Stack(
      clipBehavior: Clip.none,
      children: [
        // إطار الصورة الخارجي
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: (isDark ? Colors.white : AppColor.primaryColor)
                .withValues(alpha: 0.08),
            border: Border.all(
              color: (isDark ? Colors.white70 : AppColor.primaryColor)
                  .withValues(alpha: 0.35),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.12),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          padding: const EdgeInsets.all(2),
          child: ClipOval(
            child: imageFile != null
                ? Image.file(
                    imageFile,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => _buildFallbackIcon(size),
                  )
                : _buildFallbackIcon(size),
          ),
        ),

        // نقطة الحالة في الركن العلوي بدون shadow وبحجم أصغر
        Positioned(
          top: indicatorOnTop ? -1 : null,
          bottom: indicatorOnTop ? null : -1,
          right: -1,
          child: Container(
            padding: const EdgeInsets.all(1.5),
            decoration: BoxDecoration(
              color: borderColor,
              shape: BoxShape.circle,
            ),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeInOut,
              width: size * 0.20,
              height: size * 0.20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ledColor,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFallbackIcon(double size) {
    return Container(
      color: (isDark ? Colors.white : AppColor.primaryColor)
          .withValues(alpha: 0.1),
      alignment: Alignment.center,
      child: Icon(
        Icons.person,
        size: size * 0.6,
        color: isDark ? Colors.white70 : AppColor.primaryColor,
      ),
    );
  }
}
