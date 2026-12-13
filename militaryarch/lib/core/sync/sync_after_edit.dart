import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart' hide Response;

import '../api/app_mode.dart';
import '../api/dio_helper.dart';
import '../api/real_api_mapper.dart';
import '../database/db_handler.dart';
import '../database/wared_inbox_scope.dart';
import 'server_sync_status.dart';
import 'wared_no_briefing_purge.dart';
import 'wared_recent_purge.dart';
import '../services/connection_service.dart';
import '../services/services.dart';
import '../auth/online_reauth_service.dart';
import 'sync_pdf_file_resolver.dart';

class SyncAfterEditResult {
  final bool success;
  final int? statusCode;
  final String? message;
  final dynamic responseData;

  const SyncAfterEditResult({
    required this.success,
    this.statusCode,
    this.message,
    this.responseData,
  });
}

/// POST Insertwaredafteredit أو Sendtomgr — نفس الجسم:
/// nid + doc.* + fileBase64 + boolhandwrite (form-urlencoded).
Future<SyncAfterEditResult> syncAfterEdit(
  String documentId, {
  String? syncContext,
  String documentsTable = 'documents',
  String distributionsTable = 'distributions',
  String filesTable = 'documentFiles',
  Set<String>? onlyToBranchCodes,
  Set<String>? extraToBranchCodes,
  String path = 'Insertwaredafteredit',
}) async {
  final tag = path == 'Sendtomgr' ? 'sendToManager' : 'syncAfterEdit';
  void log(String msg) => debugPrint('[$tag] $msg');

  if (documentId.trim().isEmpty) {
    log('تخطي — documentId فارغ');
    return const SyncAfterEditResult(success: false, message: 'documentId فارغ');
  }

  if (!Get.isRegistered<ConnectionService>() ||
      Get.find<ConnectionService>().currentMode.value == AppMode.offline) {
    log('تخطي — غير متصل بالإنترنت');
    return const SyncAfterEditResult(success: false, message: 'غير متصل');
  }

  try {
    final nid = await readWaredCommanderNid();
    if (nid.isEmpty) {
      log('فشل — الرقم القومي للقائد غير متوفر');
      return const SyncAfterEditResult(
        success: false,
        message: 'الرقم القومي للقائد غير متوفر',
      );
    }

    final doc = await _buildDocPayload(
      documentId,
      nid,
      documentsTable: documentsTable,
      distributionsTable: distributionsTable,
      onlyToBranchCodes: onlyToBranchCodes,
      extraToBranchCodes: extraToBranchCodes,
    );
    if (doc == null) {
      log('فشل — تعذر بناء بيانات المكاتبة من SQLite');
      return const SyncAfterEditResult(
        success: false,
        message: 'تعذر بناء بيانات المكاتبة',
      );
    }

    final outboundDists = doc['distributions'];
    if (outboundDists is! List || outboundDists.isEmpty) {
      log('تخطي الإرسال — لا توجد توزيعات (distributions=0)');
      return const SyncAfterEditResult(
        success: false,
        message: 'لا توجد توزيعات للإرسال',
      );
    }

    final pdfPick = await pickPdfBase64ForSync(
      documentId: documentId,
      filesTable: filesTable,
      logTag: 'syncAfterEdit',
      syncContext: syncContext,
    );
    if (!pdfPick.hasFile) {
      log('فشل — ملف PDF غير متوفر');
      return const SyncAfterEditResult(
        success: false,
        message: 'ملف PDF غير متوفر',
      );
    }

    final fileBase64 = pdfPick.base64!;
    final formBody = docToFormUrlEncoded(doc);
    formBody['nid'] = nid;
    formBody['fileBase64'] = fileBase64;
    formBody['boolhandwrite'] =
        _asInt(doc['bool_handwrite'], 0) == 1 ? '1' : '0';

    log('──── REQUEST ────');
    log('POST $path');
    log('Content-Type: application/x-www-form-urlencoded');
    log('boolhandwrite=${formBody['boolhandwrite']}');
    log('توزيعات مُرسلة: ${(doc['distributions'] as List).length}');
    for (final d in (doc['distributions'] as List)) {
      final m = Map<String, dynamic>.from(d as Map);
      log(
        '  • TO_DEP=${m['TO_DEP_CODE']} person=${m['PERSON_CODE_OPTIONAL']} '
        'main=${m['MAIN_FLAG']} finish=${m['PLANNED_FINISH_DATE']} ${m['PLANNED_FINISH_TIME']}',
      );
    }
    log('form fields (${formBody.length}): ${formBody.keys.toList()}');
    log(
      'ملف مُرسل: ${pdfPick.isEdited ? "معدّل" : "أصلي"} '
      '(file_type=${pdfPick.pickedFileType}) | '
      'size=${pdfPick.pickedSizeBytes} bytes | '
      'base64 length=${fileBase64.length}',
    );
    log('مسار الملف: ${pdfPick.pickedPath}');

    Response<dynamic> res;
    try {
      res = await DioHelper.post(
        path,
        data: formBody,
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          listFormat: ListFormat.multiCompatible,
        ),
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        log('رمز الجلسة منتهي أو غير صالح (401) — محاولة تجديد التوكن صامتاً وإعادة المحاولة...');
        final renewed =
            await OnlineReauthService.ensureValidOnlineToken(force: true);
        if (renewed) {
          res = await DioHelper.post(
            path,
            data: formBody,
            options: Options(
              contentType: Headers.formUrlEncodedContentType,
              listFormat: ListFormat.multiCompatible,
            ),
          );
        } else {
          rethrow;
        }
      } else {
        rethrow;
      }
    }

    _logResponse(res, tag: tag);

    final httpOk = res.statusCode != null &&
        res.statusCode! >= 200 &&
        res.statusCode! < 300;
    final bodyOk = apiBodySucceeded(res.data);
    final ok = httpOk && bodyOk;

    if (!ok) {
      final detail = apiBodyFailureMessage(res.data);
      log(
        'فشل الأعمال — HTTP=${res.statusCode} bodyOk=$bodyOk'
        '${detail != null ? " detail=$detail" : ""}',
      );
      return SyncAfterEditResult(
        success: false,
        statusCode: res.statusCode,
        message: detail ?? 'خطأ من السيرفر (${res.statusCode})',
        responseData: res.data,
      );
    }

    final noBriefingScope = WaredInboxScope.fromDocumentsTable(documentsTable);
    if (noBriefingScope?.source.isNoBriefingInbox == true) {
      // DB purge فوري؛ حذف ملفات القرص مؤجّل داخل purge (تقليل قفل العارض)
      await purgeWaredNoBriefingAfterServerSync(
        documentId,
        scope: noBriefingScope!,
      );
      log('تم حذف $documentId من ${noBriefingScope.syncContextLabel} بعد الرفع');
    } else if (documentsTable == WaredInboxScope.recent.documentsTable) {
      // السيرفر غالبًا يرجع المكاتبة في Wareddocs فورًا — لا نعتمد على الميرور.
      await purgeWaredRecentAfterServerSync(
        documentId,
        pin: path == 'Sendtomgr',
      );
      log('تم حذف $documentId من الوارد حديثًا بعد الرفع');
    } else {
      await markWaredServerSynced(
        documentId,
        documentsTable: documentsTable,
      );
    }

    return SyncAfterEditResult(
      success: true,
      statusCode: res.statusCode,
      message: path == 'Sendtomgr'
          ? 'تم إرسال المكاتبة للمدير بنجاح'
          : 'تم الإرسال للسيرفر',
      responseData: res.data,
    );
  } on DioException catch (e) {
    log('──── DIO ERROR ────');
    log('statusCode: ${e.response?.statusCode}');
    log('message: ${e.message}');
    log('error: ${e.error}');
    log('response headers: ${e.response?.headers.map}');
    log('response data: ${e.response?.data}');
    log('response data type: ${e.response?.data?.runtimeType}');

    return SyncAfterEditResult(
      success: false,
      statusCode: e.response?.statusCode,
      message: e.error?.toString() ?? e.message ?? 'فشل الإرسال',
      responseData: e.response?.data,
    );
  } catch (e, st) {
    log('──── EXCEPTION ────');
    log('$e');
    log('$st');
    return SyncAfterEditResult(success: false, message: e.toString());
  }
}

