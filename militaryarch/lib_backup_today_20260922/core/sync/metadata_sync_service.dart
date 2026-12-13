import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../database/db_handler.dart';
import '../database/sader_inbox_scope.dart';
import '../database/wared_inbox_tables.dart';
import '../database/wared_inbox_scope.dart';
import '../services/document_file_service.dart';
import 'document_download_queue.dart';
import 'document_inbox_purge.dart';
import 'server_sync_status.dart';
import 'sync_response_logger.dart';
import '../utils/sader_timeline_utils.dart';
import 'sync_sql.dart';
import 'wared_synced_away.dart';

class SyncedDocumentInfo {
  final String documentId;
  final String title;

  const SyncedDocumentInfo({
    required this.documentId,
    required this.title,
  });
}

class MetadataSyncResult {
  final List<SyncedDocumentInfo> newDocuments;
  final int totalFromApi;

  const MetadataSyncResult({
    required this.newDocuments,
    required this.totalFromApi,
  });

  List<String> get newDocumentIds =>
      newDocuments.map((d) => d.documentId).toList();
}

class MetadataSyncService {
  MetadataSyncService._();

  static final MetadataSyncService instance = MetadataSyncService._();
  final SqlDb _db = SqlDb();

  Future<MetadataSyncResult> syncWaredDelta(
    Map<String, dynamic> data, {
    required DateTime rangeFrom,
    required DateTime rangeTo,
    /// عند false (تحديث/poll): ن Mirror كل ما يرجعه السيرفر لمحاذاة العدد.
    bool honorSyncedAway = true,
  }) async {
    await _syncWaredLookups(data);
    final docs = (data['DOCS'] as List<dynamic>? ?? []);
    final apiDocIds = <String>{};
    final newDocs = <SyncedDocumentInfo>[];
    var skippedSyncedAway = 0;

    for (final raw in docs) {
      if (raw is! Map) continue;
      final doc = Map<String, dynamic>.from(raw);
      final docId = doc['DOC_ID']?.toString() ?? '';
      if (docId.isEmpty) continue;

      // مرفوعة ومحذوفة محليًا — لا تُعاد حتى لو السيرفر لسه راجعها.
      if (honorSyncedAway && WaredSyncedAway.contains(docId)) {
        skippedSyncedAway++;
        if (await _docExists('documents', docId)) {
          await DocumentInboxPurge.purgeWared(_db, docId);
        }
        continue;
      }

      final isNew = await _upsertWaredDocument(doc, data);
      apiDocIds.add(docId);
      if (isNew) {
        newDocs.add(SyncedDocumentInfo(
          documentId: docId,
          title: doc['DOC_TITLE']?.toString() ?? docId,
        ));
      }
    }

    final removed = await DocumentInboxPurge.purgeWaredNotInApi(
      db: _db,
      apiDocIds: apiDocIds,
      rangeFrom: rangeFrom,
      rangeTo: rangeTo,
    );

    await _mirrorWaredRelated(data, apiDocIds);
    await _mirrorWaredDistributions(data, apiDocIds);

    debugPrint(
      '[WARED-MIRROR] api=${apiDocIds.length} removed=$removed '
      'new=${newDocs.length} skippedSyncedAway=$skippedSyncedAway',
    );

    if (newDocs.isNotEmpty) {
      await _appendImportLog('importLogs', newDocs.length);
    }

    return MetadataSyncResult(newDocuments: newDocs, totalFromApi: docs.length);
  }

  /// مزامنة وارد معزول في جدول منفصل + إيماء/توزيعات في جداول معزولة.
  Future<MetadataSyncResult> syncWaredIsolatedInbox(
    Map<String, dynamic> data, {
    required String tableName,
    required bool replaceAll,
  }) async {
    if (!WaredInboxTables.isValid(tableName)) {
      throw ArgumentError('Invalid wared inbox table: $tableName');
    }

    final scope = WaredInboxScope.fromDocumentsTable(tableName);
    if (scope == null) {
      throw ArgumentError('No scope for table: $tableName');
    }

    await _syncWaredLookups(data);
    if (replaceAll) {
      await _db.deleteData('DELETE FROM $tableName');
      await _db.deleteData('DELETE FROM ${scope.relatedTable}');
      await _db.deleteData('DELETE FROM ${scope.distributionsTable}');

      // أرشيض الوارد: مع كل سيرش جدّد فولدر/جدول الملفات بالكامل ثم أعد التحميل من API.
      if (tableName == WaredInboxTables.archive) {
        await DocumentFileService.instance.clearScopeFileCache(
          filesTable: scope.filesTable,
          storagePrefKey: scope.storagePrefKey,
        );
        if (Get.isRegistered<DocumentDownloadQueue>()) {
          Get.find<DocumentDownloadQueue>()
              .clearStatusesForKind(scope.inboxKind);
        }
      }
    }

    // أرشيض الوارد: استبعد أي مكاتبة موجودة حاليًا في الوارد حديثًا.
    final excludeRecentIds = <String>{};
    if (tableName == WaredInboxTables.archive) {
      final recentRows = await _db.readData('SELECT document_id FROM documents');
      for (final row in recentRows) {
        final id = row['document_id']?.toString().trim() ?? '';
        if (id.isNotEmpty) excludeRecentIds.add(id);
      }
    }

    final docs = (data['DOCS'] as List<dynamic>? ?? []);
    final apiDocIds = <String>{};
    final newDocs = <SyncedDocumentInfo>[];
    var skippedRecent = 0;

    for (final raw in docs) {
      if (raw is! Map) continue;
      final doc = Map<String, dynamic>.from(raw);
      final docId = doc['DOC_ID']?.toString() ?? '';
      if (docId.isEmpty) continue;

      if (excludeRecentIds.contains(docId)) {
        skippedRecent++;
        continue;
      }

      apiDocIds.add(docId);

      if (!replaceAll && await _docExists(tableName, docId)) {
        continue;
      }

      await _insertWaredDocumentInto(doc, data, tableName);
      newDocs.add(SyncedDocumentInfo(
        documentId: docId,
        title: doc['DOC_TITLE']?.toString() ?? docId,
      ));
    }

    await _mirrorWaredRelatedToTable(data, apiDocIds, scope.relatedTable);
    await _mirrorWaredDistributionsToTable(
      data: data,
      apiDocIds: apiDocIds,
      scope: scope,
    );

    debugPrint(
      '[WARED-ISOLATED] table=$tableName replaceAll=$replaceAll '
      'api=${docs.length} stored=${newDocs.length} '
      'skippedRecent=$skippedRecent',
    );

    return MetadataSyncResult(newDocuments: newDocs, totalFromApi: docs.length);
  }

