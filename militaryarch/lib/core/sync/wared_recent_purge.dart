import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../database/db_handler.dart';
import '../database/wared_inbox_scope.dart';
import '../services/services.dart';
import 'document_inbox_purge.dart';
import 'wared_synced_away.dart';

/// بعد رفع ناجح للسيرفر: إزالة المكاتبة من وارد حديثًا ومنع إعادة إدراجها.
Future<bool> purgeWaredRecentAfterServerSync(
  String documentId, {
  bool pin = false,
}) async {
  if (documentId.trim().isEmpty) return false;

  final scope = WaredInboxScope.recent;
  final db = SqlDb();

  await DocumentInboxPurge.purgeWared(db, documentId);

  // فولدر المكاتبة/الـ zip بعد لحظة — متتمسحش والـ PDF لسه مفتوح
  Future(() async {
    try {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      if (!Get.isRegistered<MyServices>()) return;
      final basePath = Get.find<MyServices>()
          .sharedPreferences
          .getString(scope.storagePrefKey);
      if (basePath == null || basePath.isEmpty) return;
      try {
        final zipFile = File('$basePath/$documentId.zip');
        if (await zipFile.exists()) await zipFile.delete();
      } catch (_) {}
      try {
        final extractedDir = Directory('$basePath/$documentId');
        if (await extractedDir.exists()) {
          await extractedDir.delete(recursive: true);
        }
      } catch (_) {}
    } catch (e) {
      debugPrint('[WARED-PURGE] تأجيل حذف فولدر $documentId فشل: $e');
    }
  });

  WaredSyncedAway.remember(documentId, pin: pin);
  debugPrint(
    '[WARED-PURGE] أُزيلت $documentId من الوارد حديثًا بعد الرفع '
    '(تُستبعد من قائمة التنقل؛ المرآة تعيد المحاذاة عند التحديث/الـ poll)',
  );
  return true;
}