void _logResponse(Response<dynamic> res, {String tag = 'syncAfterEdit'}) {
  debugPrint('[$tag] ──── RESPONSE ────');
  debugPrint('[$tag] statusCode: ${res.statusCode}');
  debugPrint('[$tag] statusMessage: ${res.statusMessage}');
  debugPrint('[$tag] headers: ${res.headers.map}');
  debugPrint('[$tag] data: ${res.data}');
  debugPrint('[$tag] data type: ${res.data.runtimeType}');
  try {
    if (res.data is Map || res.data is List) {
      debugPrint(
        '[$tag] data json: ${jsonEncode(res.data)}',
      );
    }
  } catch (_) {}
}

/// نجاح الأعمال داخل جسم الرد — HTTP 200 لوحده مش كفاية (ASP قد يرجّع statusCode:500 جوّه).
bool apiBodySucceeded(dynamic data) {
  if (data == null) return true;
  Map<String, dynamic>? body;
  if (data is Map<String, dynamic>) {
    body = data;
  } else if (data is Map) {
    body = Map<String, dynamic>.from(data);
  } else if (data is String && data.trim().isNotEmpty) {
    try {
      final decoded = jsonDecode(data);
      if (decoded is Map) body = Map<String, dynamic>.from(decoded);
    } catch (_) {
      return true;
    }
  } else {
    return true;
  }
  if (body == null) return true;
  final status = body['statusCode'] ?? body['StatusCode'] ?? body['status'];
  if (status == null) return true;
  if (status is num) return status == 200 || status == 0;
  final text = status.toString();
  return text == '200' || text == '0' || text.toLowerCase() == 'success';
}