  Future<MetadataSyncResult> syncSaderDelta(
    Map<String, dynamic> data, {
    required DateTime rangeFrom,
    required DateTime rangeTo,
  }) async {
    await _syncSaderLookups(data);
    final docs = (data['DOCS'] as List<dynamic>? ?? []);
    final apiDocIds = <String>{};
    final newDocs = <SyncedDocumentInfo>[];

    for (final raw in docs) {
      if (raw is! Map) continue;
      final doc = Map<String, dynamic>.from(raw);
      final docId = doc['DOC_ID']?.toString() ?? '';
      if (docId.isEmpty) continue;

      final isNew = await _upsertSaderDocument(doc, data);
      apiDocIds.add(docId);
      if (isNew) {
        newDocs.add(SyncedDocumentInfo(
          documentId: docId,
          title: doc['DOC_TITLE']?.toString() ?? docId,
        ));
      }
    }

    final removed = await DocumentInboxPurge.purgeSaderNotInApi(
      db: _db,
      apiDocIds: apiDocIds,
      rangeFrom: rangeFrom,
      rangeTo: rangeTo,
    );

    await _mirrorSaderRelated(data, apiDocIds);
    await _mirrorSaderTimeline(data, apiDocIds);

    debugPrint(
      '[SADER-MIRROR] api=${apiDocIds.length} removed=$removed new=${newDocs.length}',
    );

    if (newDocs.isNotEmpty) {
      await _appendImportLog('importLogsSader', newDocs.length);
    }

    return MetadataSyncResult(newDocuments: newDocs, totalFromApi: docs.length);
  }

  /// مزامنة صادر معزول في جداول منفصلة (أرشيف الصادر) — replaceAll يستبدل كل الصفوف.
  Future<MetadataSyncResult> syncSaderIsolatedInbox(
    Map<String, dynamic> data, {
    required SaderInboxScope scope,
    required bool replaceAll,
  }) async {
    await _syncSaderLookups(data);

    if (replaceAll) {
      await _db.deleteData('DELETE FROM ${scope.documentsTable}');
      await _db.deleteData('DELETE FROM ${scope.relatedTable}');
      await _db.deleteData('DELETE FROM ${scope.timelineTable}');

      // أرشيف الصادر: مع كل سيرش جدّد فولدر/جدول الملفات بالكامل ثم أعد التحميل.
      await DocumentFileService.instance.clearScopeFileCache(
        filesTable: scope.filesTable,
        storagePrefKey: scope.storagePrefKey,
      );
      if (Get.isRegistered<DocumentDownloadQueue>()) {
        Get.find<DocumentDownloadQueue>().clearStatusesForKind(scope.inboxKind);
      }
    }

    // استبعد أي مكاتبة موجودة حاليًا في الصادر حديثًا.
    final excludeRecentIds = <String>{};
    final recentRows = await _db.readData(
      'SELECT document_id FROM ${SaderInboxScope.recent.documentsTable}',
    );
    for (final row in recentRows) {
      final id = row['document_id']?.toString().trim() ?? '';
      if (id.isNotEmpty) excludeRecentIds.add(id);
    }

    final docs = (data['DOCS'] as List<dynamic>? ?? []);
    final apiDocIds = <String>{};
    final newDocs = <SyncedDocumentInfo>[];
    var skippedRecent = 0;

    for (final raw in docs) {
      if (raw is! Map) continue;
      final doc = Map<String, dynamic>.from(raw);
      final docId = doc['DOC_ID']?.toString() ?? '';
      if (docId.isEmpty) continue;

      if (excludeRecentIds.contains(docId)) {
        skippedRecent++;
        continue;
      }

      apiDocIds.add(docId);

      if (!replaceAll && await _docExists(scope.documentsTable, docId)) {
        continue;
      }

      await _insertSaderDocumentInto(doc, data, scope);
      newDocs.add(SyncedDocumentInfo(
        documentId: docId,
        title: doc['DOC_TITLE']?.toString() ?? docId,
      ));
    }

    await _mirrorSaderRelatedToTable(data, apiDocIds, scope.relatedTable);
    await _mirrorSaderTimelineToTable(data, apiDocIds, scope.timelineTable);

    debugPrint(
      '[SADER-ISOLATED] table=${scope.documentsTable} replaceAll=$replaceAll '
      'api=${docs.length} stored=${newDocs.length} '
      'skippedRecent=$skippedRecent',
    );

    return MetadataSyncResult(newDocuments: newDocs, totalFromApi: docs.length);
  }

  Future<void> _appendImportLog(String table, int count) async {
    final dateNow = DateTime.now().toIso8601String();
    final rows = await _db.readData('SELECT COUNT(*) as count FROM $table');
    final total = (rows.isNotEmpty ? rows.first['count'] : 0) as int? ?? 0;
    if (total == 0) {
      await _db.insertData(
        "INSERT INTO $table (import_date, imported_data_count, imported_from, imported_to) "
        "VALUES ('$dateNow', $count, 1, $count)",
      );
    } else {
      final last = await _db.readData(
        'SELECT imported_to FROM $table ORDER BY imported_to DESC LIMIT 1',
      );
      final lastTo = int.tryParse(last.first['imported_to']?.toString() ?? '') ?? 0;
      await _db.insertData(
        "INSERT INTO $table (import_date, imported_data_count, imported_from, imported_to) "
        "VALUES ('$dateNow', $count, ${lastTo + 1}, ${lastTo + count})",
      );
    }
  }

  Future<void> _syncWaredLookups(Map<String, dynamic> data) async {
    for (final raw in (data['SUBS'] as List<dynamic>? ?? [])) {
      if (raw is! Map) continue;
      final s = Map<String, dynamic>.from(raw);
      final code = SyncSql.subjectCodeFromMap(s);
      if (code == null) continue;
      final name = SyncSql.esc(s['ARC_FILE_NAME']);
      if (name.isEmpty) continue;
      await _db.insertData(
        "INSERT OR IGNORE INTO subjects (subject_code, subject_name) VALUES ('${SyncSql.esc(code)}', '$name')",
      );
    }
    for (final raw in (data['DEPNAMEACC'] as List<dynamic>? ?? [])) {
      if (raw is! Map) continue;
      final d = Map<String, dynamic>.from(raw);
      await _db.insertData(
        "INSERT OR IGNORE INTO fromDepartments (from_dep_code, from_dep_name) "
        "VALUES ('${SyncSql.esc(d['FROM_DEP_CODE'])}', '${SyncSql.esc(d['DEP_NAME_ACC'])}')",
      );
    }
    for (final raw in (data['DISRTDEPTNAMES'] as List<dynamic>? ?? [])) {
      if (raw is! Map) continue;
      final d = Map<String, dynamic>.from(raw);
      await _db.insertData(
        "INSERT OR IGNORE INTO fromDistributors (from_dist_dep_code, from_dist_dep_name) "
        "VALUES ('${SyncSql.esc(d['FROM_DISRT_DEPT_CODE'])}', '${SyncSql.esc(d['FROM_DISRT_DEPT_NAME'])}')",
      );
    }
  }

