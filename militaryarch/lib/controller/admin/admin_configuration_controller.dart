import 'package:get/get.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import '../../core/database/db_handler.dart';
import '../../core/services/services.dart';

class AdminConfigurationController extends GetxController {
  final MyServices _services = Get.find<MyServices>();
  // Form key for validation
  final formKey = GlobalKey<FormState>();

  // Text editing controllers for القائد
  final TextEditingController leaderUsernameController =
      TextEditingController();
  final TextEditingController leaderDisplayNameController =
      TextEditingController();

  final TextEditingController leaderPasswordController =
      TextEditingController();
  final TextEditingController leaderConfirmPasswordController =
      TextEditingController();
  final TextEditingController leaderJobController = TextEditingController();
  final RxString leaderPhotoPath = ''.obs;

  // Text editing controllers for المتابعة
  final TextEditingController monitoringUsernameController =
      TextEditingController();
  final TextEditingController monitoringPasswordController =
      TextEditingController();
  final TextEditingController monitoringConfirmPasswordController =
      TextEditingController();

  // Text editing controllers for الوحدة (used with القائد)
  final TextEditingController unitNameController = TextEditingController();
  final RxString unitLogoPath = ''.obs;

  // Text editing controllers for Admin
  final TextEditingController adminUsernameController = TextEditingController();
  final TextEditingController adminPasswordController = TextEditingController();
  final TextEditingController adminConfirmPasswordController =
      TextEditingController();

  // Observable variables
  final RxBool isLoading = false.obs;
  final RxString error = ''.obs;
  final RxString selectedRole = 'القائد'.obs;

  // Database handler
  final SqlDb _db = SqlDb();

  // Load user data from database
  Future<void> loadUserData() async {
    try {
      isLoading.value = true;
      error.value = '';

      switch (selectedRole.value) {
        case 'القائد':
          await _loadLeaderAndUnitData();
          break;
        case 'المتابعة':
          await _loadMonitoringData();
          break;
        case 'الوحدة':
          await _loadLeaderAndUnitData(); // Load the same data as القائد
          break;
        default:
          await _loadLeaderAndUnitData();
          break;
        // case 'الأدمن':
        //   await _loadAdminData();
        //   break;
      }
    } catch (e) {
      error.value = 'حدث خطأ أثناء تحميل البيانات';
      } finally {
      isLoading.value = false;
    }
  }

  Future<void> _loadAdminData() async {
    final result =
        await _db.readData("SELECT * FROM users WHERE role = 1 LIMIT 1");

    if (result.isNotEmpty) {
      final user = result.first;
      adminUsernameController.text = user['username'] ?? '';
      adminPasswordController.text = user['password'] ?? '';
    } else {
      adminUsernameController.text = '';
      adminPasswordController.text = '';
    }
  }

  Future<void> _loadLeaderAndUnitData() async {
    final result =
        await _db.readData("SELECT * FROM users WHERE role = 3 LIMIT 1");

    if (result.isNotEmpty) {
      final user = result.first;
      leaderUsernameController.text = user['username'] ?? '';
      leaderDisplayNameController.text = user['display_name'] ?? '';
      leaderJobController.text = user['job_name'] ?? '';
      var photo = user['photo_path'] ?? '';
      if ((photo.isEmpty || photo == 'commandor.png') &&
          _services.sharedPreferences.containsKey('admin_configured_commander_photo')) {
        photo = _services.sharedPreferences.getString('admin_configured_commander_photo') ?? '';
      }
      leaderPhotoPath.value = photo;
      unitNameController.text = user['unit_name'] ?? '';
      unitLogoPath.value = user['unit_logo_path'] ?? '';
      leaderPasswordController.text = user['password'] ?? '';
    } else {
      leaderUsernameController.text = '';
      leaderDisplayNameController.text = '';
      leaderJobController.text = '';
      leaderPhotoPath.value =
          _services.sharedPreferences.getString('admin_configured_commander_photo') ?? '';
      unitNameController.text = '';
      unitLogoPath.value = '';
      leaderPasswordController.text = '';
    }
  }

  Future<void> _loadMonitoringData() async {
    final result =
        await _db.readData("SELECT * FROM users WHERE role = 2 LIMIT 1");

    if (result.isNotEmpty) {
      final user = result.first;
      monitoringUsernameController.text = user['username'] ?? '';
      monitoringPasswordController.text = user['password'] ?? '';
    } else {
      monitoringUsernameController.text = '';
      monitoringPasswordController.text = '';
    }
  }

