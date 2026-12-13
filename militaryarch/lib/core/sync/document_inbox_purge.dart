import 'dart:io';

import 'package:flutter/foundation.dart';

import '../database/db_handler.dart';
import 'inbox_mirror_range.dart';
import 'sync_sql.dart';
import 'wared_recent_period_counter.dart';

/// Removes a document and all local children (files on disk included).
class DocumentInboxPurge {
  DocumentInboxPurge._();

  static final Set<String> _activeDocIds = <String>{};

  /// تسجيل مكاتبة بأنها مفتوحة حالياً في شاشة التفاصيل (لحمايتها من الحذف الدوري)
  static void markActive(String? documentId) {
    final clean = documentId?.trim() ?? '';
    if (clean.isNotEmpty) {
      _activeDocIds.add(clean);
    }
  }

  /// إلغاء تسجيل مكاتبة بعد إغلاق شاشة التفاصيل
  static void markInactive(String? documentId) {
    final clean = documentId?.trim() ?? '';
    if (clean.isNotEmpty) {
      _activeDocIds.remove(clean);
    }
  }

  /// هل المكاتبة مفتوحة حالياً أمام المستخدم؟
  static bool isActive(String? documentId) {
    final clean = documentId?.trim() ?? '';
    if (clean.isEmpty) return false;
    return _activeDocIds.contains(clean);
  }

  static Future<void> purgeWared(SqlDb db, String documentId) async {
    await WaredRecentPeriodCounter.captureLeavingRecent(db, documentId);
    await _purge(
      db: db,
      documentId: documentId,
      documentsTable: 'documents',
      filesTable: 'documentFiles',
      relatedTable: 'relatedDocuments',
    );
  }

  static Future<void> purgeSader(SqlDb db, String documentId) async {
    await _purge(
      db: db,
      documentId: documentId,
      documentsTable: 'documentsSader',
      filesTable: 'documentFilesSader',
      relatedTable: 'relatedDocumentsSader',
    );
  }

  static Future<int> purgeWaredNotInApi({
    required SqlDb db,
    required Set<String> apiDocIds,
    required DateTime rangeFrom,
    required DateTime rangeTo,
  }) async {
    return _purgeNotInApi(
      db: db,
      apiDocIds: apiDocIds,
      rangeFrom: rangeFrom,
      rangeTo: rangeTo,
      documentsTable: 'documents',
      purge: (id) => purgeWared(db, id),
      // يتشال لو مش في الرد، إلا توزيع محفوظ محلياً ولسه ما اترفعش.
      skipIfChanged: true,
    );
  }

  static Future<int> purgeSaderNotInApi({
    required SqlDb db,
    required Set<String> apiDocIds,
    required DateTime rangeFrom,
    required DateTime rangeTo,
  }) async {
    return _purgeNotInApi(
      db: db,
      apiDocIds: apiDocIds,
      rangeFrom: rangeFrom,
      rangeTo: rangeTo,
      documentsTable: 'documentsSader',
      purge: (id) => purgeSader(db, id),
      // صادر حديثاً = مرآة Saderdocs. اللي مش راجعة من السيرفر تتمسح
      // حتى لو is_changed=1 (تصديق اترفع أو الشغل اتعمل على الويب).
      skipIfChanged: false,
    );
  }

