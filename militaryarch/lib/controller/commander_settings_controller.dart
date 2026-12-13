import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/core/api/real_api_mapper.dart';
import 'package:newmsdcarcheive/core/commitments/commitment_reminder_service.dart';
import 'package:newmsdcarcheive/core/database/db_handler.dart';
import 'package:newmsdcarcheive/core/notes/note_reminder_service.dart';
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
  final RxBool muteCommitmentSound = false.obs;
  final RxBool remindSignature = false.obs;
  final RxBool isRemindSignatureLoading = false.obs;
  final RxBool muteNoteReminderSound = false.obs;
  final RxBool isNoteReminderMuteLoading = false.obs;
  final RxBool isMuteLoading = false.obs;
  final RxBool isCommitmentMuteLoading = false.obs;
  final SqlDb _db = SqlDb();
  final MyServices services = Get.find<MyServices>();
  final AppSettingsService _settings = Get.find<AppSettingsService>();

  bool get isLeadership {
    if (Get.isRegistered<MainPageController>()) {
      return Get.find<MainPageController>().isLeadership;
    }
    try {
      final prefs = services.sharedPreferences;
      final direct =
          RealApiMapper.normalizeNumericId(prefs.getString('mgr_level'));
      if (direct == '1' || direct == '2') return true;

      for (final key in ['login_user', 'user_data']) {
        final raw = prefs.getString(key);
        if (raw == null || raw.isEmpty) continue;
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final lvl = RealApiMapper.normalizeNumericId(
            decoded['mgr_level'] ?? decoded['MGR_LEVEL'],
          );
          if (lvl == '1' || lvl == '2') return true;
        }
      }
    } catch (_) {}
    return false;
  }

  @override
  void onInit() {
    super.onInit();
    _loadMuteSetting();
  }

  Future<void> _loadMuteSetting() async {
    muteNotificationSound.value =
        await _settings.isNotificationSoundMuted(forceRefresh: true);
    muteCommitmentSound.value =
        await _settings.isCommitmentSoundMuted(forceRefresh: true);
    muteNoteReminderSound.value =
        await _settings.isNoteReminderSoundMuted(forceRefresh: true);
    remindSignature.value =
        await _settings.isSignatureReminderEnabled(forceRefresh: true);
  }

  Future<void> setRemindSignature(bool value) async {
    if (remindSignature.value == value) return;
    isRemindSignatureLoading.value = true;
    try {
      await _settings.setSignatureReminderEnabled(value);
      remindSignature.value = value;
      showStatusSnackbar(
        'تم التحديث',
        value
            ? 'تم تفعيل التذكير بالتوقيع في الوارد'
            : 'تم إيقاف التذكير بالتوقيع في الوارد',
        isSuccess: true,
        isBottom: true,
      );
    } catch (_) {
      showStatusSnackbar(
        'خطأ',
        'تعذر حفظ الإعداد',
        isSuccess: false,
        isBottom: true,
      );
    } finally {
      isRemindSignatureLoading.value = false;
    }
  }

  Future<void> setMuteNoteReminderSound(bool value) async {
    if (muteNoteReminderSound.value == value) return;
    isNoteReminderMuteLoading.value = true;
    try {
      await _settings.setNoteReminderSoundMuted(value);
      muteNoteReminderSound.value = value;
      if (Get.isRegistered<NoteReminderService>()) {
        unawaited(Get.find<NoteReminderService>().reschedule());
      }
      showStatusSnackbar(
        'تم التحديث',
        value
            ? 'تم كتم صوت منبّهات الملاحظات'
            : 'تم تفعيل صوت منبّهات الملاحظات',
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
      isNoteReminderMuteLoading.value = false;
    }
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

  Future<void> setMuteCommitmentSound(bool value) async {
    if (muteCommitmentSound.value == value) return;
    isCommitmentMuteLoading.value = true;
    try {
      await _settings.setCommitmentSoundMuted(value);
      muteCommitmentSound.value = value;
      if (Get.isRegistered<CommitmentReminderService>()) {
        unawaited(Get.find<CommitmentReminderService>().rescheduleFromCache());
      }
      showStatusSnackbar(
        'تم التحديث',
        value ? 'تم كتم صوت الالتزامات' : 'تم تفعيل صوت الالتزامات',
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
      isCommitmentMuteLoading.value = false;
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