  Future<void> _syncSaderLookups(Map<String, dynamic> data) async {
    for (final raw in (data['SUBS'] as List<dynamic>? ?? [])) {
      if (raw is! Map) continue;
      final s = Map<String, dynamic>.from(raw);
      final code = SyncSql.subjectCodeFromMap(s);
      if (code == null) continue;
      final name = SyncSql.esc(s['ARC_FILE_NAME']);
      if (name.isEmpty) continue;
      await _db.insertData(
        "INSERT OR IGNORE INTO subjects (subject_code, subject_name) VALUES ('${SyncSql.esc(code)}', '$name')",
      );
    }
    for (final raw in (data['UNITS'] as List<dynamic>? ?? [])) {
      if (raw is! Map) continue;
      final u = Map<String, dynamic>.from(raw);
      await _db.insertData(
        "INSERT OR IGNORE INTO unitsSader (unit_code, unit_name) "
        "VALUES ('${SyncSql.esc(u['BRANCH_NO'])}', '${SyncSql.esc(u['BRANCH_NAME'])}')",
      );
    }
    for (final raw in (data['BRANCHES'] as List<dynamic>? ?? [])) {
      if (raw is! Map) continue;
      final b = Map<String, dynamic>.from(raw);
      final code = b['BRANCH_NO']?.toString();
      final name = b['BRANCH_NAME']?.toString();
      if (code == null || name == null) continue;
      await _db.insertData(
        "INSERT OR IGNORE INTO branches (branch_code, branch_head_nid, branch_name, is_main_branch) "
        "VALUES ('${SyncSql.esc(code)}', '${SyncSql.esc(b['CIV_ID_CARD_NO'] ?? '')}', "
        "'${SyncSql.esc(name)}', '${b['IS_MAIN_BRANCH'] ?? 0}')",
      );
    }
  }

  String _waredSubject(Map<String, dynamic> doc, Map<String, dynamic> data) {
    final inline = doc['ARC_FILE_NAME']?.toString().trim();
    if (inline != null && inline.isNotEmpty) return inline;
    final arc = SyncSql.subjectCodeFromMap(doc);
    if (arc == null) return 'غير مسجل';
    for (final raw in (data['SUBS'] as List<dynamic>? ?? [])) {
      if (raw is! Map) continue;
      final s = Map<String, dynamic>.from(raw);
      final subCode = SyncSql.subjectCodeFromMap(s);
      if (subCode == null) continue;
      if (subCode == arc) {
        return s['ARC_FILE_NAME']?.toString().trim() ?? 'غير مسجل';
      }
    }
    return 'غير مسجل';
  }

  Future<String> _lookupName(String sql, String fallback) async {
    final rows = await _db.readData(sql);
    if (rows.isEmpty) return fallback;
    return rows.first.values.first?.toString() ?? fallback;
  }

  Future<bool> _docExists(String table, String docId) async {
    final rows = await _db.readData(
      "SELECT 1 FROM $table WHERE document_id = '${SyncSql.esc(docId)}' LIMIT 1",
    );
    return rows.isNotEmpty;
  }

  String _syncTimestamp() =>
      DateTime.now().toLocal().add(const Duration(hours: 3)).toString();

  Future<bool> _upsertWaredDocument(
    Map<String, dynamic> doc,
    Map<String, dynamic> data,
  ) async {
    final docId = doc['DOC_ID']?.toString() ?? '';
    if (docId.isEmpty) return false;

    if (await _docExists('documents', docId)) {
      await _updateWaredDocumentFromApi(doc, data);
      return false;
    }

    await _insertWaredDocument(doc, data);
    await markWaredServerSynced(docId);
    return true;
  }

  Future<void> _insertWaredDocumentInto(
    Map<String, dynamic> doc,
    Map<String, dynamic> data,
    String tableName,
  ) async {
    final docId = SyncSql.esc(doc['DOC_ID']);
    final subjectName = SyncSql.esc(_waredSubject(doc, data));
    final fromDep = SyncSql.esc(await _lookupName(
      "SELECT from_dep_name FROM fromDepartments WHERE from_dep_code = '${SyncSql.esc(doc['FROM_DEP_CODE'])}'",
      doc['FROM_DEP_CODE']?.toString() ?? 'غير مسجل',
    ));
    final fromDist = SyncSql.esc(await _lookupName(
      "SELECT from_dist_dep_name FROM fromDistributors WHERE from_dist_dep_code = '${SyncSql.esc(doc['FROM_DISRT_DEPT_CODE'])}'",
      doc['FROM_DISRT_DEPT_CODE']?.toString() ?? 'غير مسجل',
    ));
    final toDep = SyncSql.esc(await _lookupName(
      "SELECT branch_name FROM branches WHERE branch_code = '${SyncSql.esc(doc['TO_DEP_CODE'])}'",
      doc['TO_DEP_CODE']?.toString() ?? 'غير مسجل',
    ));
    final secCode = SyncSql.arcCode(doc['SEC_CODE']);
    final priCode = SyncSql.arcCode(doc['PRIORITY_CODE']);
    final security = SyncSql.esc(await _lookupName(
      "SELECT security_name FROM security WHERE security_code = '$secCode'",
      secCode.toString(),
    ));
    final priority = SyncSql.esc(await _lookupName(
      "SELECT priority_name FROM priority WHERE priority_code = '$priCode'",
      priCode.toString(),
    ));
    final importDate = DateTime.now().toIso8601String();
    final ts = _syncTimestamp();
    var boolHandwrite = 0;
    try {
      final existing = await _db.readData(
        "SELECT bool_handwrite FROM $tableName WHERE document_id = '$docId' LIMIT 1",
      );
      if (existing.isNotEmpty) {
        final raw = existing.first['bool_handwrite'];
        if (raw == 1 || raw == '1' || raw == 1.0 || raw == '1.0') {
          boolHandwrite = 1;
        }
      }
    } catch (_) {}

    await _db.insertData("""
      INSERT OR REPLACE INTO $tableName (
        document_id, document_number, document_title, document_subject,
        document_date, document_time, from_dep_code, to_dep_code, from_dist_dep_code,
        security_code, priority_code, imported_date, manager_notes, deputy_notes,
        manager_flag, deputy_flag, from_manager_flag, from_deputy_flag, doc_in_no,
        is_changed, server_synced_at, is_distributed, source_from_dep_code,
        bool_handwrite
      ) VALUES (
        '$docId', '${SyncSql.esc(doc['DOC_NUMBER'] ?? 'غير مسجل')}', '${SyncSql.esc(doc['DOC_TITLE'])}',
        '$subjectName', '${SyncSql.esc(doc['DOC_DATE'])}', '${SyncSql.esc(doc['DOC_TIME'])}',
        '$fromDep', '$toDep', '$fromDist', '$security', '$priority', '$importDate',
        '${SyncSql.esc(doc['MANAGER_NOTES'])}', '${SyncSql.esc(doc['DEPUTY_NOTES'])}',
        '${SyncSql.esc(doc['MGRFLAG'])}', '${SyncSql.esc(doc['DEBUTYFLAG'])}',
        '${SyncSql.esc(doc['FROMMGRFLAG'])}', '${SyncSql.esc(doc['FROMDEPUTYFLAG'])}',
        '${SyncSql.esc(doc['DOC_IN_NO'])}', 0, '$ts', 0,
        '${SyncSql.esc(doc['FROM_DEP_CODE'])}', $boolHandwrite
      )
    """);
  }

