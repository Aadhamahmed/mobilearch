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

/// آخر رد توزيعات اتحفظ في الجلسة، عشان زر التوزيع يقارن الرد بالشاشة.
class WaredDistributionArrival {
  static final Map<String, WaredDistributionArrival> _byDoc = {};

  final bool keyPresent;
  final int responseTotal;
  final int forThisDoc;
  final int inserted;
  final String responseKeys;

  const WaredDistributionArrival({
    required this.keyPresent,
    required this.responseTotal,
    required this.forThisDoc,
    required this.inserted,
    required this.responseKeys,
  });

  static void remember({
    required String documentsTable,
    required String documentId,
    required WaredDistributionArrival arrival,
  }) {
    _byDoc['$documentsTable|$documentId'] = arrival;
  }

  static WaredDistributionArrival? lookup(
    String documentsTable,
    String documentId,
  ) {
    return _byDoc['$documentsTable|$documentId'];
  }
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
    // أرشيف: لا نمسح مكاتبة مفتوحة للتعديل (نسختها في الوارد حديثاً)
    // ولا توزيعاتها/ملفها لو فيها تعديل محلي لم يُستبدل بعد.
    final preserveIds = <String>{};
    if (tableName == WaredInboxTables.archive) {
      preserveIds.addAll(await _waredArchivePreserveIds(scope));
    } else if (tableName == WaredInboxTables.directionBranch) {
      try {
        final localSyncedRows = await _db.readData(
          "SELECT document_id FROM $tableName "
          "WHERE (is_changed = 1 OR is_changed = '1') "
          "AND (is_distributed = 1 OR is_distributed = '1') "
          "AND server_synced_at IS NOT NULL AND server_synced_at != ''",
        );
        for (final row in localSyncedRows) {
          final id = row['document_id']?.toString().trim() ?? '';
          if (id.isNotEmpty) preserveIds.add(id);
        }
      } catch (e) {
        debugPrint('Error loading preserveIds for $tableName: $e');
      }
    } else {
      try {
        final localModifiedRows = await _db.readData(
          "SELECT document_id FROM $tableName WHERE is_changed = 1 OR is_changed = '1' OR is_distributed = 1 OR is_distributed = '1'",
        );
        for (final row in localModifiedRows) {
          final id = row['document_id']?.toString().trim() ?? '';
          if (id.isNotEmpty) preserveIds.add(id);
        }
      } catch (e) {
        debugPrint('Error loading preserveIds for $tableName: $e');
      }
    }
    if (replaceAll) {
      await _deleteTableExcept(tableName, 'document_id', preserveIds);
      await _deleteTableExcept(
        scope.relatedTable,
        'parent_document_id',
        preserveIds,
      );
      await _deleteTableExcept(
        scope.distributionsTable,
        'document_id',
        preserveIds,
      );

      // أرشيض الوارد: مع كل سيرش جدّد فولدر/جدول الملفات ثم أعد التحميل من API.
      if (tableName == WaredInboxTables.archive) {
        await DocumentFileService.instance.clearScopeFileCache(
          filesTable: scope.filesTable,
          storagePrefKey: scope.storagePrefKey,
          keepDocumentIds: preserveIds,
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
      final recentRows =
          await _db.readData('SELECT document_id FROM documents');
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

      final isPreserved = preserveIds.contains(docId);
      if (tableName == WaredInboxTables.directionBranch && isPreserved) {
        if (!isDirectionBranchDistributedFromApi(doc)) {
          // المكاتبة موزّعة أو معدّلة محلياً بينما السيرفر ما زال يرجعها بحالة قديمة — نحافظ على التوزيع المحلي
          skippedRecent++;
          continue;
        } else {
          // السيرفر سجّل التوزيع أيضاً — نحدّث بيانات المكاتبة بأمان
          await _insertWaredDocumentInto(doc, data, tableName);
          continue;
        }
      }

      if (excludeRecentIds.contains(docId) || isPreserved) {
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

  /// مكاتبات الأرشيف التي لا يجوز لمزامنة البحث أن تستبدلها.
  Future<Set<String>> _waredArchivePreserveIds(WaredInboxScope scope) async {
    final ids = <String>{};
    void take(List<Map> rows) {
      for (final row in rows) {
        final id = row['document_id']?.toString().trim() ?? '';
        if (id.isNotEmpty) ids.add(id);
      }
    }

    try {
      take(await _db.readData(
        "SELECT document_id FROM ${scope.documentsTable} "
        "WHERE is_changed = 1 OR is_changed = '1'",
      ));
    } catch (e) {
      debugPrint('[WARED-ARCHIVE] قراءة is_changed فشلت: $e');
    }
    try {
      take(await _db.readData(
        "SELECT document_id FROM ${scope.filesTable} "
        "WHERE file_type = '2' OR file_type = 2",
      ));
    } catch (e) {
      debugPrint('[WARED-ARCHIVE] قراءة file_type=2 فشلت: $e');
    }
    // مكاتبة اتفتحت للتعديل من الأرشيف: نسختها في الوارد حديثاً متعلّمة is_changed
    // أو ليها PDF متحرق لسه ما اترفعش.
    try {
      take(await _db.readData(
        "SELECT document_id FROM documents "
        "WHERE is_changed = 1 OR is_changed = '1'",
      ));
    } catch (e) {
      debugPrint('[WARED-ARCHIVE] قراءة تعديل الوارد حديثاً فشلت: $e');
    }
    try {
      take(await _db.readData(
        "SELECT document_id FROM documentFiles "
        "WHERE file_type = '2' OR file_type = 2",
      ));
    } catch (e) {
      debugPrint('[WARED-ARCHIVE] قراءة PDF الوارد حديثاً فشلت: $e');
    }
    if (ids.isNotEmpty) {
      debugPrint('[WARED-ARCHIVE] إبقاء ${ids.length} مكاتبة محلية أثناء المزامنة');
    }
    return ids;
  }

  Future<void> _deleteTableExcept(
    String table,
    String idColumn,
    Set<String> keepIds,
  ) async {
    if (keepIds.isEmpty) {
      await _db.deleteData('DELETE FROM $table');
      return;
    }
    final inList = keepIds.map((id) => "'${SyncSql.esc(id)}'").join(', ');
    await _db.deleteData(
      'DELETE FROM $table WHERE $idColumn NOT IN ($inList)',
    );
  }

  /// تعديل أرشيف محلي لسه ما اتستبدلش: علم التغيير أو PDF متحرق.
  Future<bool> _isolatedLocalEditPending(
    WaredInboxScope scope,
    String docId,
  ) async {
    final esc = SyncSql.esc(docId);
    try {
      final rows = await _db.readData(
        "SELECT is_changed FROM ${scope.documentsTable} "
        "WHERE document_id = '$esc' LIMIT 1",
      );
      if (rows.isNotEmpty) {
        final changed = rows.first['is_changed'];
        if (changed == 1 || changed == '1') return true;
      }
    } catch (_) {}
    return DocumentFileService.instance.hasPendingEditedPdf(
      docId: docId,
      filesTable: scope.filesTable,
    );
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

      // أوفلاين اتصديق ومترفعش: متتمسحش/متتoverwrite-ش قبل الرفع.
      if (await _saderPendingUpload(docId)) {
        apiDocIds.add(docId);
        continue;
      }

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
  ///
  /// الحفظ في دفعات SQLite. مسح ملفات الأرشيف وإعادة تحميلها مسؤولية المستدعي
  /// بعد ما القائمة تتقرأ، عشان الشيمر مايستناش الديسك.
  Future<MetadataSyncResult> syncSaderIsolatedInbox(
    Map<String, dynamic> data, {
    required SaderInboxScope scope,
    required bool replaceAll,
  }) async {
    final sw = Stopwatch()..start();
    final securityByCode = await _codeNameMap(
      'security',
      'security_code',
      'security_name',
    );
    final priorityByCode = await _codeNameMap(
      'priority',
      'priority_code',
      'priority_name',
    );
    final branchByCode = await _codeNameMap(
      'branches',
      'branch_code',
      'branch_name',
    );
    final subjectByCode = _subjectNamesByCode(data);
    final timelineByDoc = _timelineRowsByDoc(data['timeline']);

    final excludeRecentIds = await _documentIdSet(
      SaderInboxScope.recent.documentsTable,
    );
    final existingIds = replaceAll
        ? const <String>{}
        : await _documentIdSet(scope.documentsTable);

    final docs = (data['DOCS'] as List<dynamic>? ?? []);
    final prepared = <_IsolatedSaderDoc>[];
    final seenDocIds = <String>{};
    final officerNids = <String>{};
    var skippedRecent = 0;

    for (final raw in docs) {
      if (raw is! Map) continue;
      final doc = Map<String, dynamic>.from(raw);
      final docId = doc['DOC_ID']?.toString() ?? '';
      if (docId.isEmpty || !seenDocIds.add(docId)) continue;
      if (excludeRecentIds.contains(docId)) {
        skippedRecent++;
        continue;
      }

      final timeline = SaderTimelineUtils.activeEntries(timelineByDoc[docId]);
      final timelineSender =
          timeline.isEmpty ? '' : timeline.first['SENDER']?.toString() ?? '';
      if (timelineSender.isEmpty) {
        final senders = doc['SENDERS']?.toString().split(',') ?? const [];
        for (final part in senders) {
          final nid = part.trim();
          if (nid.isNotEmpty) officerNids.add(nid);
        }
      }

      prepared.add(_IsolatedSaderDoc(
        doc: doc,
        docId: docId,
        insertDocument: replaceAll || !existingIds.contains(docId),
        timeline: timeline,
        timelineSender: timelineSender,
      ));
    }

    final officers = await _officersByNid(officerNids);
    final apiDocIds = prepared.map((d) => d.docId).toSet();
    final ops = <({String sql, bool delete})>[
      ..._saderLookupInsertSql(data).map((sql) => (sql: sql, delete: false)),
    ];

    if (replaceAll) {
      ops.add((sql: 'DELETE FROM ${scope.documentsTable}', delete: true));
      ops.add((sql: 'DELETE FROM ${scope.relatedTable}', delete: true));
      ops.add((sql: 'DELETE FROM ${scope.timelineTable}', delete: true));
    } else {
      for (final docId in apiDocIds) {
        final id = SyncSql.esc(docId);
        ops.add((
          sql:
              "DELETE FROM ${scope.relatedTable} WHERE parent_document_id = '$id'",
          delete: true,
        ));
        ops.add((
          sql: "DELETE FROM ${scope.timelineTable} WHERE document_id = '$id'",
          delete: true,
        ));
      }
    }

    final newDocs = <SyncedDocumentInfo>[];
    final queuedBranches = <String>{};
    final importedAt = DateTime.now().toIso8601String();
    for (final row in prepared) {
      if (!row.insertDocument) continue;
      final doc = row.doc;
      final fromDepRaw = doc['FROM_DEP_CODE']?.toString() ?? '';
      if (fromDepRaw.isNotEmpty && queuedBranches.add(fromDepRaw)) {
        final branchName =
            branchByCode[fromDepRaw] ?? _branchName(fromDepRaw, data);
        if (branchName != fromDepRaw) {
          ops.add((
            sql: "INSERT OR IGNORE INTO branches "
                "(branch_code, branch_head_nid, branch_name, is_main_branch) "
                "VALUES ('${SyncSql.esc(fromDepRaw)}', '', '${SyncSql.esc(branchName)}', 0)",
            delete: false,
          ));
        }
      }

      final secCode = SyncSql.arcCode(doc['SEC_CODE']);
      final priCode = SyncSql.arcCode(doc['PRIORITY_CODE']);
      final senders = _saderSenderFields(
        timelineSender: row.timelineSender,
        doc: doc,
        officers: officers,
      );
      final confirmed = SyncSql.arcCode(
        doc['CONFIRMED_FLAG'] ?? doc['MGR_CONFIRMAITON'],
      );
      ops.add((
        sql: """
          INSERT OR IGNORE INTO ${scope.documentsTable} (
            document_id, document_number, document_title, document_subject,
            document_date, document_time, from_dep_code, to_dep_code,
            security_code, priority_code, imported_date,
            sender, sender_rank, last_sender, last_sender_rank, is_confirmed
          ) VALUES (
            '${SyncSql.esc(row.docId)}', '${SyncSql.esc(doc['DOC_NUMBER'] ?? 'غير مسجل')}',
            '${SyncSql.esc(doc['DOC_TITLE'])}', '${SyncSql.esc(_saderSubjectFast(doc, subjectByCode))}',
            '${SyncSql.escTrim(doc['DOC_DATE'])}', '${SyncSql.escTrim(doc['DOC_TIME'])}',
            '${SyncSql.esc(fromDepRaw)}', '${SyncSql.esc(_saderToDepDisplay(doc, data))}',
            '${SyncSql.esc(securityByCode['$secCode'] ?? '$secCode')}',
            '${SyncSql.esc(priorityByCode['$priCode'] ?? '$priCode')}',
            '$importedAt',
            '${SyncSql.esc(senders.name)}', '${SyncSql.esc(senders.rank)}',
            '${SyncSql.esc(senders.lastName)}', '${SyncSql.esc(senders.lastRank)}',
            $confirmed
          )
        """,
        delete: false,
      ));
      newDocs.add(SyncedDocumentInfo(
        documentId: row.docId,
        title: doc['DOC_TITLE']?.toString() ?? row.docId,
      ));
    }

    final relatedStats = _queueRelatedInserts(
      ops: ops,
      data: data,
      apiDocIds: apiDocIds,
      relatedTable: scope.relatedTable,
    );
    for (final row in prepared) {
      for (final entry in row.timeline) {
        ops.add((
          sql: "INSERT INTO ${scope.timelineTable} "
              "(document_id, sender, sender_date, sender_time, "
              "receiver, receiver_date, receiver_time) VALUES "
              "('${SyncSql.esc(row.docId)}', '${SyncSql.esc(entry['SENDER'])}', "
              "'${SyncSql.esc(entry['SEND_DATE'])}', '${SyncSql.esc(entry['SEND_TIME'])}', "
              "'${SyncSql.esc(entry['RECEIVER'])}', '${SyncSql.esc(entry['RECIEVE_DATE'])}', "
              "'${SyncSql.esc(entry['RECIEVE_TIME'])}')",
          delete: false,
        ));
      }
    }

    await _commitSqlChunks(ops);
    SyncResponseLogger.logRelatedSyncResult(
      inbox: 'SADER',
      inApiResponse: relatedStats.inResponse,
      inserted: relatedStats.inserted,
      skippedUnknownParent: relatedStats.skippedUnknownParent,
      skippedEmptyParent: relatedStats.skippedEmptyParent,
    );
    debugPrint(
      '[SADER-ISOLATED] table=${scope.documentsTable} replaceAll=$replaceAll '
      'api=${docs.length} stored=${newDocs.length} '
      'skippedRecent=$skippedRecent ops=${ops.length} '
      '${sw.elapsedMilliseconds}ms',
    );

    return MetadataSyncResult(newDocuments: newDocs, totalFromApi: docs.length);
  }

  Future<Map<String, String>> _codeNameMap(
    String table,
    String codeColumn,
    String nameColumn,
  ) async {
    final rows = await _db.readData(
      'SELECT $codeColumn, $nameColumn FROM $table',
    );
    final map = <String, String>{};
    for (final row in rows) {
      final code = row[codeColumn]?.toString() ?? '';
      final name = row[nameColumn];
      if (code.isEmpty || name == null) continue;
      map[code] = name.toString();
    }
    return map;
  }

  Future<Set<String>> _documentIdSet(String table) async {
    final rows = await _db.readData('SELECT document_id FROM $table');
    final ids = <String>{};
    for (final row in rows) {
      final id = row['document_id']?.toString().trim() ?? '';
      if (id.isNotEmpty) ids.add(id);
    }
    return ids;
  }

  Map<String, String> _subjectNamesByCode(Map<String, dynamic> data) {
    final map = <String, String>{};
    for (final raw in (data['SUBS'] as List<dynamic>? ?? [])) {
      if (raw is! Map) continue;
      final s = Map<String, dynamic>.from(raw);
      final code = SyncSql.subjectCodeFromMap(s);
      if (code == null) continue;
      final name = s['ARC_FILE_NAME']?.toString().trim() ?? '';
      if (name.isEmpty) continue;
      map.putIfAbsent(code, () => name);
    }
    return map;
  }

  String _saderSubjectFast(
    Map<String, dynamic> doc,
    Map<String, String> subjectByCode,
  ) {
    final inline = doc['ARC_FILE_NAME']?.toString().trim();
    if (inline != null && inline.isNotEmpty) return inline;
    final arc = SyncSql.subjectCodeFromMap(doc);
    if (arc == null) return 'غير مسجل';
    return subjectByCode[arc] ?? 'غير مسجل';
  }

  Map<String, List<Map<String, dynamic>>> _timelineRowsByDoc(dynamic raw) {
    final grouped = <String, List<Map<String, dynamic>>>{};
    if (raw is! List) return grouped;
    for (final item in raw) {
      if (item is! Map) continue;
      final row = Map<String, dynamic>.from(item);
      final id = row['DOC_ID']?.toString() ?? '';
      if (id.isEmpty) continue;
      (grouped[id] ??= []).add(row);
    }
    return grouped;
  }

  Future<Map<String, ({String name, String rank})>> _officersByNid(
    Set<String> nids,
  ) async {
    final map = <String, ({String name, String rank})>{};
    if (nids.isEmpty) return map;
    final list = nids.toList();
    const chunk = 400;
    for (var i = 0; i < list.length; i += chunk) {
      final end = i + chunk > list.length ? list.length : i + chunk;
      final inList =
          list.sublist(i, end).map((id) => "'${SyncSql.esc(id)}'").join(',');
      final rows = await _db.readData(
        'SELECT officer_nid, officer_name, rank_name FROM officers '
        'WHERE officer_nid IN ($inList)',
      );
      for (final row in rows) {
        final nid = row['officer_nid']?.toString().trim() ?? '';
        if (nid.isEmpty) continue;
        map[nid] = (
          name: row['officer_name']?.toString() ?? nid,
          rank: row['rank_name']?.toString() ?? '',
        );
      }
    }
    return map;
  }

  ({String name, String rank, String lastName, String lastRank})
      _saderSenderFields({
    required String timelineSender,
    required Map<String, dynamic> doc,
    required Map<String, ({String name, String rank})> officers,
  }) {
    if (timelineSender.isNotEmpty) {
      return (
        name: timelineSender,
        rank: '',
        lastName: timelineSender,
        lastRank: '',
      );
    }
    final senders = doc['SENDERS']?.toString().split(',') ?? const <String>[];
    if (senders.isEmpty) {
      return (name: '', rank: '', lastName: '', lastRank: '');
    }
    final first = senders.first.trim();
    final last = senders.last.trim();
    final firstOff = officers[first];
    final senderName = firstOff?.name ?? first;
    final senderRank = firstOff?.rank ?? '';
    if (last == first) {
      return (
        name: senderName,
        rank: senderRank,
        lastName: senderName,
        lastRank: senderRank,
      );
    }
    final lastOff = officers[last];
    return (
      name: senderName,
      rank: senderRank,
      lastName: lastOff?.name ?? last,
      lastRank: lastOff?.rank ?? '',
    );
  }

  ({
    int inResponse,
    int inserted,
    int skippedUnknownParent,
    int skippedEmptyParent,
  }) _queueRelatedInserts({
    required List<({String sql, bool delete})> ops,
    required Map<String, dynamic> data,
    required Set<String> apiDocIds,
    required String relatedTable,
  }) {
    final related = data['RELATEDDOCS'] as List<dynamic>? ?? [];
    var inserted = 0;
    var skippedEmptyParent = 0;
    var skippedUnknownParent = 0;
    for (final raw in related) {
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
      inserted++;
      ops.add((
        sql: "INSERT OR IGNORE INTO $relatedTable "
            "(document_id, document_number, document_title, parent_document_id, parent_document_number, document_date) "
            "VALUES ('${SyncSql.esc(doc['DOC_ID'])}', '${SyncSql.esc(doc['DOCNUM'])}', "
            "'${SyncSql.esc(doc['DOC_TITLE'])}', '${SyncSql.esc(doc['PARENT_DOC_ID'])}', "
            "'${SyncSql.esc(doc['PARENTDOCNUM'])}', '${SyncSql.esc(doc['DOC_DATE'])}')",
        delete: false,
      ));
    }
    return (
      inResponse: related.length,
      inserted: inserted,
      skippedUnknownParent: skippedUnknownParent,
      skippedEmptyParent: skippedEmptyParent,
    );
  }

  Future<void> _commitSqlChunks(List<({String sql, bool delete})> ops) async {
    const maxBytes = 256 * 1024;
    var start = 0;
    while (start < ops.length) {
      var bytes = 0;
      var end = start;
      while (end < ops.length &&
          (end == start || bytes + ops[end].sql.length < maxBytes)) {
        bytes += ops[end].sql.length;
        end++;
      }
      final slice = ops.sublist(start, end);
      await _db.runBatch((batch) {
        for (final op in slice) {
          if (op.delete) {
            batch.rawDelete(op.sql);
          } else {
            batch.rawInsert(op.sql);
          }
        }
      });
      start = end;
    }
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
      final lastTo =
          int.tryParse(last.first['imported_to']?.toString() ?? '') ?? 0;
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

  List<String> _saderLookupInsertSql(Map<String, dynamic> data) {
    final sql = <String>[];
    for (final raw in (data['SUBS'] as List<dynamic>? ?? [])) {
      if (raw is! Map) continue;
      final s = Map<String, dynamic>.from(raw);
      final code = SyncSql.subjectCodeFromMap(s);
      if (code == null) continue;
      final name = SyncSql.esc(s['ARC_FILE_NAME']);
      if (name.isEmpty) continue;
      sql.add(
        "INSERT OR IGNORE INTO subjects (subject_code, subject_name) VALUES ('${SyncSql.esc(code)}', '$name')",
      );
    }
    for (final raw in (data['UNITS'] as List<dynamic>? ?? [])) {
      if (raw is! Map) continue;
      final u = Map<String, dynamic>.from(raw);
      sql.add(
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
      sql.add(
        "INSERT OR IGNORE INTO branches (branch_code, branch_head_nid, branch_name, is_main_branch) "
        "VALUES ('${SyncSql.esc(code)}', '${SyncSql.esc(b['CIV_ID_CARD_NO'] ?? '')}', "
        "'${SyncSql.esc(name)}', '${b['IS_MAIN_BRANCH'] ?? 0}')",
      );
    }
    return sql;
  }

  Future<void> _syncSaderLookups(Map<String, dynamic> data) async {
    for (final sql in _saderLookupInsertSql(data)) {
      await _db.insertData(sql);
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

  /// في «وارد اتجاه/الفرع» (`etgahfaraa`)، قيمة `STATUS_CODE == 2` تعني «تم التوزيع»
  /// بينما `STATUS_CODE == 1` تعني «وارد جديد».
  static bool isDirectionBranchDistributedFromApi(Map<String, dynamic> doc) {
    final raw = doc['STATUS_CODE'] ?? doc['status_code'];
    if (raw == null) return false;
    if (raw is num) return raw.toInt() == 2;
    final text = raw.toString().trim();
    final parsed = double.tryParse(text);
    if (parsed != null) return parsed.toInt() == 2;
    return text == '2';
  }

  String _waredDocStatus(Map<String, dynamic> doc) {
    final raw = doc['DOC_STATUS'] ??
        doc['doc_status'] ??
        doc['STATUS_CODE'] ??
        doc['status_code'];
    final text = raw?.toString().trim() ?? '';
    if (text.isEmpty || text.toLowerCase() == 'null') return '';
    return text;
  }

  /// تاريخ إنشاء/ورود المكاتبة الأصلي (DOC_DATE)
  String _extractOriginalDocDate(Map<String, dynamic> doc) {
    final raw = (doc['DOC_DATE'] ?? doc['doc_date'])?.toString().trim();
    if (raw == null || raw.isEmpty || raw == 'null') return '';
    var clean = raw;
    final spaceIdx = clean.indexOf(' ');
    if (spaceIdx > 0) {
      clean = clean.substring(0, spaceIdx);
    }
    return clean.replaceAll('-', '/');
  }

  /// توقيت إنشاء/ورود المكاتبة الأصلي (DOC_TIME)
  String _extractOriginalDocTime(Map<String, dynamic> doc) {
    final raw = (doc['DOC_TIME'] ?? doc['doc_time'])?.toString().trim();
    if (raw == null || raw.isEmpty || raw == 'null') return '';
    var clean = raw;
    if (clean.contains(' ')) {
      final parts = clean.split(' ');
      if (parts.length > 1 && parts[1].trim().isNotEmpty) {
        clean = parts[1].trim();
      }
    }
    return clean;
  }

  /// تاريخ التوزيع (tawze3date)
  String _extractTawze3Date(Map<String, dynamic> doc) {
    final raw = (doc['tawze3date'] ??
            doc['TAWZE3DATE'] ??
            doc['tawze3_date'] ??
            doc['TAWZE3_DATE'])
        ?.toString()
        .trim();
    if (raw == null || raw.isEmpty || raw == 'null') return '';
    var clean = raw;
    final spaceIdx = clean.indexOf(' ');
    if (spaceIdx > 0) {
      clean = clean.substring(0, spaceIdx);
    }
    return clean.replaceAll('-', '/');
  }

  /// توقيت التوزيع (tawze3time)
  String _extractTawze3Time(Map<String, dynamic> doc) {
    final tawze3Time = (doc['tawze3time'] ??
            doc['TAWZE3TIME'] ??
            doc['tawze3_time'] ??
            doc['TAWZE3_TIME'])
        ?.toString()
        .trim();
    if (tawze3Time != null && tawze3Time.isNotEmpty && tawze3Time != 'null') {
      var timeStr = tawze3Time;
      if (timeStr.contains(' ')) {
        final parts = timeStr.split(' ');
        if (parts.length > 1 && parts[1].trim().isNotEmpty) {
          timeStr = parts[1].trim();
        }
      }
      return timeStr;
    }

    final rawDate = (doc['tawze3date'] ?? doc['TAWZE3DATE'])?.toString().trim();
    if (rawDate != null && rawDate.contains(' ')) {
      final parts = rawDate.split(' ');
      if (parts.length > 1 && parts[1].trim().isNotEmpty) {
        return parts[1].trim();
      }
    }

    return '';
  }

  /// تاريخ الوارد (يُفضّل تاريخ التوزيع tawze3date إن وجد، وإلا تاريخ المكاتبة DOC_DATE)
  String _waredDocDate(Map<String, dynamic> doc) {
    final tDate = _extractTawze3Date(doc);
    if (tDate.isNotEmpty) return tDate;
    final orig = _extractOriginalDocDate(doc);
    if (orig.isNotEmpty) return orig;
    return (doc['DOC_DATE'] ?? '').toString().trim();
  }

  String _waredDocTime(Map<String, dynamic> doc) {
    final tTime = _extractTawze3Time(doc);
    if (tTime.isNotEmpty) return tTime;
    final orig = _extractOriginalDocTime(doc);
    if (orig.isNotEmpty) return orig;
    return '';
  }

  Future<bool> _upsertWaredDocument(
    Map<String, dynamic> doc,
    Map<String, dynamic> data,
  ) async {
    final docId = doc['DOC_ID']?.toString() ?? '';
    if (docId.isEmpty) return false;

    if (await _docExists('documents', docId)) {
      if (await _waredLocalEditPending(docId)) {
        debugPrint(
          '[WARED-MIRROR] $docId تعديل محلي معلّق — تخطي تحديث الصف',
        );
        return false;
      }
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
    final docDate = _waredDocDate(doc);
    final docTime = _waredDocTime(doc);
    final origDocDate = _extractOriginalDocDate(doc).isNotEmpty
        ? _extractOriginalDocDate(doc)
        : docDate;
    final origDocTime = _extractOriginalDocTime(doc).isNotEmpty
        ? _extractOriginalDocTime(doc)
        : docTime;
    final tawze3Date = _extractTawze3Date(doc);
    final tawze3Time = _extractTawze3Time(doc);
    var isDistributed = 0;
    var hasConfirmedServerSync = false;
    var isChanged = 0;
    String? serverSyncedAt = ts;
    try {
      final existing = await _db.readData(
        "SELECT is_changed, is_distributed, server_synced_at FROM $tableName WHERE document_id = '$docId' LIMIT 1",
      );
      if (existing.isNotEmpty) {
        final rawChanged = existing.first['is_changed'];
        final syncedVal = existing.first['server_synced_at']?.toString().trim() ?? '';
        if ((rawChanged == 1 || rawChanged == '1') &&
            syncedVal.isNotEmpty &&
            syncedVal.toLowerCase() != 'null') {
          hasConfirmedServerSync = true;
          isChanged = 1;
          serverSyncedAt = syncedVal;
        } else if (tableName != WaredInboxTables.directionBranch &&
            (rawChanged == 1 || rawChanged == '1')) {
          isChanged = 1;
          serverSyncedAt = existing.first['server_synced_at']?.toString();
        }
      }
    } catch (_) {}

    if (tableName == WaredInboxTables.directionBranch) {
      if (isDirectionBranchDistributedFromApi(doc) || hasConfirmedServerSync) {
        isDistributed = 1;
      }
    }

    await _db.insertData("""
      INSERT OR REPLACE INTO $tableName (
        document_id, document_number, document_title, document_subject,
        document_date, document_time, doc_date, doc_time, tawze3_date, tawze3_time,
        from_dep_code, to_dep_code, from_dist_dep_code,
        security_code, priority_code, imported_date, manager_notes, deputy_notes,
        manager_flag, deputy_flag, from_manager_flag, from_deputy_flag, doc_in_no,
        is_changed, server_synced_at, is_distributed, source_from_dep_code,
        bool_handwrite, doc_status, last_modified
      ) VALUES (
        '$docId', '${SyncSql.esc(doc['DOC_NUMBER'] ?? 'غير مسجل')}', '${SyncSql.esc(doc['DOC_TITLE'])}',
        '$subjectName', '${SyncSql.esc(docDate)}', '${SyncSql.esc(docTime)}',
        '${SyncSql.esc(origDocDate)}', '${SyncSql.esc(origDocTime)}',
        '${SyncSql.esc(tawze3Date)}', '${SyncSql.esc(tawze3Time)}',
        '$fromDep', '$toDep', '$fromDist', '$security', '$priority', '$importDate',
        '${SyncSql.esc(doc['MANAGER_NOTES'])}', '${SyncSql.esc(doc['DEPUTY_NOTES'])}',
        '${SyncSql.esc(doc['MGRFLAG'])}', '${SyncSql.esc(doc['DEBUTYFLAG'])}',
        '${SyncSql.esc(doc['FROMMGRFLAG'])}', '${SyncSql.esc(doc['FROMDEPUTYFLAG'])}',
        '${SyncSql.esc(doc['DOC_IN_NO'])}', $isChanged, '${SyncSql.esc(serverSyncedAt ?? '')}', $isDistributed,
        '${SyncSql.esc(doc['FROM_DEP_CODE'])}', $boolHandwrite,
        '${SyncSql.esc(_waredDocStatus(doc))}', '${SyncSql.esc(docDate)}'
      )
    """);
  }

  /// حفظ توزيع أو تأشيرة لسه ما اترفعش: العلم 1 وموعد الرفع فاضي.
  Future<bool> _waredLocalEditPending(String docId) async {
    final rows = await _db.readData(
      "SELECT is_changed, server_synced_at FROM documents "
      "WHERE document_id = '${SyncSql.esc(docId)}' LIMIT 1",
    );
    if (rows.isEmpty) return false;
    final changed = rows.first['is_changed'];
    final pending = changed == 1 || changed == '1';
    final synced = rows.first['server_synced_at']?.toString().trim() ?? '';
    return pending && synced.isEmpty;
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
    final docDate = _waredDocDate(doc);
    final docTime = _waredDocTime(doc);
    final origDocDate = _extractOriginalDocDate(doc).isNotEmpty
        ? _extractOriginalDocDate(doc)
        : docDate;
    final origDocTime = _extractOriginalDocTime(doc).isNotEmpty
        ? _extractOriginalDocTime(doc)
        : docTime;
    final tawze3Date = _extractTawze3Date(doc);
    final tawze3Time = _extractTawze3Time(doc);

    await _db.updateData("""
      UPDATE documents SET
        document_number = '${SyncSql.esc(doc['DOC_NUMBER'] ?? 'غير مسجل')}',
        document_title = '${SyncSql.esc(doc['DOC_TITLE'])}',
        document_subject = '$subjectName',
        document_date = '${SyncSql.esc(docDate)}',
        document_time = '${SyncSql.esc(docTime)}',
        doc_date = '${SyncSql.esc(origDocDate)}',
        doc_time = '${SyncSql.esc(origDocTime)}',
        tawze3_date = '${SyncSql.esc(tawze3Date)}',
        tawze3_time = '${SyncSql.esc(tawze3Time)}',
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
        doc_status = '${SyncSql.esc(_waredDocStatus(doc))}',
        last_modified = '${SyncSql.esc(docDate)}',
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
    final docDate = _waredDocDate(doc);
    final docTime = _waredDocTime(doc);
    final origDocDate = _extractOriginalDocDate(doc).isNotEmpty
        ? _extractOriginalDocDate(doc)
        : docDate;
    final origDocTime = _extractOriginalDocTime(doc).isNotEmpty
        ? _extractOriginalDocTime(doc)
        : docTime;
    final tawze3Date = _extractTawze3Date(doc);
    final tawze3Time = _extractTawze3Time(doc);

    await _db.insertData("""
      INSERT OR IGNORE INTO documents (
        document_id, document_number, document_title, document_subject,
        document_date, document_time, doc_date, doc_time, tawze3_date, tawze3_time,
        from_dep_code, to_dep_code, from_dist_dep_code,
        security_code, priority_code, imported_date, manager_notes, deputy_notes,
        manager_flag, deputy_flag, from_manager_flag, from_deputy_flag, doc_in_no,
        source_from_dep_code, doc_status, last_modified
      ) VALUES (
        '$docId', '${SyncSql.esc(doc['DOC_NUMBER'] ?? 'غير مسجل')}', '${SyncSql.esc(doc['DOC_TITLE'])}',
        '$subjectName', '${SyncSql.esc(docDate)}', '${SyncSql.esc(docTime)}',
        '${SyncSql.esc(origDocDate)}', '${SyncSql.esc(origDocTime)}',
        '${SyncSql.esc(tawze3Date)}', '${SyncSql.esc(tawze3Time)}',
        '$fromDep', '$toDep', '$fromDist', '$security', '$priority', '$importDate',
        '${SyncSql.esc(doc['MANAGER_NOTES'])}', '${SyncSql.esc(doc['DEPUTY_NOTES'])}',
        '${SyncSql.esc(doc['MGRFLAG'])}', '${SyncSql.esc(doc['DEBUTYFLAG'])}',
        '${SyncSql.esc(doc['FROMMGRFLAG'])}', '${SyncSql.esc(doc['FROMDEPUTYFLAG'])}',
        '${SyncSql.esc(doc['DOC_IN_NO'])}',
        '${SyncSql.esc(doc['FROM_DEP_CODE'])}',
        '${SyncSql.esc(_waredDocStatus(doc))}',
        '${SyncSql.esc(docDate)}'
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
    final rawList = data['DISTRIBUTIONSDOCS'];
    if (rawList is! List || rawList.isEmpty) {
      debugPrint(
        '[WARED-ISOLATED] لا توجد توزيعات في استجابة السيرفر لـ ${scope.syncContextLabel} — الإبقاء على التوزيعات المحلية',
      );
      return;
    }

    final docsWithIncoming = <String>{};
    for (final raw in rawList) {
      if (raw is Map && raw['DOC_ID'] != null) {
        final id = raw['DOC_ID'].toString().trim();
        if (id.isNotEmpty && apiDocIds.contains(id)) {
          docsWithIncoming.add(id);
        }
      }
    }

    final locallyChangedDocIds = <String>{};
    if (!scope.isReadOnly) {
      for (final docId in apiDocIds) {
        if (!docsWithIncoming.contains(docId)) continue;
        if (DocumentInboxPurge.isActive(docId)) {
          locallyChangedDocIds.add(docId);
          continue;
        }
        final localRows = await _db.readData(
          "SELECT is_changed, server_synced_at FROM ${scope.documentsTable} "
          "WHERE document_id = '${SyncSql.esc(docId)}' LIMIT 1",
        );
        final changed =
            localRows.isNotEmpty ? localRows.first['is_changed'] : 0;
        final syncedVal = localRows.isNotEmpty
            ? (localRows.first['server_synced_at']?.toString().trim() ?? '')
            : '';
        final isPendingOrSynced = (changed == 1 || changed == '1') &&
            (scope.documentsTable != WaredInboxTables.directionBranch ||
                (syncedVal.isNotEmpty && syncedVal.toLowerCase() != 'null'));
        if (isPendingOrSynced) {
          locallyChangedDocIds.add(docId);
          continue;
        }
        await _db.deleteData(
          "DELETE FROM ${scope.distributionsTable} WHERE document_id = '${SyncSql.esc(docId)}'",
        );
        if (scope.documentsTable != WaredInboxTables.directionBranch) {
          await _db.updateData(
            "UPDATE ${scope.documentsTable} SET is_distributed = 0 "
            "WHERE document_id = '${SyncSql.esc(docId)}'",
          );
        }
      }
    } else {
      for (final docId in apiDocIds) {
        if (!docsWithIncoming.contains(docId)) continue;
        if (await _isolatedLocalEditPending(scope, docId)) {
          locallyChangedDocIds.add(docId);
          continue;
        }
        await _db.deleteData(
          "DELETE FROM ${scope.distributionsTable} WHERE document_id = '${SyncSql.esc(docId)}'",
        );
      }
    }

    final keyPresent = true;
    final rows = rawList;
    final responseKeys = data.keys.map((key) => key.toString()).join(', ');
    final forDoc = <String, int>{};
    final insertedForDoc = <String, int>{};

    for (final raw in rows) {
      if (raw is! Map) continue;
      final doc = Map<String, dynamic>.from(raw);
      final docId = doc['DOC_ID']?.toString() ?? '';
      if (docId.isEmpty) continue;
      forDoc[docId] = (forDoc[docId] ?? 0) + 1;
      if (!apiDocIds.contains(docId)) continue;
      if (locallyChangedDocIds.contains(docId)) continue;

      final flags = await _waredDistributionOriginFlagsForTable(
        docId,
        scope.documentsTable,
      );
      final docDate =
          doc['PLANNED_FINISH_DATE']?.toString().split('T').first ?? '';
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
      insertedForDoc[docId] = (insertedForDoc[docId] ?? 0) + 1;

      if (scope.isReadOnly) {
        await _db.updateData(
          "UPDATE ${scope.documentsTable} SET is_distributed = 1 "
          "WHERE document_id = '${SyncSql.esc(docId)}'",
        );
      }
    }

    final insertedTotal =
        insertedForDoc.values.fold<int>(0, (sum, n) => sum + n);
    for (final docId in apiDocIds) {
      WaredDistributionArrival.remember(
        documentsTable: scope.documentsTable,
        documentId: docId,
        arrival: WaredDistributionArrival(
          keyPresent: keyPresent,
          responseTotal: rows.length,
          forThisDoc: forDoc[docId] ?? 0,
          inserted: insertedForDoc[docId] ?? 0,
          responseKeys: responseKeys,
        ),
      );
    }
    print(
      '[DIST-SYNC] جدول=${scope.documentsTable} '
      'DISTRIBUTIONSDOCS موجود=$keyPresent عدد=${rows.length} '
      'اتحفظ=$insertedTotal مفاتيح=[$responseKeys]',
    );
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
    final rawList = data['DISTRIBUTIONSDOCS'];
    if (rawList is! List || rawList.isEmpty) {
      debugPrint(
        '[WARED-MIRROR] لا توجد توزيعات في استجابة السيرفر — الإبقاء على التوزيعات المحلية',
      );
      return;
    }

    final docsWithIncoming = <String>{};
    for (final raw in rawList) {
      if (raw is Map && raw['DOC_ID'] != null) {
        final id = raw['DOC_ID'].toString().trim();
        if (id.isNotEmpty && apiDocIds.contains(id)) {
          docsWithIncoming.add(id);
        }
      }
    }

    final locallyChangedDocIds = <String>{};
    for (final docId in apiDocIds) {
      if (!docsWithIncoming.contains(docId)) continue;
      if (DocumentInboxPurge.isActive(docId)) {
        debugPrint(
          '[WARED-MIRROR] $docId مفتوحة حالياً أمام المستخدم — الحفاظ على التوزيعات الحالية',
        );
        locallyChangedDocIds.add(docId);
        continue;
      }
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
    for (final raw in rawList) {
      if (raw is! Map) continue;
      final doc = Map<String, dynamic>.from(raw);
      final docId = doc['DOC_ID']?.toString() ?? '';
      if (docId.isEmpty || !apiDocIds.contains(docId)) continue;
      if (locallyChangedDocIds.contains(docId)) continue;

      final flags = await _waredDistributionOriginFlags(docId);
      final docDate =
          doc['PLANNED_FINISH_DATE']?.toString().split('T').first ?? '';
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

  Future<bool> _saderPendingUpload(String docId) async {
    final rows = await _db.readData(
      "SELECT is_changed, server_synced_at FROM documentsSader "
      "WHERE document_id = '${SyncSql.esc(docId)}' LIMIT 1",
    );
    if (rows.isEmpty) return false;
    final changed = rows.first['is_changed'];
    final isChanged = changed is int
        ? changed == 1
        : int.tryParse(changed?.toString() ?? '') == 1;
    if (!isChanged) return false;
    final synced = rows.first['server_synced_at']?.toString().trim() ?? '';
    return synced.isEmpty;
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

    final confirmed =
        SyncSql.arcCode(doc['CONFIRMED_FLAG'] ?? doc['MGR_CONFIRMAITON']);
    final ts = _syncTimestamp();

    await _db.updateData("""
      UPDATE documentsSader SET
        document_number = '${SyncSql.esc(doc['DOC_NUMBER'] ?? 'غير مسجل')}',
        document_title = '${SyncSql.esc(doc['DOC_TITLE'])}',
        document_subject = '$subjectName',
        document_date = '${SyncSql.escTrim(doc['DOC_DATE'])}',
        document_time = '${SyncSql.escTrim(doc['DOC_TIME'])}',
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

    final confirmed =
        SyncSql.arcCode(doc['CONFIRMED_FLAG'] ?? doc['MGR_CONFIRMAITON']);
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
        '${SyncSql.escTrim(doc['DOC_DATE'])}', '${SyncSql.escTrim(doc['DOC_TIME'])}',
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

class _IsolatedSaderDoc {
  const _IsolatedSaderDoc({
    required this.doc,
    required this.docId,
    required this.insertDocument,
    required this.timeline,
    required this.timelineSender,
  });

  final Map<String, dynamic> doc;
  final String docId;
  final bool insertDocument;
  final List<Map<String, dynamic>> timeline;
  final String timelineSender;
}
