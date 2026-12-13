import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../../controller/inbox_controller_sader.dart';
import '../../controller/main_page_controller.dart';
import '../database/db_handler.dart';
import '../database/sader_inbox_scope.dart';
import '../services/services.dart';
import 'document_inbox_purge.dart';

/// بعد رفع ناجح: شيل المكاتبة من الصادر حديثاً (زي الوارد بعد الإرسال).
Future<bool> purgeSaderRecentAfterServerSync(String documentId) async {
  if (documentId.trim().isEmpty) return false;

  final scope = SaderInboxScope.recent;
  final db = SqlDb();
  await DocumentInboxPurge.purgeSader(db, documentId);

  // تحديث فوري لقائمة الصادر حديثاً والشارات بعد الحذف من قاعدة البيانات
  if (Get.isRegistered<InboxControllerSader>()) {
    Get.find<InboxControllerSader>().applyAllFilters();
  }
  if (Get.isRegistered<MainPageController>()) {
    Get.find<MainPageController>().refreshBadgeCounts();
  }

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
      debugPrint('[SADER-PURGE] تأجيل حذف فولدر $documentId فشل: $e');
    }
  });

  debugPrint('[SADER-PURGE] أُزيلت $documentId من الصادر حديثاً بعد الرفع');
  return true;
}