  Future<void> _updateWaredDocumentFromApi(
    Map<String, dynamic> doc,
    Map<String, dynamic> data,
  ) async {
    final docId = SyncSql.esc(doc['DOC_ID']);
    final subjectName = SyncSql.esc(_waredSubject(doc, data));
    final fromDep = SyncSql.esc(await _lookupName(
      "SELECT from_dep_name FROM fromDepartments WHERE from_dep_code = '${SyncSql.esc(doc['FROM_DEP_CODE'])}'",
      doc['FROM_DEP_CODE']?.toString() ?? 'غير مسجل',
    ));
    final fromDist = SyncSql.esc(await _lookupName(
      "SELECT from_dist_dep_name FROM fromDistributors WHERE from_dist_dep_code = '${SyncSql.esc(doc['FROM_DISRT_DEPT_CODE'])}'",
      doc['FROM_DISRT_DEPT_CODE']?.toString() ?? 'غير مسجل',
    ));
    final toDep = SyncSql.esc(await _lookupName(
      "SELECT branch_name FROM branches WHERE branch_code = '${SyncSql.esc(doc['TO_DEP_CODE'])}'",
      doc['TO_DEP_CODE']?.toString() ?? 'غير مسجل',
    ));
    final secCode = SyncSql.arcCode(doc['SEC_CODE']);
    final priCode = SyncSql.arcCode(doc['PRIORITY_CODE']);
    final security = SyncSql.esc(await _lookupName(
      "SELECT security_name FROM security WHERE security_code = '$secCode'",
      secCode.toString(),
    ));
    final priority = SyncSql.esc(await _lookupName(
      "SELECT priority_name FROM priority WHERE priority_code = '$priCode'",
      priCode.toString(),
    ));
    final ts = _syncTimestamp();

    await _db.updateData("""
      UPDATE documents SET
        document_number = '${SyncSql.esc(doc['DOC_NUMBER'] ?? 'غير مسجل')}',
        document_title = '${SyncSql.esc(doc['DOC_TITLE'])}',
        document_subject = '$subjectName',
        document_date = '${SyncSql.esc(doc['DOC_DATE'])}',
        document_time = '${SyncSql.esc(doc['DOC_TIME'])}',
        from_dep_code = '$fromDep',
        to_dep_code = '$toDep',
        from_dist_dep_code = '$fromDist',
        security_code = '$security',
        priority_code = '$priority',
        manager_notes = '${SyncSql.esc(doc['MANAGER_NOTES'])}',
        deputy_notes = '${SyncSql.esc(doc['DEPUTY_NOTES'])}',
        manager_flag = '${SyncSql.esc(doc['MGRFLAG'])}',
        deputy_flag = '${SyncSql.esc(doc['DEBUTYFLAG'])}',
        from_manager_flag = '${SyncSql.esc(doc['FROMMGRFLAG'])}',
        from_deputy_flag = '${SyncSql.esc(doc['FROMDEPUTYFLAG'])}',
        doc_in_no = '${SyncSql.esc(doc['DOC_IN_NO'])}',
        source_from_dep_code = '${SyncSql.esc(doc['FROM_DEP_CODE'])}',
        is_changed = 0,
        server_synced_at = '$ts'
      WHERE document_id = '$docId'
    """);
  }

  Future<void> _insertWaredDocument(
    Map<String, dynamic> doc,
    Map<String, dynamic> data,
  ) async {
    final docId = SyncSql.esc(doc['DOC_ID']);
    final subjectName = SyncSql.esc(_waredSubject(doc, data));
    final fromDep = SyncSql.esc(await _lookupName(
      "SELECT from_dep_name FROM fromDepartments WHERE from_dep_code = '${SyncSql.esc(doc['FROM_DEP_CODE'])}'",
      doc['FROM_DEP_CODE']?.toString() ?? 'غير مسجل',
    ));
    final fromDist = SyncSql.esc(await _lookupName(
      "SELECT from_dist_dep_name FROM fromDistributors WHERE from_dist_dep_code = '${SyncSql.esc(doc['FROM_DISRT_DEPT_CODE'])}'",
      doc['FROM_DISRT_DEPT_CODE']?.toString() ?? 'غير مسجل',
    ));
    final toDep = SyncSql.esc(await _lookupName(
      "SELECT branch_name FROM branches WHERE branch_code = '${SyncSql.esc(doc['TO_DEP_CODE'])}'",
      doc['TO_DEP_CODE']?.toString() ?? 'غير مسجل',
    ));
    final secCode = SyncSql.arcCode(doc['SEC_CODE']);
    final priCode = SyncSql.arcCode(doc['PRIORITY_CODE']);
    final security = SyncSql.esc(await _lookupName(
      "SELECT security_name FROM security WHERE security_code = '$secCode'",
      secCode.toString(),
    ));
    final priority = SyncSql.esc(await _lookupName(
      "SELECT priority_name FROM priority WHERE priority_code = '$priCode'",
      priCode.toString(),
    ));
    final importDate = DateTime.now().toIso8601String();

    await _db.insertData("""
      INSERT OR IGNORE INTO documents (
        document_id, document_number, document_title, document_subject,
        document_date, document_time, from_dep_code, to_dep_code, from_dist_dep_code,
        security_code, priority_code, imported_date, manager_notes, deputy_notes,
        manager_flag, deputy_flag, from_manager_flag, from_deputy_flag, doc_in_no,
        source_from_dep_code
      ) VALUES (
        '$docId', '${SyncSql.esc(doc['DOC_NUMBER'] ?? 'غير مسجل')}', '${SyncSql.esc(doc['DOC_TITLE'])}',
        '$subjectName', '${SyncSql.esc(doc['DOC_DATE'])}', '${SyncSql.esc(doc['DOC_TIME'])}',
        '$fromDep', '$toDep', '$fromDist', '$security', '$priority', '$importDate',
        '${SyncSql.esc(doc['MANAGER_NOTES'])}', '${SyncSql.esc(doc['DEPUTY_NOTES'])}',
        '${SyncSql.esc(doc['MGRFLAG'])}', '${SyncSql.esc(doc['DEBUTYFLAG'])}',
        '${SyncSql.esc(doc['FROMMGRFLAG'])}', '${SyncSql.esc(doc['FROMDEPUTYFLAG'])}',
        '${SyncSql.esc(doc['DOC_IN_NO'])}',
        '${SyncSql.esc(doc['FROM_DEP_CODE'])}'
      )
    """);
  }

