import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../api/app_mode.dart';
import '../api/i_api_service.dart';
import '../api/remote_document_file.dart';
import '../database/db_handler.dart';
import 'connection_service.dart';
import 'services.dart';

/// Fetches document PDFs from GETFILES/{docId} and caches them locally.
class DocumentFileService {
  DocumentFileService._();

  static final DocumentFileService instance = DocumentFileService._();

  /// أقل حجم معقول — الملفات الفاضية/المقطوعة تُعتبر تالفة.
  static const int minValidFileBytes = 64;

  final SqlDb _db = SqlDb();

  /// [forceRefresh]: إعادة GETFILES حتى لو الـ PDF الرئيسي موجود محليًا
  /// (للتحديث اليدوي / بعد مسح الكاش). الفتح العادي يمر بدونها.
  Future<bool> ensureDocumentFile({
    required String docId,
    required String filesTable,
    required String storagePrefKey,
    bool forceRefresh = false,
  }) async {
    if (docId.trim().isEmpty) return false;

    final hasLocal =
        await hasLocalFile(docId: docId, filesTable: filesTable);

    // أونلاين بعد حفظ محلي: متتعملش GETFILES لو في PDF معدّل بانتظار الرفع
    // وإلا هتمسح file_type=2 ويروح للسيرفر الأصلي.
    if (forceRefresh && await hasPendingEditedPdf(docId: docId, filesTable: filesTable)) {
      debugPrint(
        '[GETFILES] تخطي forceRefresh لـ $docId — يوجد PDF معدّل بانتظار المزامنة',
      );
      return hasLocal ||
          await hasLocalFile(docId: docId, filesTable: filesTable);
    }

    if (hasLocal && !forceRefresh) return true;

    final conn = Get.find<ConnectionService>();
    if (conn.currentMode.value == AppMode.offline) return hasLocal;

    final prefs = Get.find<MyServices>();
    final token = prefs.sharedPreferences.getString('token') ?? '';
    if (token.isEmpty) return hasLocal;

    final api = Get.find<IApiService>();
    final result = await api.getDocumentFiles(token, docId);

    return result.when(
      success: (files) async {
        _logGetFilesSummary(
          docId: docId,
          files: files,
          stage: forceRefresh ? 'تحديث عند الفتح' : 'استجابة السيرفر',
        );
        if (files.isEmpty) {
          return await hasLocalFile(docId: docId, filesTable: filesTable);
        }
        final hasMain = files.any((f) => f.isMain && f.bytes.isNotEmpty);
        if (!hasMain) {
          return await hasLocalFile(docId: docId, filesTable: filesTable);
        }
        await _saveFiles(
          docId: docId,
          files: files,
          filesTable: filesTable,
          storagePrefKey: storagePrefKey,
        );
        return hasLocalFile(docId: docId, filesTable: filesTable);
      },
      failure: (error) async {
        debugPrint('[GETFILES] $docId — فشل: $error');
        return hasLocalFile(docId: docId, filesTable: filesTable);
      },
    );
  }