  // Update user data in database
  Future<void> updateUserData() async {
    if (!validateForm()) return;

    try {
      isLoading.value = true;
      error.value = '';

      switch (selectedRole.value) {
        case 'القائد':
        case 'الوحدة':
          await _updateLeaderAndUnitData();
          break;
        case 'المتابعة':
          await _updateMonitoringData();
          break;
      }

      showStatusSnackbar(
        'تم التحديث',
        'تم تحديث البيانات بنجاح',
        isSuccess: true,
      );
    } catch (e) {
      error.value = 'حدث خطأ أثناء تحديث البيانات';
      showStatusSnackbar(
        'خطأ',
        error.value,
        isSuccess: false,
      );
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> _updateAdminData() async {
    final existingUser =
        await _db.readData("SELECT * FROM users WHERE role = 1 LIMIT 1");

    if (existingUser.isEmpty) {
      // Insert a full new user if not found
      await _db.insertData(
          "INSERT INTO users (username, password, role, photo_path, job_name, unit_name, unit_logo_path, rank_id, biometric_login , branch_code) "
          "VALUES ('admin', '${adminPasswordController.text}', 1, 'admin.png', "
          "'admin', 'unit name', 'unitlogo.png', '3', 0 , '')");
    } else {
      // Only update the password, NOT the username
      await _db.updateData(
          "UPDATE users SET password = '${adminPasswordController.text}' "
          "WHERE role = 1");
    }
  }

  Future<void> _updateLeaderAndUnitData() async {
    final existingUser =
        await _db.readData("SELECT * FROM users WHERE role = 3 LIMIT 1");

    if (existingUser.isEmpty) {
      await _db.insertData(
          "INSERT INTO users (username, display_name, password, role, photo_path, job_name, unit_name, unit_logo_path, rank_id, biometric_login , branch_code) "
          "VALUES ('${leaderUsernameController.text}', '${leaderDisplayNameController.text}', '${leaderPasswordController.text}', 3, '${leaderPhotoPath.value}', "
          "'${leaderJobController.text}', '${unitNameController.text}', '${unitLogoPath.value}', '1', 0 , null)");
    } else {
      await _db.updateData("UPDATE users SET "
          "username = '${leaderUsernameController.text}', "
          "display_name = '${leaderDisplayNameController.text}', "
          "password = '${leaderPasswordController.text}', "
          "photo_path = '${leaderPhotoPath.value}', "
          "job_name = '${leaderJobController.text}', "
          "unit_name = '${unitNameController.text}', "
          "unit_logo_path = '${unitLogoPath.value}' "
          "WHERE role = 3");
    }

    if (leaderPhotoPath.value.isNotEmpty) {
      await _services.sharedPreferences.setString(
        'admin_configured_commander_photo',
        leaderPhotoPath.value,
      );
    }
  }

  Future<void> _updateMonitoringData() async {
    final existingUser =
        await _db.readData("SELECT * FROM users WHERE role = 2 LIMIT 1");

    if (existingUser.isEmpty) {
      await _db.insertData(
          "INSERT INTO users (username, password, role, photo_path, job_name, unit_name, unit_logo_path, rank_id, biometric_login) "
          "VALUES ('${monitoringUsernameController.text}', '${monitoringPasswordController.text}', 2, '', "
          "'المتابعة', 'الوحدة', '', '1', 0)");
    } else {
      await _db.updateData(
          "UPDATE users SET username = '${monitoringUsernameController.text}', "
          "password = '${monitoringPasswordController.text}' "
          "WHERE role = 2");
    }
  }

  // Validate form based on selected role
  bool validateForm() {
    return formKey.currentState?.validate() ?? false;
  }

  // Validate username
  String? validateUsername(String? value) {
    if (value == null || value.isEmpty) {
      return 'يرجى إدخال اسم المستخدم';
    }
    if (value.length < 3) {
      return 'يجب أن يكون اسم المستخدم 3 أحرف على الأقل';
    }
    return null;
  }

  // Validate password
  String? validatePassword(String? value) {
    if (value == null || value.isEmpty) {
      return 'يرجى إدخال كلمة المرور';
    }
    if (value.length < 6) {
      return 'يجب أن تكون كلمة المرور 6 أحرف على الأقل';
    }
    return null;
  }

  // Validate job name
  String? validateJobName(String? value) {
    if (value == null || value.isEmpty) {
      return 'يرجى إدخال الوظيفة';
    }
    return null;
  }

  // Validate unit name
  String? validateUnitName(String? value) {
    if (value == null || value.isEmpty) {
      return 'يرجى إدخال اسم الوحدة';
    }
    return null;
  }

  // Pick unit definition file
  Future<void> pickUnitDefinitionFile() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );

      if (result != null) {
        // Here you can handle the selected JSON file
        }
    } catch (e) {
      error.value = 'حدث خطأ أثناء اختيار الملف';
      }
  }

  // Pick commander photo
  Future<void> pickCommanderPhoto() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        allowMultiple: false,
      );

      if (result != null) {
        leaderPhotoPath.value = result.files.single.path!;
      }
    } catch (e) {
      error.value = 'حدث خطأ أثناء اختيار الصورة';
      }
  }

  // Pick unit logo
  Future<void> pickUnitLogo() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        allowMultiple: false,
      );

      if (result != null) {
        unitLogoPath.value = result.files.single.path!;
      }
    } catch (e) {
      error.value = 'حدث خطأ أثناء اختيار الشعار';
      }
  }

  @override
  void onInit() {
    super.onInit();
    // Ensure initial selection is properly set
    selectedRole.value = 'القائد';
    loadUserData();
  }

  @override
  void onClose() {
    leaderUsernameController.dispose();
    leaderPasswordController.dispose();
    leaderDisplayNameController.dispose();
    leaderConfirmPasswordController.dispose();
    leaderJobController.dispose();
    monitoringUsernameController.dispose();
    monitoringPasswordController.dispose();
    monitoringConfirmPasswordController.dispose();
    unitNameController.dispose();
    adminUsernameController.dispose();
    adminPasswordController.dispose();
    adminConfirmPasswordController.dispose();
    super.onClose();
  }
}