  Future<void> _mirrorWaredRelatedToTable(
    Map<String, dynamic> data,
    Set<String> apiDocIds,
    String relatedTable,
  ) async {
    for (final parentId in apiDocIds) {
      await _db.deleteData(
        "DELETE FROM $relatedTable WHERE parent_document_id = '${SyncSql.esc(parentId)}'",
      );
    }

    final inResponse = (data['RELATEDDOCS'] as List<dynamic>? ?? []).length;
    var inserted = 0;
    var skippedEmptyParent = 0;
    var skippedUnknownParent = 0;

    for (final raw in (data['RELATEDDOCS'] as List<dynamic>? ?? [])) {
      if (raw is! Map) continue;
      final doc = Map<String, dynamic>.from(raw);
      final parentId = doc['PARENT_DOC_ID']?.toString() ?? '';
      if (parentId.isEmpty) {
        skippedEmptyParent++;
        continue;
      }
      if (!apiDocIds.contains(parentId)) {
        skippedUnknownParent++;
        continue;
      }

      final rowId = await _db.insertData(
        "INSERT OR IGNORE INTO $relatedTable "
        "(document_id, document_number, document_title, parent_document_id, parent_document_number, document_date) "
        "VALUES ('${SyncSql.esc(doc['DOC_ID'])}', '${SyncSql.esc(doc['DOCNUM'])}', "
        "'${SyncSql.esc(doc['DOC_TITLE'])}', '${SyncSql.esc(doc['PARENT_DOC_ID'])}', "
        "'${SyncSql.esc(doc['PARENTDOCNUM'])}', '${SyncSql.esc(doc['DOC_DATE'])}')",
      );
      if (rowId > 0) inserted++;
    }

    SyncResponseLogger.logRelatedSyncResult(
      inbox: relatedTable,
      inApiResponse: inResponse,
      inserted: inserted,
      skippedUnknownParent: skippedUnknownParent,
      skippedEmptyParent: skippedEmptyParent,
    );
  }

  Future<void> _mirrorWaredDistributionsToTable({
    required Map<String, dynamic> data,
    required Set<String> apiDocIds,
    required WaredInboxScope scope,
  }) async {
    final locallyChangedDocIds = <String>{};
    if (!scope.isReadOnly) {
      for (final docId in apiDocIds) {
        final localRows = await _db.readData(
          "SELECT is_changed FROM ${scope.documentsTable} "
          "WHERE document_id = '${SyncSql.esc(docId)}' LIMIT 1",
        );
        final changed = localRows.isNotEmpty ? localRows.first['is_changed'] : 0;
        if (changed == 1 || changed == '1') {
          locallyChangedDocIds.add(docId);
          continue;
        }
        await _db.deleteData(
          "DELETE FROM ${scope.distributionsTable} WHERE document_id = '${SyncSql.esc(docId)}'",
        );
        await _db.updateData(
          "UPDATE ${scope.documentsTable} SET is_distributed = 0 "
          "WHERE document_id = '${SyncSql.esc(docId)}'",
        );
      }
    } else {
      for (final docId in apiDocIds) {
        await _db.deleteData(
          "DELETE FROM ${scope.distributionsTable} WHERE document_id = '${SyncSql.esc(docId)}'",
        );
      }
    }

    for (final raw in (data['DISTRIBUTIONSDOCS'] as List<dynamic>? ?? [])) {
      if (raw is! Map) continue;
      final doc = Map<String, dynamic>.from(raw);
      final docId = doc['DOC_ID']?.toString() ?? '';
      if (docId.isEmpty || !apiDocIds.contains(docId)) continue;
      if (locallyChangedDocIds.contains(docId)) continue;

      final flags = await _waredDistributionOriginFlagsForTable(
        docId,
        scope.documentsTable,
      );
      final docDate = doc['PLANNED_FINISH_DATE']?.toString().split('T').first ?? '';
      final docTime = doc['PLANNED_FINISH_TIME']?.toString() ?? '';
      await _db.insertData(
        "INSERT INTO ${scope.distributionsTable} "
        "(document_id, person_nid, branch_code, distribution_note, distribution_type, "
        "assignment_end_date, is_from_manager, is_from_deputy, is_main) VALUES "
        "('${SyncSql.esc(docId)}', '${SyncSql.esc(doc['PERSON_CODE_OPTIONAL'])}', "
        "'${SyncSql.esc(doc['TO_DEP_CODE'])}', '${SyncSql.esc(doc['DISTRIBUTION_NOTES'])}', "
        "'${SyncSql.esc(doc['MAIN_FLAG'])}', '$docDate $docTime', "
        "'${flags.$1}', '${flags.$2}', "
        "'${SyncSql.esc(doc['IS_MAIN_BRANCH'])}')",
      );

      if (scope.isReadOnly) {
        await _db.updateData(
          "UPDATE ${scope.documentsTable} SET is_distributed = 1 "
          "WHERE document_id = '${SyncSql.esc(docId)}'",
        );
      }
    }
  }

  Future<(String, String)> _waredDistributionOriginFlagsForTable(
    String docId,
    String documentsTable,
  ) async {
    final docFlags = await _db.readData(
      "SELECT from_manager_flag, from_deputy_flag FROM $documentsTable "
      "WHERE document_id = '${SyncSql.esc(docId)}'",
    );
    if (docFlags.isEmpty) return ('0', '0');

    final fromManager = docFlags.first['from_manager_flag']?.toString() ?? '';
    final fromDeputy = docFlags.first['from_deputy_flag']?.toString() ?? '';

    if (fromManager == '1' || fromManager == '1.0') {
      return ('1', '0');
    }
    if (fromDeputy == '1' || fromDeputy == '1.0') {
      return ('0', '1');
    }
    return ('0', '0');
  }

  Future<void> _mirrorWaredRelated(
    Map<String, dynamic> data,
    Set<String> apiDocIds,
  ) async {
    for (final parentId in apiDocIds) {
      await _db.deleteData(
        "DELETE FROM relatedDocuments WHERE parent_document_id = '${SyncSql.esc(parentId)}'",
      );
    }

    final inResponse = (data['RELATEDDOCS'] as List<dynamic>? ?? []).length;
    var inserted = 0;
    var skippedEmptyParent = 0;
    var skippedUnknownParent = 0;

    for (final raw in (data['RELATEDDOCS'] as List<dynamic>? ?? [])) {
      if (raw is! Map) continue;
      final doc = Map<String, dynamic>.from(raw);
      final parentId = doc['PARENT_DOC_ID']?.toString() ?? '';
      if (parentId.isEmpty) {
        skippedEmptyParent++;
        continue;
      }
      if (!apiDocIds.contains(parentId)) {
        skippedUnknownParent++;
        continue;
      }

      final rowId = await _db.insertData(
        "INSERT OR IGNORE INTO relatedDocuments "
        "(document_id, document_number, document_title, parent_document_id, parent_document_number, document_date) "
        "VALUES ('${SyncSql.esc(doc['DOC_ID'])}', '${SyncSql.esc(doc['DOCNUM'])}', "
        "'${SyncSql.esc(doc['DOC_TITLE'])}', '${SyncSql.esc(doc['PARENT_DOC_ID'])}', "
        "'${SyncSql.esc(doc['PARENTDOCNUM'])}', '${SyncSql.esc(doc['DOC_DATE'])}')",
      );
      if (rowId > 0) inserted++;
    }

    SyncResponseLogger.logRelatedSyncResult(
      inbox: 'WARED',
      inApiResponse: inResponse,
      inserted: inserted,
      skippedUnknownParent: skippedUnknownParent,
      skippedEmptyParent: skippedEmptyParent,
    );
  }