String? apiBodyFailureMessage(dynamic data) {
  if (data is! Map) return null;
  final body = Map<String, dynamic>.from(data);
  final message = (body['message'] ?? body['Message'])?.toString().trim();
  final nested = body['data'];
  String? exception;
  if (nested is Map) {
    exception = nested['exception']?.toString().trim();
  }
  if (message != null && message.isNotEmpty && exception != null && exception.isNotEmpty) {
    return '$message — $exception';
  }
  if (exception != null && exception.isNotEmpty) return exception;
  if (message != null && message.isNotEmpty) return message;
  final status = body['statusCode'] ?? body['StatusCode'];
  if (status != null) return 'خطأ من السيرفر (statusCode=$status)';
  return null;
}

/// نفس `doc` الذي يُبنى لـ Insertwaredafteredit.
Future<Map<String, dynamic>?> buildWaredOutboundDocPayload(
  String documentId,
  String commanderNid, {
  String documentsTable = 'documents',
  String distributionsTable = 'distributions',
}) =>
    _buildDocPayload(
      documentId,
      commanderNid,
      documentsTable: documentsTable,
      distributionsTable: distributionsTable,
    );

Future<Map<String, dynamic>?> _buildDocPayload(
  String documentId,
  String commanderNid, {
  String documentsTable = 'documents',
  String distributionsTable = 'distributions',
  Set<String>? onlyToBranchCodes,
  Set<String>? extraToBranchCodes,
  int mgrDistributionConf = 1,
  bool includeSenderBranch = false,
}) async {
  final db = SqlDb();
  final sanitizedId = documentId.replaceAll("'", "''");

  var docs = await db.readData(
    "SELECT * FROM $documentsTable WHERE document_id = '$sanitizedId' LIMIT 1",
  );
  if (docs.isEmpty) {
    if (documentsTable != 'documents') {
      docs = await db.readData(
        "SELECT * FROM documents WHERE document_id = '$sanitizedId' LIMIT 1",
      );
    }
    if (docs.isEmpty && documentsTable != 'documents_archive') {
      docs = await db.readData(
        "SELECT * FROM documents_archive WHERE document_id = '$sanitizedId' LIMIT 1",
      );
    }
  }
  if (docs.isEmpty) {
    debugPrint(
      '[syncAfterEdit] ❌ المكاتبة $documentId غير موجودة في $documentsTable ولا في الجداول البديلة',
    );
    return null;
  }

  final doc = Map<String, dynamic>.from(docs.first);
  var distributions = await db.readData(
    "SELECT * FROM $distributionsTable WHERE document_id = '$sanitizedId'",
  );
  if (distributions.isEmpty && distributionsTable != 'distributions') {
    distributions = await db.readData(
      "SELECT * FROM distributions WHERE document_id = '$sanitizedId'",
    );
  }

  final fromDepCode = await _resolveFromDepCode(db, doc);

  final calcTnzUnitCode = _readCalcTnzUnitCode();
  final unitRows = await db.readData('SELECT unit_code FROM units LIMIT 1');
  final fallbackUnit = unitRows.isNotEmpty
      ? unitRows.first['unit_code']?.toString() ?? ''
      : '';

  final exportedDateText = _formatDate(DateTime.now());
  final docStatusForDist = int.tryParse(
        doc['doc_status']?.toString().trim() ?? '',
      ) ??
      3;

  final fromDistDeptCode = await _readCommanderBranchCode(db);
  final normFromDistDeptCode =
      RealApiMapper.normalizeNumericId(fromDistDeptCode);
  final branchHeadByCode = await _loadBranchHeadNids(db);
  final seenKeys = <String>{};
  final docDistributions = <Map<String, dynamic>>[];

  final onlyNorm = onlyToBranchCodes
          ?.map(RealApiMapper.normalizeNumericId)
          .where((c) => c.isNotEmpty)
          .toSet() ??
      const <String>{};

  for (final dist in distributions) {
    final branchCode = dist['branch_code']?.toString() ?? '';
    final normBranchCode = RealApiMapper.normalizeNumericId(branchCode);

    final personNidRaw = _normalizeNid(dist['person_nid']);
    final isBranchOnly = dist['distribution_note']?.toString() == '__BRANCH__' ||
        personNidRaw.isEmpty ||
        personNidRaw == RealApiMapper.normalizeNumericId(commanderNid);

    // صف الوارد لفرع القائد نفسه (بدون ضابط محدد) — مستبعد من التوزيع الفعلي.
    // إرسال للمدير يبقيه لأن النائب اختاره كمقترح.
    if (!includeSenderBranch &&
        normBranchCode.isNotEmpty &&
        normBranchCode == normFromDistDeptCode &&
        isBranchOnly) {
      debugPrint(
        '[syncAfterEdit] تخطي توزيعة لفرع القائد نفسه (بدون ضابط محدد): $branchCode',
      );
      continue;
    }

    if (onlyNorm.isNotEmpty && !onlyNorm.contains(normBranchCode)) {
      debugPrint(
        '[syncAfterEdit] تخطي توزيعة خارج وجهة الإرسال للمدير: $branchCode',
      );
      continue;
    }

    var branchHeadNid = branchHeadByCode[normBranchCode] ?? '';
    if (branchHeadNid.isEmpty && normBranchCode.isNotEmpty) {
      branchHeadNid = await _queryBranchHeadNid(db, normBranchCode, branchCode);
      if (branchHeadNid.isNotEmpty) {
        branchHeadByCode[normBranchCode] = branchHeadNid;
      }
    }
    final personKey = _resolvePersonCodeOptional(
      personNid: dist['person_nid'],
      branchHeadNid: branchHeadNid,
      distributorNid: commanderNid,
    );
    final dedupeKey = '$normBranchCode|$personKey';
    if (!seenKeys.add(dedupeKey)) continue;

    // إحاطة السيد المدير (17744): MAIN_FLAG معلومية ثابتة عند الإرسال
    final mainFlag = normBranchCode == '17744'
        ? 0
        : _asInt(dist['distribution_type'], 1);
    final plannedFinish = _plannedFinishParts(
      dist['assignment_end_date'],
      mainFlag,
    );

    final userCreation = int.tryParse(commanderNid) ?? commanderNid;

    docDistributions.add({
      'DOC_ID': documentId,
      'PERSON_CODE_OPTIONAL': personKey,
      'TO_DEP_CODE': branchCode,
      'DISTRIBUTION_NOTES': dist['distribution_note']?.toString() ?? '',
      'PLANNED_FINISH_DATE': plannedFinish.date,
      'PLANNED_FINISH_TIME': plannedFinish.time,
      'MAIN_FLAG': mainFlag,
      'USER_CREATION': userCreation,
      'USER_CREATION_DATE': exportedDateText,
      'FROM_DISRT_DEPT_CODE': fromDistDeptCode,
      'DOC_STATUS': docStatusForDist,
      'MGR_DIRSTRIBUTION_CONF': mgrDistributionConf,
      'CALC_TNZ_UNIT_CODE': calcTnzUnitCode.isNotEmpty
          ? calcTnzUnitCode
          : fallbackUnit,
    });
  }

  if (extraToBranchCodes != null) {
    final exportedUnit = calcTnzUnitCode.isNotEmpty
        ? calcTnzUnitCode
        : fallbackUnit;
    final userCreation = int.tryParse(commanderNid) ?? commanderNid;
    for (final extra in extraToBranchCodes) {
      final norm = RealApiMapper.normalizeNumericId(extra);
      if (norm.isEmpty) continue;
      if (norm == normFromDistDeptCode) continue;
      final already = docDistributions.any(
        (d) =>
            RealApiMapper.normalizeNumericId(d['TO_DEP_CODE']?.toString()) ==
            norm,
      );
      if (already) continue;

      var branchHeadNid = branchHeadByCode[norm] ?? '';
      if (branchHeadNid.isEmpty) {
        branchHeadNid = await _queryBranchHeadNid(db, norm, extra);
        if (branchHeadNid.isNotEmpty) {
          branchHeadByCode[norm] = branchHeadNid;
        }
      }
      final personKey = _resolvePersonCodeOptional(
        personNid: null,
        branchHeadNid: branchHeadNid,
        distributorNid: commanderNid,
      );
      final plannedFinish = _plannedFinishParts(null, 1);
      debugPrint(
        '[syncAfterEdit] إضافة وجهة إجبارية TO_DEP=$extra (إرسال للمدير)',
      );
      docDistributions.add({
        'DOC_ID': documentId,
        'PERSON_CODE_OPTIONAL': personKey,
        'TO_DEP_CODE': extra,
        'DISTRIBUTION_NOTES': 'إرسال للمدير',
        'PLANNED_FINISH_DATE': plannedFinish.date,
        'PLANNED_FINISH_TIME': plannedFinish.time,
        'MAIN_FLAG': 1,
        'USER_CREATION': userCreation,
        'USER_CREATION_DATE': exportedDateText,
        'FROM_DISRT_DEPT_CODE': fromDistDeptCode,
        'DOC_STATUS': docStatusForDist,
        'MGR_DIRSTRIBUTION_CONF': mgrDistributionConf,
        'CALC_TNZ_UNIT_CODE': exportedUnit,
      });
    }
  }

  // توحيد قبل الإرسال: إزالة تكرار نفس الشخص على نفس الفرع.
  // لا نستبدل ضابطًا محددًا برئيس الفرع. MAIN_FLAG يُرسل كما اختاره المستخدم.
  _normalizeOutboundDistributions(docDistributions, branchHeadByCode);

  return {
    'DOC_ID': documentId,
    'FROM_DEP_CODE': fromDepCode,
    'DEPUTY_NOTES': doc['deputy_notes']?.toString() ?? '',
    'MANAGER_NOTES': doc['manager_notes']?.toString() ?? '',
    'MGRFLAG': _normalizeFlag(doc['manager_flag']),
    'DEBUTYFLAG': _normalizeFlag(doc['deputy_flag']),
    'checkedVAR': _followUpFlagValue(doc['follow_up_flag']),
    'finishmotab3adate': _followUpDateValue(doc),
    'CALC_TNZ_UNIT_CODE':
        calcTnzUnitCode.isNotEmpty ? calcTnzUnitCode : fallbackUnit,
    'debCODE': fromDistDeptCode,
    'MOTABAASETPERSONCODE': commanderNid,
    'distributions': docDistributions,
  };
}

