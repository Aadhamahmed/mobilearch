import 'dart:io';

import 'package:flutter/foundation.dart';

import '../database/db_handler.dart';
import 'inbox_mirror_range.dart';
import 'sync_sql.dart';

/// Removes a document and all local children (files on disk included).
class DocumentInboxPurge {
  DocumentInboxPurge._();

  static Future<void> purgeWared(SqlDb db, String documentId) async {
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
    );
  }

  static Future<int> _purgeNotInApi({
    required SqlDb db,
    required Set<String> apiDocIds,
    required DateTime rangeFrom,
    required DateTime rangeTo,
    required String documentsTable,
    required Future<void> Function(String id) purge,
  }) async {
    final rows = await db.readData(
      'SELECT document_id, document_date FROM $documentsTable',
    );

    var removed = 0;
    for (final row in rows) {
      final id = row['document_id']?.toString() ?? '';
      final date = row['document_date']?.toString() ?? '';
      if (id.isEmpty || apiDocIds.contains(id)) continue;
      if (!InboxMirrorRange.contains(date, rangeFrom, rangeTo)) continue;

      await purge(id);
      removed++;
      debugPrint('[MIRROR] removed $id from $documentsTable');
    }
    return removed;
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