  Future<void> _mirrorWaredDistributions(
    Map<String, dynamic> data,
    Set<String> apiDocIds,
  ) async {
    final locallyChangedDocIds = <String>{};
    for (final docId in apiDocIds) {
      final localRows = await _db.readData(
        "SELECT is_changed FROM documents WHERE document_id = '${SyncSql.esc(docId)}' LIMIT 1",
      );
      final changed = localRows.isNotEmpty ? localRows.first['is_changed'] : 0;
      if (changed == 1 || changed == '1') {
        // لو معدّلة محليًا وفيها توزيعات — نحافظ عليها.
        // لو معدّلة لكن جدول التوزيعات فاضي — اسمح بإعادة الملء من API
        // عشان Insertwaredafteredit مايتبعتش بدون distributions.
        final distRows = await _db.readData(
          "SELECT 1 FROM distributions WHERE document_id = '${SyncSql.esc(docId)}' LIMIT 1",
        );
        if (distRows.isNotEmpty) {
          locallyChangedDocIds.add(docId);
          continue;
        }
        debugPrint(
          '[WARED-MIRROR] $docId is_changed=1 بدون توزيعات محلية — '
          'إعادة ملء من DISTRIBUTIONSDOCS',
        );
      }
      await _db.deleteData(
        "DELETE FROM distributions WHERE document_id = '${SyncSql.esc(docId)}'",
      );
      await _db.updateData(
        "UPDATE documents SET is_distributed = 0 WHERE document_id = '${SyncSql.esc(docId)}'",
      );
    }

    final docsWithDistributions = <String>{};
    for (final raw in (data['DISTRIBUTIONSDOCS'] as List<dynamic>? ?? [])) {
      if (raw is! Map) continue;
      final doc = Map<String, dynamic>.from(raw);
      final docId = doc['DOC_ID']?.toString() ?? '';
      if (docId.isEmpty || !apiDocIds.contains(docId)) continue;
      if (locallyChangedDocIds.contains(docId)) continue;

      final flags = await _waredDistributionOriginFlags(docId);
      final docDate = doc['PLANNED_FINISH_DATE']?.toString().split('T').first ?? '';
      final docTime = doc['PLANNED_FINISH_TIME']?.toString() ?? '';
      await _db.insertData(
        "INSERT INTO distributions "
        "(document_id, person_nid, branch_code, distribution_note, distribution_type, "
        "assignment_end_date, is_from_manager, is_from_deputy, is_main) VALUES "
        "('${SyncSql.esc(docId)}', '${SyncSql.esc(doc['PERSON_CODE_OPTIONAL'])}', "
        "'${SyncSql.esc(doc['TO_DEP_CODE'])}', '${SyncSql.esc(doc['DISTRIBUTION_NOTES'])}', "
        "'${SyncSql.esc(doc['MAIN_FLAG'])}', '$docDate $docTime', "
        "'${flags.$1}', '${flags.$2}', "
        "'${SyncSql.esc(doc['IS_MAIN_BRANCH'])}')",
      );
      docsWithDistributions.add(docId);
    }

    for (final docId in docsWithDistributions) {
      // لا نضع is_distributed = 1 من السيرفر — فقط saveDistribution() المحلي يضعها
      await markWaredServerSynced(docId);
    }
  }

  Future<void> _mirrorSaderRelated(
    Map<String, dynamic> data,
    Set<String> apiDocIds,
  ) =>
      _mirrorSaderRelatedToTable(data, apiDocIds, 'relatedDocumentsSader');

  Future<void> _mirrorSaderRelatedToTable(
    Map<String, dynamic> data,
    Set<String> apiDocIds,
    String relatedTable,
  ) async {
    for (final parentId in apiDocIds) {
      await _db.deleteData(
        "DELETE FROM $relatedTable WHERE parent_document_id = '${SyncSql.esc(parentId)}'",
      );
    }

    final inResponse = (data['RELATEDDOCS'] as List<dynamic>? ?? []).length;
    var inserted = 0;
    var skippedEmptyParent = 0;
    var skippedUnknownParent = 0;

    for (final raw in (data['RELATEDDOCS'] as List<dynamic>? ?? [])) {
      if (raw is! Map) continue;
      final doc = Map<String, dynamic>.from(raw);
      final parentId = doc['PARENT_DOC_ID']?.toString() ?? '';
      if (parentId.isEmpty) {
        skippedEmptyParent++;
        continue;
      }
      if (!apiDocIds.contains(parentId)) {
        skippedUnknownParent++;
        continue;
      }

      final rowId = await _db.insertData(
        "INSERT OR IGNORE INTO $relatedTable "
        "(document_id, document_number, document_title, parent_document_id, parent_document_number, document_date) "
        "VALUES ('${SyncSql.esc(doc['DOC_ID'])}', '${SyncSql.esc(doc['DOCNUM'])}', "
        "'${SyncSql.esc(doc['DOC_TITLE'])}', '${SyncSql.esc(doc['PARENT_DOC_ID'])}', "
        "'${SyncSql.esc(doc['PARENTDOCNUM'])}', '${SyncSql.esc(doc['DOC_DATE'])}')",
      );
      if (rowId > 0) inserted++;
    }

    SyncResponseLogger.logRelatedSyncResult(
      inbox: 'SADER',
      inApiResponse: inResponse,
      inserted: inserted,
      skippedUnknownParent: skippedUnknownParent,
      skippedEmptyParent: skippedEmptyParent,
    );
  }

  Future<void> _mirrorSaderTimeline(
    Map<String, dynamic> data,
    Set<String> apiDocIds,
  ) =>
      _mirrorSaderTimelineToTable(data, apiDocIds, 'timeLineSader');