/// يزيل التكرار لنفس (TO_DEP + PERSON) فقط.
/// ضابط محدد يُرسل كما هو — حتى لو على نفس فرع رئيسه.
void _normalizeOutboundDistributions(
  List<Map<String, dynamic>> dists,
  Map<String, String> branchHeadByCode,
) {
  if (dists.length <= 1) return;

  final kept = <String, Map<String, dynamic>>{};
  for (final raw in dists) {
    final toDepRaw = raw['TO_DEP_CODE']?.toString() ?? '';
    final toDep = RealApiMapper.normalizeNumericId(toDepRaw);
    if (toDep.isEmpty) continue;

    final person = _normalizeNid(raw['PERSON_CODE_OPTIONAL']);
    final head = branchHeadByCode[toDep] ?? '';
    // توزيعة فرع بدون شخص → تُعامل كرأس الفرع عند مفتاح التكرار فقط
    final personKey = person.isNotEmpty
        ? person
        : (head.isNotEmpty ? head : '');
    final key = '$toDep|$personKey';
    final score = _asInt(raw['MAIN_FLAG'], 0) == 1 ? 1 : 0;

    final prev = kept[key];
    final prevScore = prev == null ? -1 : (prev['_score'] as int? ?? -1);
    if (prev == null || score > prevScore) {
      final copy = Map<String, dynamic>.from(raw);
      if (person.isEmpty && head.isNotEmpty) {
        copy['PERSON_CODE_OPTIONAL'] = int.tryParse(head) ?? head;
      }
      copy['_score'] = score;
      kept[key] = copy;
    }
  }

  dists
    ..clear()
    ..addAll(
      kept.values.map((m) {
        final copy = Map<String, dynamic>.from(m);
        copy.remove('_score');
        return copy;
      }),
    );

  debugPrint(
    '[syncAfterEdit] توحيد التوزيعات: count=${dists.length} '
    '(مفتاح=فرع+شخص، بدون استبدال الضابط برئيس الفرع)',
  );
}

