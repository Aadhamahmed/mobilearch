import 'package:get/get.dart';

import '../database/db_handler.dart';

class AppSettingsKeys {
  static const burnDistributionsOnPdf = 'burn_distributions_on_pdf';
  static const muteNotificationSound = 'mute_notification_sound';
  static const muteCommitmentSound = 'mute_commitment_sound';
  static const muteNoteReminderSound = 'mute_note_reminder_sound';
  static const remindSignatureWared = 'remind_signature_wared';
}

/// إعدادات التطبيق العامة.
class AppSettingsService extends GetxService {
  final SqlDb _db = SqlDb();
  bool? _burnDistributionsCache;
  bool? _muteNotificationSoundCache;
  bool? _muteCommitmentSoundCache;
  bool? _muteNoteReminderSoundCache;
  bool? _remindSignatureWaredCache;

  Future<bool> shouldBurnDistributionsOnPdf({bool forceRefresh = false}) async {
    if (!forceRefresh && _burnDistributionsCache != null) {
      // ignore: avoid_print
      print(
          '[OFFLINE-SAVE-BURN] قراءة من الكاش: burn=$_burnDistributionsCache');
      return _burnDistributionsCache!;
    }

    final rows = await _db.readData(
      "SELECT value FROM app_settings WHERE key = '${AppSettingsKeys.burnDistributionsOnPdf}' LIMIT 1",
    );

    if (rows.isEmpty) {
      _burnDistributionsCache = true;
      // ignore: avoid_print
      print('[OFFLINE-SAVE-BURN] مفيش صف في app_settings → افتراضي burn=true');
      return true;
    }

    final raw = rows.first['value']?.toString().trim() ?? '1';
    _burnDistributionsCache = raw == '1' || raw.toLowerCase() == 'true';
    // ignore: avoid_print
    print(
        '[OFFLINE-SAVE-BURN] من DB: raw="$raw" → burn=$_burnDistributionsCache');
    return _burnDistributionsCache!;
  }

  Future<void> setBurnDistributionsOnPdf(bool value) async {
    await _upsertSetting(AppSettingsKeys.burnDistributionsOnPdf, value);
    _burnDistributionsCache = value;
  }

  Future<bool> isNotificationSoundMuted({bool forceRefresh = false}) async {
    if (!forceRefresh && _muteNotificationSoundCache != null) {
      return _muteNotificationSoundCache!;
    }

    final rows = await _db.readData(
      "SELECT value FROM app_settings WHERE key = '${AppSettingsKeys.muteNotificationSound}' LIMIT 1",
    );

    if (rows.isEmpty) {
      _muteNotificationSoundCache = false;
      return false;
    }

    final raw = rows.first['value']?.toString().trim() ?? '0';
    _muteNotificationSoundCache = raw == '1' || raw.toLowerCase() == 'true';
    return _muteNotificationSoundCache!;
  }

  Future<void> setNotificationSoundMuted(bool value) async {
    await _upsertSetting(AppSettingsKeys.muteNotificationSound, value);
    _muteNotificationSoundCache = value;
  }

  Future<bool> isCommitmentSoundMuted({bool forceRefresh = false}) async {
    if (!forceRefresh && _muteCommitmentSoundCache != null) {
      return _muteCommitmentSoundCache!;
    }

    final rows = await _db.readData(
      "SELECT value FROM app_settings WHERE key = '${AppSettingsKeys.muteCommitmentSound}' LIMIT 1",
    );

    if (rows.isEmpty) {
      _muteCommitmentSoundCache = false;
      return false;
    }

    final raw = rows.first['value']?.toString().trim() ?? '0';
    _muteCommitmentSoundCache = raw == '1' || raw.toLowerCase() == 'true';
    return _muteCommitmentSoundCache!;
  }

  Future<void> setCommitmentSoundMuted(bool value) async {
    await _upsertSetting(AppSettingsKeys.muteCommitmentSound, value);
    _muteCommitmentSoundCache = value;
  }

  Future<bool> isNoteReminderSoundMuted({bool forceRefresh = false}) async {
    if (!forceRefresh && _muteNoteReminderSoundCache != null) {
      return _muteNoteReminderSoundCache!;
    }

    final rows = await _db.readData(
      "SELECT value FROM app_settings WHERE key = '${AppSettingsKeys.muteNoteReminderSound}' LIMIT 1",
    );

    if (rows.isEmpty) {
      _muteNoteReminderSoundCache = false;
      return false;
    }

    final raw = rows.first['value']?.toString().trim() ?? '0';
    _muteNoteReminderSoundCache = raw == '1' || raw.toLowerCase() == 'true';
    return _muteNoteReminderSoundCache!;
  }

  Future<void> setNoteReminderSoundMuted(bool value) async {
    await _upsertSetting(AppSettingsKeys.muteNoteReminderSound, value);
    _muteNoteReminderSoundCache = value;
  }

  /// التذكير بالتوقيع قبل «حفظ وإرسال» في الوارد حديثاً (افتراضي: مقفول).
  Future<bool> isSignatureReminderEnabled({bool forceRefresh = false}) async {
    if (!forceRefresh && _remindSignatureWaredCache != null) {
      return _remindSignatureWaredCache!;
    }

    final rows = await _db.readData(
      "SELECT value FROM app_settings WHERE key = '${AppSettingsKeys.remindSignatureWared}' LIMIT 1",
    );

    if (rows.isEmpty) {
      _remindSignatureWaredCache = false;
      return false;
    }

    final raw = rows.first['value']?.toString().trim() ?? '0';
    _remindSignatureWaredCache = raw == '1' || raw.toLowerCase() == 'true';
    return _remindSignatureWaredCache!;
  }

  Future<void> setSignatureReminderEnabled(bool value) async {
    await _upsertSetting(AppSettingsKeys.remindSignatureWared, value);
    _remindSignatureWaredCache = value;
  }

  Future<void> _upsertSetting(String key, bool value) async {
    final dbValue = value ? '1' : '0';
    final rows = await _db.readData(
      "SELECT key FROM app_settings WHERE key = '$key' LIMIT 1",
    );

    if (rows.isEmpty) {
      await _db.insertData(
        "INSERT INTO app_settings (key, value) VALUES ('$key', '$dbValue')",
      );
    } else {
      await _db.updateData(
        "UPDATE app_settings SET value = '$dbValue' WHERE key = '$key'",
      );
    }
  }
}