  /// مسح جدول الملفات + فولدر التخزين لصندوق معين (مثلاً أرشيض الوارد مع كل سيرش).
  /// [keepDocumentIds] تبقى ملفاتها على القرص وفي الجدول (تعديل محلي أو مكاتبة مفتوحة).
  Future<void> clearScopeFileCache({
    required String filesTable,
    required String storagePrefKey,
    Set<String> keepDocumentIds = const {},
  }) async {
    final keep = keepDocumentIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet();
    try {
      final rows = await _db.readData(
        'SELECT document_id, file_path FROM $filesTable',
      );
      for (final row in rows) {
        final docId = row['document_id']?.toString().trim() ?? '';
        if (keep.contains(docId)) continue;
        final path = row['file_path']?.toString();
        if (path == null || path.isEmpty) continue;
        try {
          final file = File(path);
          if (await file.exists()) await file.delete();
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('[FILE-CACHE] قراءة مسارات $filesTable فشلت: $e');
    }

    try {
      if (keep.isEmpty) {
        await _db.deleteData('DELETE FROM $filesTable');
      } else {
        final inList = keep.map((id) => "'${_escapeSql(id)}'").join(', ');
        await _db.deleteData(
          'DELETE FROM $filesTable WHERE document_id NOT IN ($inList)',
        );
      }
    } catch (e) {
      debugPrint('[FILE-CACHE] مسح جدول $filesTable فشل: $e');
    }

    try {
      final baseDir = await _resolveStorageDir(storagePrefKey);
      final dir = Directory(baseDir);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
        return;
      }
      if (keep.isEmpty) {
        await dir.delete(recursive: true);
        await dir.create(recursive: true);
        debugPrint('[FILE-CACHE] تم تجديد فولدر التخزين: $baseDir');
        return;
      }
      await for (final entity in dir.list()) {
        final name = p.basename(entity.path);
        if (keep.contains(name)) continue;
        try {
          await entity.delete(recursive: true);
        } catch (_) {}
      }
      debugPrint(
        '[FILE-CACHE] تم تجديد فولدر التخزين مع الإبقاء على ${keep.length}: $baseDir',
      );
    } catch (e) {
      debugPrint('[FILE-CACHE] تجديد فولدر $storagePrefKey فشل: $e');
    }
  }

  /// مسح كاش فايلات مكاتبة واحدة فقط (القرص + صفوف الجدول) — بدون لمس التوقيعات/الإعدادات.
  Future<bool> clearDocumentFileCache({
    required String docId,
    required String filesTable,
    required String storagePrefKey,
  }) async {
    final id = docId.trim();
    if (id.isEmpty) return false;
    final sanitizedId = _escapeSql(id);

    try {
      final rows = await _db.readData(
        "SELECT file_path FROM $filesTable WHERE document_id = '$sanitizedId'",
      );
      for (final row in rows) {
        final path = row['file_path']?.toString();
        if (path == null || path.isEmpty) continue;
        await _deleteCachedPath(filesTable, path);
      }

      // احتياطي: امسح أي صفوف متبقية لنفس المكاتبة
      await _db.deleteData(
        "DELETE FROM $filesTable WHERE document_id = '$sanitizedId'",
      );

      try {
        final baseDir = await _resolveStorageDir(storagePrefKey);
        final docDir = Directory(p.join(baseDir, id));
        if (await docDir.exists()) {
          await docDir.delete(recursive: true);
        }
      } catch (e) {
        debugPrint('[FILE-CACHE] حذف فولدر المكاتبة $id فشل: $e');
      }

      debugPrint('[FILE-CACHE] تم مسح كاش المكاتبة فقط: $id ($filesTable)');
      return true;
    } catch (e) {
      debugPrint('[FILE-CACHE] clearDocumentFileCache فشل ($id): $e');
      return false;
    }
  }

  /// هل يوجد PDF معدّل محلي صالح على القرص؟
  Future<bool> hasPendingEditedPdf({
    required String docId,
    required String filesTable,
  }) async {
    final sanitizedId = _escapeSql(docId.trim());
    if (sanitizedId.isEmpty) return false;
    try {
      final rows = await _db.readData(
        "SELECT file_path FROM $filesTable "
        "WHERE document_id = '$sanitizedId' AND file_type = '2' "
        "ORDER BY id DESC LIMIT 3",
      );
      for (final row in rows) {
        final path = row['file_path']?.toString();
        if (isValidCachedPath(path)) return true;
      }
    } catch (_) {}
    return false;
  }

  Future<bool> hasLocalFile({
    required String docId,
    required String filesTable,
  }) =>
      _hasCachedFile(docId, filesTable);

  /// هل المسار يشير لملف صالح على القرص؟
  bool isValidCachedPath(String? path) {
    if (path == null || path.isEmpty) return false;
    return isValidCachedFile(File(path));
  }

  /// ملف موجود بحجم معقول (+ ترويسة PDF إن كان امتداده pdf).
  bool isValidCachedFile(File file) {
    try {
      if (!file.existsSync()) return false;
      final len = file.lengthSync();
      if (len < minValidFileBytes) return false;

      final lower = file.path.toLowerCase();
      if (lower.endsWith('.pdf')) {
        final raf = file.openSync(mode: FileMode.read);
        try {
          final header = raf.readSync(5);
          if (header.length < 4) return false;
          final magic = String.fromCharCodes(header);
          if (!magic.startsWith('%PDF')) return false;
        } finally {
          raf.closeSync();
        }
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// حذف سجل/ملف تالف لمكاتبة معيّنة لإجبار إعادة التحميل.
  Future<void> purgeInvalidMainFiles({
    required String docId,
    required String filesTable,
  }) async {
    final sanitizedId = _escapeSql(docId);
    final rows = await _db.readData(
      "SELECT id, file_path FROM $filesTable "
      "WHERE document_id = '$sanitizedId' AND file_type IN ('0', '2')",
    );
    for (final row in rows) {
      final path = row['file_path']?.toString();
      if (path == null || path.isEmpty) continue;
      if (isValidCachedPath(path)) continue;
      await _deleteCachedPath(filesTable, path);
      debugPrint('[FILE-CACHE] حُذف ملف تالف: $docId → $path');
    }
  }

  Future<bool> _hasCachedFile(String docId, String table) async {
    final sanitizedId = _escapeSql(docId);
    final rows = await _db.readData(
      "SELECT file_path FROM $table "
      "WHERE document_id = '$sanitizedId' AND file_type IN ('0', '2') "
      "LIMIT 5",
    );
    if (rows.isEmpty) return false;

    for (final row in rows) {
      final path = row['file_path']?.toString();
      if (path == null || path.isEmpty) continue;
      if (isValidCachedPath(path)) return true;
      // مسار في DB لكن الملف ناقص/فاسد — امسحه عشان ما يتكرر القفل
      await _deleteCachedPath(table, path);
      debugPrint('[FILE-CACHE] كاش تالف أُزيل: $docId → $path');
    }
    return false;
  }

  Future<void> _deleteCachedPath(String table, String path) async {
    try {
      final f = File(path);
      if (await f.exists()) await f.delete();
    } catch (_) {}
    try {
      final tmp = File('$path.download');
      if (await tmp.exists()) await tmp.delete();
    } catch (_) {}
    try {
      final sanitizedPath = _escapeSql(path);
      await _db.deleteData(
        "DELETE FROM $table WHERE file_path = '$sanitizedPath'",
      );
    } catch (_) {}
  }

  Future<void> _saveFiles({
    required String docId,
    required List<RemoteDocumentFile> files,
    required String filesTable,
    required String storagePrefKey,
  }) async {
    final baseDir = await _resolveStorageDir(storagePrefKey);
    final docDir = Directory(p.join(baseDir, docId));
    if (!docDir.existsSync()) {
      docDir.createSync(recursive: true);
    }
    final attachmentDir = Directory(p.join(docDir.path, 'attachment'));
    final sanitizedId = _escapeSql(docId);

    // امسح الأصلي/المرفقات فقط — احتفظ بـ file_type=2 (تعديل محلي بانتظار الرفع)
    final existing = await _db.readData(
      "SELECT file_path FROM $filesTable "
      "WHERE document_id = '$sanitizedId' AND file_type IN ('0', '1')",
    );
    for (final row in existing) {
      final path = row['file_path']?.toString();
      if (path == null || path.isEmpty) continue;
      try {
        final f = File(path);
        if (await f.exists()) await f.delete();
      } catch (_) {}
      try {
        final tmp = File('$path.download');
        if (await tmp.exists()) await tmp.delete();
      } catch (_) {}
    }
    await _db.deleteData(
      "DELETE FROM $filesTable "
      "WHERE document_id = '$sanitizedId' AND file_type IN ('0', '1')",
    );

    final savedByExt = <String, int>{};
    var savedTotal = 0;

    for (final file in files) {
      if (file.bytes.isEmpty) continue;

      final safeName = _sanitizeFileName(file.fileName);
      final String filePath;
      final String fileType;

      if (file.isMain) {
        final mainName = safeName.toLowerCase().endsWith('.pdf')
            ? safeName
            : '$docId.pdf';
        filePath = p.join(docDir.path, mainName);
        fileType = '0';
      } else {
        if (!attachmentDir.existsSync()) {
          attachmentDir.createSync(recursive: true);
        }
        filePath = p.join(attachmentDir.path, safeName);
        fileType = '1';
      }

      final wrote = await _writeBytesAtomic(filePath, file.bytes);
      if (!wrote) {
        debugPrint('[FILE-CACHE] فشل الكتابة الذرية: $filePath');
        continue;
      }

      // لا تسجّل في DB إلا بعد ملف صالح على القرص
      if (!isValidCachedPath(filePath)) {
        debugPrint('[FILE-CACHE] ملف غير صالح بعد الكتابة — تُجاهل: $filePath');
        try {
          await File(filePath).delete();
        } catch (_) {}
        continue;
      }

      final sanitizedPath = _escapeSql(filePath);
      final sanitizedName = _escapeSql(p.basename(filePath));
      final ext = file.extension.replaceAll('.', '').toLowerCase();
      final extKey = ext.isEmpty ? 'unknown' : ext;

      await _db.insertData('''
        INSERT INTO $filesTable (
          document_id, file_path, file_type, file_extention, file_name
        ) VALUES (
          '$sanitizedId', '$sanitizedPath', '$fileType', '${_escapeSql(ext)}', '$sanitizedName'
        )
      ''');

      savedTotal++;
      savedByExt[extKey] = (savedByExt[extKey] ?? 0) + 1;
    }

    _logSavedFilesSummary(docId: docId, savedByExt: savedByExt, savedTotal: savedTotal);
  }

  /// كتابة عبر ملف مؤقت ثم rename — يقلل الملفات الناقصة عند قطع الشبكة.
  Future<bool> _writeBytesAtomic(String filePath, List<int> bytes) async {
    final tmpPath = '$filePath.download';
    final tmp = File(tmpPath);
    try {
      await tmp.writeAsBytes(bytes, flush: true);
      final target = File(filePath);
      if (await target.exists()) {
        await target.delete();
      }
      await tmp.rename(filePath);
      return true;
    } catch (e) {
      debugPrint('[FILE-CACHE] writeAtomic فشل ($filePath): $e');
      try {
        if (await tmp.exists()) await tmp.delete();
      } catch (_) {}
      return false;
    }
  }

  void _logGetFilesSummary({
    required String docId,
    required List<RemoteDocumentFile> files,
    required String stage,
  }) {
    final withBytes = files.where((f) => f.bytes.isNotEmpty).toList();
    final extCounts = _countByExtension(withBytes);
    debugPrint(
      '[GETFILES] $docId — $stage: ${_formatExtensionBreakdown(extCounts, withBytes.length)}',
    );
  }

  void _logSavedFilesSummary({
    required String docId,
    required Map<String, int> savedByExt,
    required int savedTotal,
  }) {
    debugPrint(
      '[GETFILES] $docId — تم الحفظ محلياً: ${_formatExtensionBreakdown(savedByExt, savedTotal)}',
    );
  }

  Map<String, int> _countByExtension(List<RemoteDocumentFile> files) {
    final counts = <String, int>{};
    for (final file in files) {
      final ext = file.extension.replaceAll('.', '').toLowerCase();
      final key = ext.isEmpty ? 'unknown' : ext;
      counts[key] = (counts[key] ?? 0) + 1;
    }
    return counts;
  }

  String _formatExtensionBreakdown(Map<String, int> extCounts, int total) {
    if (total == 0) return '0 ملف';
    final parts = extCounts.entries
        .map((e) => '${e.key}: ${e.value}/$total')
        .toList()
      ..sort((a, b) => a.compareTo(b));
    return '$total ملف (${parts.join(' | ')})';
  }

  String _sanitizeFileName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'file.pdf';
    return trimmed.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
  }

  Future<String> _resolveStorageDir(String prefKey) async {
    final prefs = Get.find<MyServices>();
    final appDir = await getApplicationDocumentsDirectory();
    final expectedBase = p.join(appDir.path, _storageSubDirForPref(prefKey));

    final existing = prefs.sharedPreferences.getString(prefKey);
    if (existing != null && existing.isNotEmpty) {
      var normalized = existing.replaceAll('/', p.separator);
      if (normalized.endsWith(p.separator)) {
        normalized = normalized.substring(0, normalized.length - 1);
      }

      // أرشيض/بدون إحاطة: لا تشارك فولدر الوارد العادي حتى لا يتلف كاشهما مع بعض.
      if (_shouldMigrateSharedWaredDir(prefKey, normalized, expectedBase)) {
        await prefs.sharedPreferences
            .setString(prefKey, '$expectedBase${p.separator}');
        Directory(expectedBase).createSync(recursive: true);
        return expectedBase;
      }

      return normalized;
    }

    Directory(expectedBase).createSync(recursive: true);
    await prefs.sharedPreferences
        .setString(prefKey, '$expectedBase${p.separator}');
    return expectedBase;
  }

  String _storageSubDirForPref(String prefKey) {
    if (prefKey.contains('sader')) {
      return prefKey.contains('archive') ? 'sader_archive_docs' : 'sader_docs';
    }
    if (prefKey.contains('archive')) return 'wared_archive_docs';
    if (prefKey.contains('no_briefing_amana')) {
      return 'wared_no_briefing_amana_docs';
    }
    if (prefKey.contains('no_briefing')) return 'wared_no_briefing_docs';
    if (prefKey.contains('wared')) return 'wared_docs';
    return 'sader_docs';
  }

  bool _shouldMigrateSharedWaredDir(
    String prefKey,
    String currentPath,
    String expectedBase,
  ) {
    if (!prefKey.contains('wared')) return false;
    if (!prefKey.contains('archive') && !prefKey.contains('no_briefing')) {
      return false;
    }
    if (p.equals(currentPath, expectedBase)) return false;
    final baseName = p.basename(currentPath);
    // مسار قديم مشترك باسم wared_docs بدون تمييز الصندوق.
    return baseName == 'wared_docs';
  }

  String _escapeSql(String value) => value.replaceAll("'", "''");

  /// مؤيدات محفوظة من فتح سابق — قراءتها محلية زي عدد المرفقات.
  Future<List<Map<String, String>>> listCachedMoaydatFiles({
    required String docId,
    required String storagePrefKey,
  }) async {
    final base = await _resolveStorageDir(storagePrefKey);
    final folder = Directory(p.join(base, docId, 'moaydat'));
    if (!folder.existsSync()) return [];

    final files = folder.listSync().whereType<File>().toList()
      ..sort((a, b) {
        final ai = _moayadSortIndex(p.basename(a.path));
        final bi = _moayadSortIndex(p.basename(b.path));
        if (ai != bi) return ai.compareTo(bi);
        return a.path.compareTo(b.path);
      });

    final rows = <Map<String, String>>[];
    for (final file in files) {
      if (!isValidCachedFile(file)) continue;
      final name = p.basename(file.path);
      final ext = p.extension(name).replaceAll('.', '').toLowerCase();
      rows.add({
        'file_path': file.path,
        'file_extention': ext.isEmpty ? 'pdf' : ext,
        'file_name': name,
      });
    }
    return rows;
  }

  int _moayadSortIndex(String name) {
    final match = RegExp(r'moayad_(\d+)').firstMatch(name);
    return int.tryParse(match?.group(1) ?? '') ?? 0;
  }

  /// يحفظ مؤيدات الصادر على القرص للعرض فقط، من غير تسجيل في جدول المرفقات.
  Future<List<Map<String, String>>> cacheMoaydatFiles({
    required String docId,
    required String storagePrefKey,
    required List<RemoteDocumentFile> files,
  }) async {
    final base = await _resolveStorageDir(storagePrefKey);
    final folder = Directory(p.join(base, docId, 'moaydat'));
    if (folder.existsSync()) {
      await folder.delete(recursive: true);
    }
    folder.createSync(recursive: true);

    final rows = <Map<String, String>>[];
    var index = 0;
    for (final file in files) {
      if (file.bytes.length < minValidFileBytes) continue;
      index++;
      final ext = file.extension.replaceAll('.', '').toLowerCase();
      final safeExt = ext.isEmpty ? 'pdf' : ext;
      final name = 'moayad_$index.$safeExt';
      final filePath = p.join(folder.path, name);
      final wrote = await _writeBytesAtomic(filePath, file.bytes);
      if (!wrote || !isValidCachedPath(filePath)) {
        try {
          final target = File(filePath);
          if (await target.exists()) await target.delete();
        } catch (_) {}
        continue;
      }
      rows.add({
        'file_path': filePath,
        'file_extention': safeExt,
        'file_name': name,
      });
    }
    debugPrint('[MOAYDAT] $docId — تم الحفظ للعرض: ${rows.length} ملف');
    return rows;
  }
}