/// كود الجهة المرسِلة: الكود المحفوظ وقت المزامنة أولاً، لأن `from_dep_code`
/// يخزّن الاسم والبحث العكسي به يرجّع كوداً عشوائياً عند تكرار الأسماء.
Future<String> _resolveFromDepCode(
  SqlDb db,
  Map<String, dynamic> doc,
) async {
  final stored = doc['source_from_dep_code']?.toString().trim() ?? '';
  if (stored.isNotEmpty && stored.toLowerCase() != 'null') return stored;

  final name = _esc(doc['from_dep_code']);
  final rows = await db.readData(
    "SELECT from_dep_code FROM fromDepartments WHERE from_dep_name = '$name'",
  );
  if (rows.length == 1) {
    return rows.first['from_dep_code']?.toString() ?? '';
  }
  if (rows.length > 1) {
    debugPrint(
      '[syncAfterEdit] تحذير — اسم الجهة "$name" مرتبط بـ ${rows.length} أكواد؛ '
      'الكود المرسل قد يكون غير صحيح',
    );
    return rows.first['from_dep_code']?.toString() ?? '';
  }
  return doc['from_dep_code']?.toString() ?? '';
}

String _followUpFlagValue(dynamic raw) {
  if (raw == 1 || raw == '1' || raw == 1.0 || raw == '1.0') return '1';
  return '0';
}

