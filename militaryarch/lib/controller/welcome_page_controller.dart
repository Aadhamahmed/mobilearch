import 'dart:convert';
import 'dart:io';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/services/services.dart';

import '../core/constant/routes.dart';
import '../core/database/db_handler.dart';
import '../core/utils/military_rank_formatter.dart';

class WelcomePageController extends GetxController {
  final MyServices services = Get.find<MyServices>();
  final Rx<Map<String, dynamic>?> userData = Rx<Map<String, dynamic>?>(null);
  final RxBool isLoading = true.obs;
  final RxString errorMessage = ''.obs;

  @override
  void onInit() {
    super.onInit();
    loadUserData();
  }

  Future<void> loadUserData() async {
    try {
      isLoading.value = true;
      errorMessage.value = '';

      if (!services.isReady) {
        errorMessage.value = 'Services not initialized';
        return;
      }

      final userDataString = services.sharedPreferences.getString('user_data');
      if (userDataString == null) {
        errorMessage.value = 'No user data found';
        return;
      }

      final Map<String, dynamic> data = json.decode(userDataString);

      // استرجاع اسم القائد من الذاكرة المحفوظة مع الرتبة العسكرية (مثل: عميد / فلان)
      var displayName = data['display_name']?.toString().trim() ?? '';
      if (displayName == 'No Name Available') displayName = '';

      final loginUserStr = services.sharedPreferences.getString('login_user');
      Map<String, dynamic>? loginUserJson;
      if (loginUserStr != null) {
        try {
          final decoded = json.decode(loginUserStr);
          if (decoded is Map<String, dynamic>) {
            loginUserJson = decoded;
          }
        } catch (_) {}
      }

      if (loginUserJson != null) {
        final luName = loginUserJson['display_name']?.toString().trim() ?? '';
        if (luName.isNotEmpty && luName != 'No Name Available') {
          if (MilitaryRankFormatter.hasRankPrefix(luName)) {
            displayName = MilitaryRankFormatter.formatRankAndName(luName);
          } else if (displayName.isEmpty) {
            displayName = luName;
          }
        }
      }

      // ضمان وجود الرتبة العسكرية قبل الاسم
      final db = SqlDb();
      displayName = await MilitaryRankFormatter.ensureRankPrefix(
        db,
        displayName: displayName,
        rankId: (data['rank_id'] ?? loginUserJson?['rank_id'])?.toString(),
        nid: (data['nid'] ?? loginUserJson?['nid'])?.toString(),
      );

      if (displayName.isNotEmpty) {
        data['display_name'] = displayName;
      }

      // استرجاع وظيفة القائد (المدير / النائب)
      var jobName = data['job_name']?.toString().trim() ?? '';
      if (jobName.isEmpty || jobName == 'No Job Available') {
        final mgr = (data['mgr_level'] ?? services.sharedPreferences.getString('mgr_level'))?.toString().trim() ?? '';
        if (mgr == '1') {
          jobName = 'المدير';
        } else if (mgr == '2') {
          jobName = 'النائب';
        } else if (data['role'] == 3) {
          jobName = 'المدير';
        }
      }
      if (jobName.isNotEmpty) {
        data['job_name'] = jobName;
      }

      // استرجاع صورة القائد وضمان عدم فقدانها عند الدخول أونلاين
      var photoPath = data['photo_path']?.toString().trim() ?? '';
      if (photoPath.isEmpty || photoPath == 'commandor.png' || !File(photoPath).existsSync()) {
        final adminBackupPhoto = services.sharedPreferences.getString('admin_configured_commander_photo') ?? '';
        if (adminBackupPhoto.isNotEmpty && File(adminBackupPhoto).existsSync()) {
          data['photo_path'] = adminBackupPhoto;
        } else {
          try {
            final rows = await db.readData("SELECT photo_path FROM users WHERE role = 3 LIMIT 1");
            if (rows.isNotEmpty) {
              final dbPhoto = rows.first['photo_path']?.toString().trim() ?? '';
              if (dbPhoto.isNotEmpty && dbPhoto != 'commandor.png' && File(dbPhoto).existsSync()) {
                data['photo_path'] = dbPhoto;
                await services.sharedPreferences.setString('admin_configured_commander_photo', dbPhoto);
              }
            }
          } catch (_) {}
        }
      }

      userData.value = data;
      } catch (e) {
      errorMessage.value = 'Error loading user data: $e';
      } finally {
      isLoading.value = false;
      await Future.delayed(const Duration(seconds: 3));
      Get.offAllNamed(AppRoute.mainpage);
    }
  }

  bool get isUserDataReady => userData.value != null;
}