  Future<void> _mirrorSaderTimelineToTable(
    Map<String, dynamic> data,
    Set<String> apiDocIds,
    String timelineTable,
  ) async {
    final timelineRaw = data['timeline'] as List<dynamic>? ?? [];

    for (final docId in apiDocIds) {
      await _db.deleteData(
        "DELETE FROM $timelineTable WHERE document_id = '${SyncSql.esc(docId)}'",
      );

      final entries = SaderTimelineUtils.activeEntries(
        timelineRaw,
        docId: docId,
      );
      for (final doc in entries) {
        await _db.insertData(
          "INSERT INTO $timelineTable (document_id, sender, sender_date, sender_time, "
          "receiver, receiver_date, receiver_time) VALUES "
          "('${SyncSql.esc(docId)}', '${SyncSql.esc(doc['SENDER'])}', "
          "'${SyncSql.esc(doc['SEND_DATE'])}', '${SyncSql.esc(doc['SEND_TIME'])}', "
          "'${SyncSql.esc(doc['RECEIVER'])}', '${SyncSql.esc(doc['RECIEVE_DATE'])}', "
          "'${SyncSql.esc(doc['RECIEVE_TIME'])}')",
        );
      }
    }
  }

  Future<(String, String)> _waredDistributionOriginFlags(String docId) async {
    final docFlags = await _db.readData(
      "SELECT from_manager_flag, from_deputy_flag FROM documents "
      "WHERE document_id = '${SyncSql.esc(docId)}'",
    );
    if (docFlags.isEmpty) return ('0', '0');

    final fromManager = docFlags.first['from_manager_flag']?.toString() ?? '';
    final fromDeputy = docFlags.first['from_deputy_flag']?.toString() ?? '';

    if (fromManager == '1' || fromManager == '1.0') {
      return ('1', '0');
    }
    if (fromDeputy == '1' || fromDeputy == '1.0') {
      return ('0', '1');
    }
    return ('0', '0');
  }

  String _saderSubject(Map<String, dynamic> doc, Map<String, dynamic> data) {
    final inline = doc['ARC_FILE_NAME']?.toString().trim();
    if (inline != null && inline.isNotEmpty) return inline;
    return _waredSubject(doc, data);
  }

  String _timelineSender(String docId, Map<String, dynamic> data) {
    final entries = SaderTimelineUtils.activeEntries(
      data['timeline'] as List<dynamic>?,
      docId: docId,
    );
    if (entries.isEmpty) return '';
    return entries.first['SENDER']?.toString() ?? '';
  }

  String _unitName(String code, Map<String, dynamic> data) {
    for (final raw in (data['UNITS'] as List<dynamic>? ?? [])) {
      if (raw is! Map) continue;
      final u = Map<String, dynamic>.from(raw);
      if (u['BRANCH_NO']?.toString() == code) {
        return u['BRANCH_NAME']?.toString() ?? code;
      }
    }
    return code;
  }

  /// أرشيف الصادر يرجّع الأسماء جاهزة في TO_DEP_NAME — بدون تحويل أكواد.
  String _saderToDepDisplay(
    Map<String, dynamic> doc,
    Map<String, dynamic> data,
  ) {
    final inlineNames = doc['TO_DEP_NAME']?.toString() ?? '';
    final cleaned = _cleanToDepNames(inlineNames);
    if (cleaned.isNotEmpty) return cleaned;
    return _saderToDepNames(doc['TO_DEP_CODE']?.toString() ?? '', data);
  }

  /// "أساسي (جهة أولى, جهة ثانية,)" → "جهة أولى,جهة ثانية"
  String _cleanToDepNames(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final groups = RegExp(r'\(([^)]*)\)').allMatches(trimmed);
    final inner = groups.isEmpty
        ? trimmed
        : groups.map((m) => m.group(1) ?? '').join(',');
    return inner
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .join(',');
  }