String _followUpDateValue(Map<String, dynamic> doc) {
  if (_followUpFlagValue(doc['follow_up_flag']) != '1') return '';
  final raw = doc['follow_up_date']?.toString().trim() ?? '';
  if (raw.isEmpty || raw == 'null') return '';
  return raw;
}

Map<String, dynamic> docToFormUrlEncoded(Map<String, dynamic> doc) {
  const prefix = 'doc';
  final copy = Map<String, dynamic>.from(doc);
  final distributions =
      copy.remove('distributions') ?? copy.remove('DISTRIBUTIONS');

  final fields = <String, dynamic>{};
  for (final entry in copy.entries) {
    fields['$prefix.${entry.key}'] = entry.value?.toString() ?? '';
  }

  if (distributions is List) {
    for (var i = 0; i < distributions.length; i++) {
      final raw = distributions[i];
      if (raw is! Map) continue;
      for (final entry in Map<String, dynamic>.from(raw).entries) {
        final key = entry.key.toString();
        final value = entry.value;
        final fieldKey = '$prefix.distributions[$i].$key';
        if (value == null || value.toString() == 'null') {
          fields[fieldKey] = '';
        } else {
          fields[fieldKey] = value;
        }
      }
    }
  }

  return fields;
}

Future<String> readWaredCommanderNid() async {
  try {
    final prefs = Get.find<MyServices>().sharedPreferences;

    // 1. من كائن login_user
    final loginUserJson = prefs.getString('login_user');
    if (loginUserJson != null && loginUserJson.isNotEmpty) {
      final loginUser =
          Map<String, dynamic>.from(jsonDecode(loginUserJson) as Map);
      final nid = RealApiMapper.normalizeNumericId(loginUser['nid']);
      if (nid.isNotEmpty) return nid;
    }

    // 2. من كائن user_data
    final userDataJson = prefs.getString('user_data');
    if (userDataJson != null && userDataJson.isNotEmpty) {
      final userData =
          Map<String, dynamic>.from(jsonDecode(userDataJson) as Map);
      final nid = RealApiMapper.normalizeNumericId(
        userData['nid'] ?? userData['CIV_ID_CARD_NO'] ?? userData['civ_id_card_no'],
      );
      if (nid.isNotEmpty) return nid;
    }

    // 3. من جدول users المحلي (للقائد role=3)
    final db = SqlDb();
    final rows = await db.readData(
      "SELECT nid FROM users WHERE role = 3 AND nid IS NOT NULL AND nid != '' LIMIT 1",
    );
    if (rows.isNotEmpty) {
      final nid = RealApiMapper.normalizeNumericId(rows.first['nid']);
      if (nid.isNotEmpty) return nid;
    }
  } catch (_) {}
  return '';
}