  static Future<int> _purgeNotInApi({
    required SqlDb db,
    required Set<String> apiDocIds,
    required DateTime rangeFrom,
    required DateTime rangeTo,
    required String documentsTable,
    required Future<void> Function(String id) purge,
    bool skipIfChanged = true,
  }) async {
    // documentsSader مفيهوش is_distributed — العمود للوارد حديثاً بس.
    final trackDistribution = documentsTable == 'documents';
    final rows = await db.readData(
      trackDistribution
          ? 'SELECT document_id, document_date, is_changed, is_distributed, '
              'server_synced_at FROM $documentsTable'
          : 'SELECT document_id, document_date, is_changed, server_synced_at '
              'FROM $documentsTable',
    );

    var removed = 0;
    for (final row in rows) {
      final id = row['document_id']?.toString() ?? '';
      final date = row['document_date']?.toString() ?? '';
      if (id.isEmpty) continue;

      // 1. لا تحذف مكاتبة مفتوحة حالياً في شاشة التفاصيل أمام المستخدم
      if (isActive(id)) {
        debugPrint('[MIRROR] keep $id — المكاتبة مفتوحة حالياً أمام المستخدم');
        continue;
      }

      if (apiDocIds.contains(id)) continue;

      // 2. نسخة مؤقتة من الأرشيف أُعيد فتحها للتعديل ثم أُغلق التطبيق قبل الحفظ أو الإلغاء:
      // بما أنها لم تعد مفتوحة وما زالت موجودة في documents_archive (لم يُنفَّذ finalize)،
      // ننظّف النسخة المؤقتة من الوارد حديثاً مع الحفاظ على الأرشيف وملفاته.
      if (documentsTable == 'documents') {
        final archiveRows = await db.readData(
          "SELECT 1 FROM documents_archive WHERE document_id = '${SyncSql.esc(id)}' LIMIT 1",
        );
        if (archiveRows.isNotEmpty) {
          await purge(id);
          removed++;
          debugPrint(
            '[MIRROR] removed $id from $documentsTable — نسخة مؤقتة مهجورة من الأرشيف',
          );
          continue;
        }
      }

      // وارد: سيّب بس التوزيع اللي لسه في طابور الرفع.
      // is_changed من غير is_distributed مش بيتبعت، فلو السيرفر شال المكاتبة الصف يتشال.
      if (skipIfChanged &&
          unsyncedDistributionPending(
            row['is_changed'],
            trackDistribution ? row['is_distributed'] : 0,
            row['server_synced_at'],
          )) {
        if (id.isNotEmpty &&
            InboxMirrorRange.contains(date, rangeFrom, rangeTo)) {
          debugPrint('[MIRROR] keep $id — توزيع محلي لم يُرفع');
        }
        continue;
      }
      if (!InboxMirrorRange.contains(date, rangeFrom, rangeTo)) continue;

      await purge(id);
      removed++;
      debugPrint('[MIRROR] removed $id from $documentsTable');
    }
    return removed;
  }

  /// نفس شرط طابور الرفع: توزيع محفوظ، العلم 1، وموعد الرفع فاضي.
  @visibleForTesting
  static bool unsyncedDistributionPending(
    Object? isChanged,
    Object? isDistributed,
    Object? serverSyncedAt,
  ) {
    if (!_flagOn(isChanged) || !_flagOn(isDistributed)) return false;
    final synced = serverSyncedAt?.toString().trim() ?? '';
    return synced.isEmpty;
  }

  static bool _flagOn(Object? value) {
    if (value is int) return value == 1;
    return int.tryParse(value?.toString() ?? '') == 1;
  }

  static Future<void> _purge({
    required SqlDb db,
    required String documentId,
    required String documentsTable,
    required String filesTable,
    required String relatedTable,
  }) async {
    final sanitizedId = SyncSql.esc(documentId);

    await db.deleteData(
      "DELETE FROM distributions WHERE document_id = '$sanitizedId'",
    );
    await db.deleteData(
      "DELETE FROM $relatedTable WHERE parent_document_id = '$sanitizedId'",
    );
    await db.deleteData(
      "DELETE FROM $relatedTable WHERE document_id = '$sanitizedId'",
    );

    if (documentsTable == 'documentsSader') {
      await db.deleteData(
        "DELETE FROM timeLineSader WHERE document_id = '$sanitizedId'",
      );
    }

    final files = await db.readData(
      "SELECT file_path FROM $filesTable WHERE document_id = '$sanitizedId'",
    );
    final pathsToDelete = <String>[];
    for (final file in files) {
      final filePath = file['file_path']?.toString();
      if (filePath == null || filePath.isEmpty) continue;

      // تحقق من أن الملف ليس مستخدماً في الأرشيف قبل حذفه فيزيائياً من القرص
      final escPath = SyncSql.esc(filePath);
      final refArchive = await db.readData(
        "SELECT 1 FROM documentFilesArchive WHERE file_path = '$escPath' OR document_id = '$sanitizedId' LIMIT 1",
      );
      if (refArchive.isNotEmpty) continue;

      final refSaderArchive = await db.readData(
        "SELECT 1 FROM documentFilesSaderArchive WHERE file_path = '$escPath' OR document_id = '$sanitizedId' LIMIT 1",
      );
      if (refSaderArchive.isNotEmpty) continue;

      pathsToDelete.add(filePath);
    }

    await db.deleteData(
      "DELETE FROM $filesTable WHERE document_id = '$sanitizedId'",
    );
    await db.deleteData(
      "DELETE FROM $documentsTable WHERE document_id = '$sanitizedId'",
    );

    // تأجيل حذف القرص — العارض/التنقّل ممكن لسه ماسكين الملف → قفل Debug
    if (pathsToDelete.isEmpty) return;
    Future(() async {
      try {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        for (final filePath in pathsToDelete) {
          try {
            final entity = File(filePath);
            if (await entity.exists()) await entity.delete();
          } catch (_) {}
        }
      } catch (e) {
        debugPrint('[PURGE] تأجيل حذف ملفات $documentId فشل: $e');
      }
    });
  }
}
