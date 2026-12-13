import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../database/db_handler.dart';
import '../database/wared_inbox_scope.dart';
import '../services/services.dart';

String _esc(String id) => id.replaceAll("'", "''");

/// بعد رفع ناجح للسيرفر: إزالة المكاتبة وجداولها الفرعية من وارد بدون إحاطة
/// أو من أمانة بدون إحاطة.
Future<bool> purgeWaredNoBriefingAfterServerSync(
  String documentId, {
  WaredInboxScope scope = WaredInboxScope.noBriefing,
}) async {
  if (documentId.trim().isEmpty) return false;
  final db = SqlDb();
  final escId = _esc(documentId);

  final files = await db.readData(
    "SELECT file_path FROM ${scope.filesTable} WHERE document_id = '$escId'",
  );
  final pathsToDelete = <String>[];
  for (final file in files) {
    final filePath = file['file_path'];
    if (filePath is String && filePath.isNotEmpty) {
      pathsToDelete.add(filePath);
    }
  }

  await db.deleteData(
    "DELETE FROM ${scope.distributionsTable} WHERE document_id = '$escId'",
  );
  await db.deleteData(
    "DELETE FROM ${scope.relatedTable} "
    "WHERE document_id = '$escId' OR parent_document_id = '$escId'",
  );
  await db.deleteData(
    "DELETE FROM ${scope.filesTable} WHERE document_id = '$escId'",
  );
  await db.deleteData(
    "DELETE FROM ${scope.documentsTable} WHERE document_id = '$escId'",
  );

  Future(() async {
    try {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      for (final filePath in pathsToDelete) {
        try {
          final f = File(filePath);
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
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
      debugPrint('[WARED-PURGE/no-briefing] تأجيل حذف $documentId فشل: $e');
    }
  });

  return true;
}
