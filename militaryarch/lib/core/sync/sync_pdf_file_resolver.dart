import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../database/db_handler.dart';

/// نتيجة اختيار ملف PDF قبل الإرسال للسيرفر.
class SyncPdfPickResult {
  final String? base64;
  final String pickedSource;
  final String? pickedFileType;
  final String? pickedPath;
  final int pickedSizeBytes;

  const SyncPdfPickResult({
    required this.base64,
    required this.pickedSource,
    this.pickedFileType,
    this.pickedPath,
    this.pickedSizeBytes = 0,
  });

  bool get hasFile => base64 != null && base64!.isNotEmpty;
  bool get isEdited => pickedSource == 'edited';
  bool get isOriginal => pickedSource == 'original';
}

/// يفضّل PDF المعدّل (file_type=2) ثم الأصلي (file_type=0) مع سجل تشخيصي مفصّل.
Future<SyncPdfPickResult> pickPdfBase64ForSync({
  required String documentId,
  required String filesTable,
  required String logTag,
  String? syncContext,
}) async {
  void log(String msg) => debugPrint('[$logTag] $msg');
  final ctx = syncContext != null && syncContext.isNotEmpty
      ? ' — سياق: $syncContext'
      : '';

  log('════ اختيار ملف PDF للإرسال$ctx ════');
  log('documentId: $documentId');
  log('جدول الملفات: $filesTable');

  final db = SqlDb();
  final sanitizedId = documentId.replaceAll("'", "''");

  var allRows = await db.readData(
    "SELECT id, file_type, file_path, file_name, file_extention FROM $filesTable "
    "WHERE document_id = '$sanitizedId' AND LOWER(file_extention) = 'pdf' "
    "ORDER BY CAST(file_type AS INTEGER), id DESC",
  );

  if (allRows.isEmpty && filesTable != 'documentFiles') {
    allRows = await db.readData(
      "SELECT id, file_type, file_path, file_name, file_extention FROM documentFiles "
      "WHERE document_id = '$sanitizedId' AND LOWER(file_extention) = 'pdf' "
      "ORDER BY CAST(file_type AS INTEGER), id DESC",
    );
  }

  if (allRows.isEmpty) {
    log('⚠️ لا توجد سجلات PDF في SQLite لهذه المكاتبة');
    return const SyncPdfPickResult(
      base64: null,
      pickedSource: 'none',
    );
  }

  log('سجلات PDF في SQLite (${allRows.length}):');
  int? editedSizeOnDisk;
  int? originalSizeOnDisk;
  var editedRowExists = false;
  var editedRowOnDisk = false;

  for (final row in allRows) {
    final fileType = row['file_type']?.toString() ?? '?';
    final filePath = row['file_path']?.toString() ?? '';
    final fileName = row['file_name']?.toString() ?? '';
    final label = _fileTypeLabel(fileType);

    if (filePath.isEmpty) {
      log('  • file_type=$fileType ($label) | name=$fileName | ⚠️ مسار فارغ');
      continue;
    }

    final file = File(filePath);
    final exists = file.existsSync();
    final size = exists ? file.lengthSync() : 0;
    final modified =
        exists ? file.lastModifiedSync().toIso8601String() : '—';

    log('  • file_type=$fileType ($label) | name=$fileName');
    log('    path: $filePath');
    log('    exists=$exists | size=$size bytes | modified=$modified');

    if (fileType == '2') {
      editedRowExists = true;
      if (exists && size > 0) {
        editedRowOnDisk = true;
        editedSizeOnDisk = size;
      }
    } else if (fileType == '0' && exists && size > 0) {
      originalSizeOnDisk ??= size;
    }
  }

  if (editedRowExists && !editedRowOnDisk) {
    log('⚠️ يوجد سجل file_type=2 لكن الملف غير موجود على القرص أو فارغ');
  }
  if (editedSizeOnDisk != null &&
      originalSizeOnDisk != null &&
      editedSizeOnDisk == originalSizeOnDisk) {
    log(
      '⚠️ حجم المعدّل = حجم الأصلي ($editedSizeOnDisk bytes) — '
      'قد يكون المعدّل لم يُحفظ فعلياً أو لم يتغيّر',
    );
  }

  for (final fileType in ['2', '0']) {
    var rows = await db.readData(
      "SELECT file_path, file_name FROM $filesTable "
      "WHERE document_id = '$sanitizedId' AND file_type = '$fileType' "
      "AND LOWER(file_extention) = 'pdf' ORDER BY id DESC LIMIT 1",
    );
    if (rows.isEmpty && filesTable != 'documentFiles') {
      rows = await db.readData(
        "SELECT file_path, file_name FROM documentFiles "
        "WHERE document_id = '$sanitizedId' AND file_type = '$fileType' "
        "AND LOWER(file_extention) = 'pdf' ORDER BY id DESC LIMIT 1",
      );
    }
    if (rows.isEmpty) continue;

    final filePath = rows.first['file_path']?.toString();
    final fileName = rows.first['file_name']?.toString() ?? '';
    if (filePath == null || filePath.isEmpty) continue;

    final file = File(filePath);
    if (!file.existsSync()) continue;

    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) continue;

    final isEdited = fileType == '2';
    if (isEdited) {
      log('✅ الإرسال: ملف معدّل (file_type=2)');
    } else if (editedRowExists) {
      log(
        '❌ الإرسال: ملف أصلي (file_type=0) — المعدّل غير متاح '
        '(سجل type=2=${editedRowExists ? "نعم" : "لا"}, على القرص=${editedRowOnDisk ? "نعم" : "لا"})',
      );
    } else {
      log('⚠️ الإرسال: ملف أصلي (file_type=0) — لا يوجد ملف معدّل أصلاً');
    }
    log('   name=$fileName | path=$filePath | size=${bytes.length} bytes');
    log('   base64 length: ${base64Encode(bytes).length}');

    return SyncPdfPickResult(
      base64: base64Encode(bytes),
      pickedSource: isEdited ? 'edited' : 'original',
      pickedFileType: fileType,
      pickedPath: filePath,
      pickedSizeBytes: bytes.length,
    );
  }

  log('❌ فشل — لا يوجد ملف PDF صالح على القرص');
  return const SyncPdfPickResult(
    base64: null,
    pickedSource: 'none',
  );
}

String _fileTypeLabel(String fileType) {
  switch (fileType) {
    case '0':
      return 'أصلي';
    case '1':
      return 'مرفق';
    case '2':
      return 'معدّل';
    default:
      return 'غير معروف';
  }
}

/// يُستدعى بعد حفظ ملف معدّل محلياً (file_type=2).
void logEditedPdfSaved({
  required String inbox,
  required String documentId,
  required String filePath,
  required String fileName,
  String? saveContext,
}) {
  final ctx = saveContext != null && saveContext.isNotEmpty
      ? ' | سياق: $saveContext'
      : '';
  final file = File(filePath);
  final exists = file.existsSync();
  final size = exists ? file.lengthSync() : 0;
  debugPrint(
    '[FILE-SAVE/$inbox] حفظ ملف معدّل file_type=2$ctx',
  );
  debugPrint(
    '[FILE-SAVE/$inbox]   doc=$documentId | name=$fileName | path=$filePath',
  );
  debugPrint(
    '[FILE-SAVE/$inbox]   exists=$exists | size=$size bytes',
  );
}