  /// يحوّل TO_DEP_CODE (جهة واحدة أو أكثر مفصولة بفاصلة) لأسماء جهات.
  String _saderToDepNames(String raw, Map<String, dynamic> data) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return 'غير مسجل';
    if (!trimmed.contains(',')) {
      return _unitName(trimmed, data);
    }
    return trimmed
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .map((code) => _unitName(code, data))
        .join(',');
  }

  String _branchName(String code, Map<String, dynamic> data) {
    if (code.isEmpty) return code;
    for (final raw in (data['BRANCHES'] as List<dynamic>? ?? [])) {
      if (raw is! Map) continue;
      final b = Map<String, dynamic>.from(raw);
      if (b['BRANCH_NO']?.toString() == code) {
        return b['BRANCH_NAME']?.toString() ?? code;
      }
    }
    for (final raw in (data['UNITS'] as List<dynamic>? ?? [])) {
      if (raw is! Map) continue;
      final u = Map<String, dynamic>.from(raw);
      if (u['BRANCH_NO']?.toString() == code) {
        return u['BRANCH_NAME']?.toString() ?? code;
      }
    }
    return code;
  }

  Future<bool> _upsertSaderDocument(
    Map<String, dynamic> doc,
    Map<String, dynamic> data,
  ) async {
    final docId = doc['DOC_ID']?.toString() ?? '';
    if (docId.isEmpty) return false;

    if (await _docExists('documentsSader', docId)) {
      await _updateSaderDocumentFromApi(doc, data);
      return false;
    }

    await _insertSaderDocument(doc, data);
    return true;
  }

  Future<void> _updateSaderDocumentFromApi(
    Map<String, dynamic> doc,
    Map<String, dynamic> data,
  ) async {
    final docId = doc['DOC_ID']?.toString() ?? '';
    final subjectName = SyncSql.esc(_saderSubject(doc, data));
    final toDepCode = doc['TO_DEP_CODE']?.toString() ?? '';
    final toDepName = SyncSql.esc(_saderToDepNames(toDepCode, data));
    final fromDepRaw = doc['FROM_DEP_CODE']?.toString() ?? '';
    final fromDepCode = SyncSql.esc(fromDepRaw);
    if (fromDepRaw.isNotEmpty) {
      final branchName = await _lookupName(
        "SELECT branch_name FROM branches WHERE branch_code = '${SyncSql.esc(fromDepRaw)}'",
        _branchName(fromDepRaw, data),
      );
      if (branchName != fromDepRaw) {
        await _db.insertData(
          "INSERT OR IGNORE INTO branches (branch_code, branch_head_nid, branch_name, is_main_branch) "
          "VALUES ('$fromDepCode', '', '${SyncSql.esc(branchName)}', 0)",
        );
      }
    }
    final secCode = SyncSql.arcCode(doc['SEC_CODE']);
    final priCode = SyncSql.arcCode(doc['PRIORITY_CODE']);
    final security = SyncSql.esc(await _lookupName(
      "SELECT security_name FROM security WHERE security_code = '$secCode'",
      secCode.toString(),
    ));
    final priority = SyncSql.esc(await _lookupName(
      "SELECT priority_name FROM priority WHERE priority_code = '$priCode'",
      priCode.toString(),
    ));

    final timelineSender = _timelineSender(docId, data);
    var senderName = timelineSender;
    var senderRank = '';
    var lastSenderName = timelineSender;
    var lastSenderRank = '';

    if (timelineSender.isEmpty) {
      final senders = doc['SENDERS']?.toString().split(',') ?? [];
      if (senders.isNotEmpty) {
        final first = senders.first.trim();
        final last = senders.last.trim();
        final firstOff = await _db.readData(
          "SELECT officer_name, rank_name FROM officers WHERE officer_nid = '${SyncSql.esc(first)}'",
        );
        if (firstOff.isNotEmpty) {
          senderName = firstOff.first['officer_name']?.toString() ?? first;
          senderRank = firstOff.first['rank_name']?.toString() ?? '';
        } else {
          senderName = first;
        }
        if (last != first) {
          final lastOff = await _db.readData(
            "SELECT officer_name, rank_name FROM officers WHERE officer_nid = '${SyncSql.esc(last)}'",
          );
          if (lastOff.isNotEmpty) {
            lastSenderName = lastOff.first['officer_name']?.toString() ?? last;
            lastSenderRank = lastOff.first['rank_name']?.toString() ?? '';
          } else {
            lastSenderName = last;
          }
        } else {
          lastSenderName = senderName;
          lastSenderRank = senderRank;
        }
      }
    }

    final confirmed = SyncSql.arcCode(doc['CONFIRMED_FLAG'] ?? doc['MGR_CONFIRMAITON']);
    final ts = _syncTimestamp();

    await _db.updateData("""
      UPDATE documentsSader SET
        document_number = '${SyncSql.esc(doc['DOC_NUMBER'] ?? 'غير مسجل')}',
        document_title = '${SyncSql.esc(doc['DOC_TITLE'])}',
        document_subject = '$subjectName',
        document_date = '${SyncSql.esc(doc['DOC_DATE'])}',
        document_time = '${SyncSql.esc(doc['DOC_TIME'])}',
        from_dep_code = '$fromDepCode',
        to_dep_code = '$toDepName',
        security_code = '$security',
        priority_code = '$priority',
        sender = '${SyncSql.esc(senderName)}',
        sender_rank = '${SyncSql.esc(senderRank)}',
        last_sender = '${SyncSql.esc(lastSenderName)}',
        last_sender_rank = '${SyncSql.esc(lastSenderRank)}',
        is_confirmed = $confirmed,
        is_changed = 0,
        server_synced_at = '$ts'
      WHERE document_id = '${SyncSql.esc(docId)}'
    """);

    if (confirmed == 1 || confirmed == 2) {
      await markSaderServerSynced(docId);
    }
  }

  Future<void> _insertSaderDocument(
    Map<String, dynamic> doc,
    Map<String, dynamic> data,
  ) =>
      _insertSaderDocumentInto(doc, data, SaderInboxScope.recent);

  Future<void> _insertSaderDocumentInto(
    Map<String, dynamic> doc,
    Map<String, dynamic> data,
    SaderInboxScope scope,
  ) async {
    final docId = doc['DOC_ID']?.toString() ?? '';
    final subjectName = SyncSql.esc(_saderSubject(doc, data));
    final toDepName = SyncSql.esc(
      scope.source == SaderInboxSource.archive
          ? _saderToDepDisplay(doc, data)
          : _saderToDepNames(doc['TO_DEP_CODE']?.toString() ?? '', data),
    );
    final fromDepRaw = doc['FROM_DEP_CODE']?.toString() ?? '';
    final fromDepCode = SyncSql.esc(fromDepRaw);
    if (fromDepRaw.isNotEmpty) {
      final branchName = await _lookupName(
        "SELECT branch_name FROM branches WHERE branch_code = '${SyncSql.esc(fromDepRaw)}'",
        _branchName(fromDepRaw, data),
      );
      if (branchName != fromDepRaw) {
        await _db.insertData(
          "INSERT OR IGNORE INTO branches (branch_code, branch_head_nid, branch_name, is_main_branch) "
          "VALUES ('$fromDepCode', '', '${SyncSql.esc(branchName)}', 0)",
        );
      }
    }
    final secCode = SyncSql.arcCode(doc['SEC_CODE']);
    final priCode = SyncSql.arcCode(doc['PRIORITY_CODE']);
    final security = SyncSql.esc(await _lookupName(
      "SELECT security_name FROM security WHERE security_code = '$secCode'",
      secCode.toString(),
    ));
    final priority = SyncSql.esc(await _lookupName(
      "SELECT priority_name FROM priority WHERE priority_code = '$priCode'",
      priCode.toString(),
    ));

    final timelineSender = _timelineSender(docId, data);
    var senderName = timelineSender;
    var senderRank = '';
    var lastSenderName = timelineSender;
    var lastSenderRank = '';

    if (timelineSender.isEmpty) {
      final senders = doc['SENDERS']?.toString().split(',') ?? [];
      if (senders.isNotEmpty) {
        final first = senders.first.trim();
        final last = senders.last.trim();
        final firstOff = await _db.readData(
          "SELECT officer_name, rank_name FROM officers WHERE officer_nid = '${SyncSql.esc(first)}'",
        );
        if (firstOff.isNotEmpty) {
          senderName = firstOff.first['officer_name']?.toString() ?? first;
          senderRank = firstOff.first['rank_name']?.toString() ?? '';
        } else {
          senderName = first;
        }
        if (last != first) {
          final lastOff = await _db.readData(
            "SELECT officer_name, rank_name FROM officers WHERE officer_nid = '${SyncSql.esc(last)}'",
          );
          if (lastOff.isNotEmpty) {
            lastSenderName = lastOff.first['officer_name']?.toString() ?? last;
            lastSenderRank = lastOff.first['rank_name']?.toString() ?? '';
          } else {
            lastSenderName = last;
          }
        } else {
          lastSenderName = senderName;
          lastSenderRank = senderRank;
        }
      }
    }

    final confirmed = SyncSql.arcCode(doc['CONFIRMED_FLAG'] ?? doc['MGR_CONFIRMAITON']);
    final importDate = DateTime.now().toIso8601String();

    await _db.insertData("""
      INSERT OR IGNORE INTO ${scope.documentsTable} (
        document_id, document_number, document_title, document_subject,
        document_date, document_time, from_dep_code, to_dep_code,
        security_code, priority_code, imported_date,
        sender, sender_rank, last_sender, last_sender_rank, is_confirmed
      ) VALUES (
        '${SyncSql.esc(docId)}', '${SyncSql.esc(doc['DOC_NUMBER'] ?? 'غير مسجل')}',
        '${SyncSql.esc(doc['DOC_TITLE'])}', '$subjectName',
        '${SyncSql.esc(doc['DOC_DATE'])}', '${SyncSql.esc(doc['DOC_TIME'])}',
        '$fromDepCode', '$toDepName', '$security', '$priority', '$importDate',
        '${SyncSql.esc(senderName)}', '${SyncSql.esc(senderRank)}',
        '${SyncSql.esc(lastSenderName)}', '${SyncSql.esc(lastSenderRank)}', $confirmed
      )
    """);

    if (!scope.isReadOnly && (confirmed == 1 || confirmed == 2)) {
      await markSaderServerSynced(docId);
    }
  }
}
