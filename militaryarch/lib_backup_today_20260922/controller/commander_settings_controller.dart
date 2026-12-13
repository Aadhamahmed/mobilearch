import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/database/db_handler.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/core/services/app_settings_service.dart';
import 'package:newmsdcarcheive/core/services/services.dart';

class CommanderSettingsController extends GetxController {
  final formKey = GlobalKey<FormState>();
  final currentPasswordController = TextEditingController();
  final newPasswordController = TextEditingController();
  final confirmPasswordController = TextEditingController();

  final RxBool isLoading = false.obs;
  final RxBool muteNotificationSound = false.obs;
  final RxBool isMuteLoading = false.obs;
  final SqlDb _db = SqlDb();
  final MyServices services = Get.find<MyServices>();
  final AppSettingsService _settings = Get.find<AppSettingsService>();

  @override
  void onInit() {
    super.onInit();
    _loadMuteSetting();
  }

  Future<void> _loadMuteSetting() async {
    muteNotificationSound.value =
        await _settings.isNotificationSoundMuted(forceRefresh: true);
  }

  Future<void> setMuteNotificationSound(bool value) async {
    if (muteNotificationSound.value == value) return;
    isMuteLoading.value = true;
    try {
      await _settings.setNotificationSoundMuted(value);
      muteNotificationSound.value = value;
      showStatusSnackbar(
        'تم التحديث',
        value ? 'تم كتم صوت الإشعارات' : 'تم تفعيل صوت الإشعارات',
        isSuccess: true,
        isBottom: true,
      );
    } catch (_) {
      showStatusSnackbar(
        'خطأ',
        'تعذر حفظ إعداد الصوت',
        isSuccess: false,
        isBottom: true,
      );
    } finally {
      isMuteLoading.value = false;
    }
  }

  String _esc(String value) => value.replaceAll("'", "''");

  Future<String?> _getStoredPassword() async {
    final fromPrefs = services.sharedPreferences.getString('password');
    if (fromPrefs != null && fromPrefs.isNotEmpty) return fromPrefs;

    final result =
        await _db.readData("SELECT password FROM users WHERE role = 3 LIMIT 1");
    if (result.isNotEmpty) {
      return result.first['password']?.toString();
    }
    return null;
  }

  Future<void> changePassword() async {
    if (!(formKey.currentState?.validate() ?? false)) return;

    if (newPasswordController.text != confirmPasswordController.text) {
      showStatusSnackbar(
        'خطأ',
        'كلمة المرور الجديدة غير متطابقة',
        isSuccess: false,
        isBottom: true,
      );
      return;
    }

    try {
      isLoading.value = true;
      final stored = await _getStoredPassword();
      if (stored == null) {
        showStatusSnackbar(
          'خطأ',
          'تعذر العثور على بيانات المستخدم',
          isSuccess: false,
          isBottom: true,
        );
        return;
      }

      if (currentPasswordController.text != stored) {
        showStatusSnackbar(
          'خطأ',
          'كلمة المرور الحالية غير صحيحة',
          isSuccess: false,
          isBottom: true,
        );
        return;
      }

      final newPass = newPasswordController.text.trim();
      await _db.updateData(
        "UPDATE users SET password = '${_esc(newPass)}' WHERE role = 3",
      );
      await services.sharedPreferences.setString('password', newPass);

      currentPasswordController.clear();
      newPasswordController.clear();
      confirmPasswordController.clear();

      showStatusSnackbar(
        'تم التحديث',
        'تم تغيير كلمة المرور بنجاح',
        isSuccess: true,
        isBottom: true,
      );
    } catch (e) {
      showStatusSnackbar(
        'خطأ',
        'حدث خطأ أثناء تغيير كلمة المرور',
        isSuccess: false,
        isBottom: true,
      );
    } finally {
      isLoading.value = false;
    }
  }

  String? validateRequired(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'هذا الحقل مطلوب';
    }
    return null;
  }

  String? validateNewPassword(String? value) {
    final requiredError = validateRequired(value);
    if (requiredError != null) return requiredError;
    if (value!.length < 6) {
      return 'يجب أن تكون كلمة المرور 6 أحرف على الأقل';
    }
    return null;
  }

  @override
  void onClose() {
    currentPasswordController.dispose();
    newPasswordController.dispose();
    confirmPasswordController.dispose();
    super.onClose();
  }
}