/// BRANCH_NO للقائد الداخل — يُرسل في FROM_DISRT_DEPT_CODE (جهة التوزيع).
Future<String> _readCommanderBranchCode(SqlDb db) async {
  try {
    final loginUserJson =
        Get.find<MyServices>().sharedPreferences.getString('login_user');
    if (loginUserJson != null && loginUserJson.isNotEmpty) {
      final loginUser =
          Map<String, dynamic>.from(jsonDecode(loginUserJson) as Map);
      final branch = RealApiMapper.normalizeNumericId(loginUser['branch_code']);
      if (branch.isNotEmpty) return branch;
    }
  } catch (_) {}

  try {
    final rows = await db.readData(
      'SELECT branch_code FROM users WHERE role = 3 LIMIT 1',
    );
    if (rows.isNotEmpty) {
      return RealApiMapper.normalizeNumericId(rows.first['branch_code']);
    }
  } catch (_) {}

  return '';
}

String _readCalcTnzUnitCode() {
  try {
    final loginUserJson =
        Get.find<MyServices>().sharedPreferences.getString('login_user');
    if (loginUserJson == null || loginUserJson.isEmpty) return '';
    final loginUser =
        Map<String, dynamic>.from(jsonDecode(loginUserJson) as Map);
    final calcTnz =
        RealApiMapper.normalizeNumericId(loginUser['calc_tnz_unit_code']);
    if (calcTnz.isNotEmpty) return calcTnz;
    return RealApiMapper.normalizeNumericId(loginUser['hia_unit_code']);
  } catch (_) {
    return '';
  }
}

String _two(int n) => n.toString().padLeft(2, '0');

String _formatDate(DateTime date) {
  return '${date.year}-${_two(date.month)}-${_two(date.day)} '
      '${_two(date.hour)}:${_two(date.minute)}:${_two(date.second)}';
}

