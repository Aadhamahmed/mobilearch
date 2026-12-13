import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/auth/remember_me_session.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/core/services/app_settings_service.dart';

import 'file_download_status.dart';

class NewDocumentInfo {
  final DocumentInboxKind kind;
  final String documentId;
  final String title;

  const NewDocumentInfo({
    required this.kind,
    required this.documentId,
    required this.title,
  });
}

class NewDocumentNotifier {
  NewDocumentNotifier._();

  static final AudioPlayer _player = AudioPlayer();

  static Future<void> notify(List<NewDocumentInfo> docs) async {
    if (docs.isEmpty) return;
    if (!RememberMeSession.hasActiveSession()) return;

    final summary = _summaryText(docs);
    if (summary == null) return;

    // الصوت فورًا بدون انتظار اكتمال التشغيل — عشان ما يتأخرش عن ظهور المكاتبة.
    alertSoundSoon();

    if (!RememberMeSession.hasActiveSession()) return;
    showStatusSnackbar('مكاتبات جديدة', summary);
  }

  /// تشغيل الصوت فقط (لا ينتظر) — يُستدعى قبل تحديث واجهة الصندوق.
  static void alertSoundSoon() {
    unawaited(_playAlertSound());
  }

  /// سناك بار فقط بدون صوت (بعد ما الصوت اشتغل مبكرًا).
  static void showSnackbarOnly(List<NewDocumentInfo> docs) {
    if (docs.isEmpty) return;
    if (!RememberMeSession.hasActiveSession()) return;
    final summary = _summaryText(docs);
    if (summary == null) return;
    showStatusSnackbar('مكاتبات جديدة', summary);
  }

  static String? _summaryText(List<NewDocumentInfo> docs) {
    final wared = docs.where((d) => d.kind == DocumentInboxKind.wared).length;
    final sader = docs.where((d) => d.kind == DocumentInboxKind.sader).length;
    final parts = <String>[];
    if (wared > 0) parts.add('$wared وارد');
    if (sader > 0) parts.add('$sader صادر');
    if (parts.isEmpty) return null;
    return parts.join(' + ');
  }

  static Future<void> _playAlertSound() async {
    try {
      if (Get.isRegistered<AppSettingsService>()) {
        final muted =
            await Get.find<AppSettingsService>().isNotificationSoundMuted();
        if (muted) return;
      }
      await _player.stop();
      await _player.setReleaseMode(ReleaseMode.stop);
      await _player.setVolume(1.0);
      // لا ننتظر اكتمال الملف — play يبدأ التشغيل ويرجع.
      unawaited(_player.play(AssetSource('sounds/bell.wav')));
    } catch (_) {
      // الصوت اختياري — الإشعار النصي يظهر حتى لو فشل التشغيل
    }
  }

  static void dismiss() {
    dismissStatusSnackbar();
  }
}