/// السيرفر يتوقع 'yyyy-MM-dd' و'HH:mm' — الصفوف المحلية قد تكون فارغة
/// أو بوقت فيه ثوانٍ/ميكروثانية من `DateTime.toString()`.
({String date, String time}) _plannedFinishParts(dynamic raw, int mainFlag) {
  final text = raw?.toString().trim() ?? '';

  if (text.isNotEmpty && text.toLowerCase() != 'null') {
    final parsed = DateTime.tryParse(text.replaceFirst(' ', 'T'));
    if (parsed != null) return _splitDateTime(parsed);

    final parts = text.split(RegExp(r'[ T]'));
    final datePart = parts.first.trim();
    if (datePart.isNotEmpty) {
      var timePart = parts.length > 1 ? parts[1].trim() : '';
      if (timePart.length > 5) timePart = timePart.substring(0, 5);
      return (date: datePart, time: timePart.isEmpty ? '00:00' : timePart);
    }
  }

  // بدون تاريخ محفوظ: مهلة افتراضية — أساسي 30 يوم، معلومية 7.
  return _splitDateTime(
    DateTime.now().add(Duration(days: mainFlag == 1 ? 30 : 7)),
  );
}

({String date, String time}) _splitDateTime(DateTime value) => (
      date: '${value.year}-${_two(value.month)}-${_two(value.day)}',
      time: '${_two(value.hour)}:${_two(value.minute)}',
    );

String _normalizeFlag(dynamic value) {
  if (value == null) return '0';
  if (value is num) return value.toInt().toString();
  final text = value.toString().trim();
  if (text.isEmpty) return '0';
  if (text.endsWith('.0')) {
    final without = text.substring(0, text.length - 2);
    if (int.tryParse(without) != null) return without;
  }
  return text;
}

int _asInt(dynamic value, int fallback) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}

String _esc(dynamic value) => value?.toString().replaceAll("'", "''") ?? '';

Future<Map<String, String>> _loadBranchHeadNids(SqlDb db) async {
  final rows = await db.readData(
    'SELECT branch_code, branch_head_nid FROM branches',
  );
  final map = <String, String>{};
  for (final row in rows) {
    final rawCode = row['branch_code']?.toString().trim() ?? '';
    final code = RealApiMapper.normalizeNumericId(rawCode);
    if (code.isEmpty) continue;
    final nid = RealApiMapper.normalizeNumericId(row['branch_head_nid']);
    if (nid.isNotEmpty) map[code] = nid;
  }
  return map;
}

Future<String> _queryBranchHeadNid(
  SqlDb db,
  String normalizedBranchCode,
  String rawBranchCode,
) async {
  final escNorm = _esc(normalizedBranchCode);
  final escRaw = _esc(rawBranchCode);
  final rows = await db.readData(
    "SELECT branch_head_nid FROM branches "
    "WHERE branch_code = '$escNorm' OR branch_code = '$escRaw' LIMIT 1",
  );
  if (rows.isEmpty) return '';
  return RealApiMapper.normalizeNumericId(rows.first['branch_head_nid']);
}

/// PERSON_CODE_OPTIONAL: ضابط محدد يُرسل كما هو؛ توزيعة فرع فقط → رئيس الفرع.
String _resolvePersonCodeOptional({
  required dynamic personNid,
  required String branchHeadNid,
  required String distributorNid,
}) {
  final person = _normalizeNid(personNid);
  final branchHead = _normalizeNid(branchHeadNid);
  final distributor = _normalizeNid(distributorNid);

  // ضابط محدد (مش الموزّع) — يُرسل هو شخصيًا حتى لو مش رئيس الفرع
  if (person.isNotEmpty && person != distributor) {
    return person;
  }

  // توزيعة فرع بدون شخص / أو الشخص = الموزّع → رئيس الفرع المستهدف
  if (branchHead.isNotEmpty) return branchHead;

  return person;
}

String _normalizeNid(dynamic value) {
  final raw = value?.toString().trim() ?? '';
  if (raw.isEmpty || raw == 'null') return '';
  return RealApiMapper.normalizeNumericId(raw);
}
