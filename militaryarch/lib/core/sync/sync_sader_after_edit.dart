import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart' hide Response;

import '../api/app_mode.dart';
import '../api/dio_helper.dart';
import '../api/real_api_mapper.dart';
import '../database/db_handler.dart';
import 'server_sync_status.dart';
import '../services/connection_service.dart';
import '../services/document_file_service.dart';
import '../services/services.dart';
import '../auth/online_reauth_service.dart';
import 'document_download_queue.dart';
import 'file_download_status.dart';
import 'sader_recent_purge.dart';
import 'sync_after_edit.dart';
import 'sync_pdf_file_resolver.dart';

/// POST Insertsaderafteredit — body: JSON { nid, fileBase64, doc }.
Future<SyncAfterEditResult> syncSaderAfterEdit(
  String documentId, {
  String? syncContext,
}) async {
  void log(String msg) => debugPrint('[syncSaderAfterEdit] $msg');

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
    final nid = await _readCommanderNid();
    if (nid.isEmpty) {
      log('فشل — الرقم القومي للقائد غير متوفر');
      return const SyncAfterEditResult(
        success: false,
        message: 'الرقم القومي للقائد غير متوفر',
      );
    }

    final doc = await _buildSaderDocPayload(documentId);
    if (doc == null) {
      log('فشل — تعذر بناء بيانات الصادر من SQLite');
      return const SyncAfterEditResult(
        success: false,
        message: 'تعذر بناء بيانات الصادر',
      );
    }

    final pdfPick = await pickPdfBase64ForSync(
      documentId: documentId,
      filesTable: 'documentFilesSader',
      logTag: 'syncSaderAfterEdit',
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
    const path = 'Insertsaderafteredit';

    log('──── REQUEST ────');
    log('POST $path');
    log('doc: ${jsonEncode(doc)}');
    log(
      'ملف مُرسل: ${pdfPick.isEdited ? "معدّل" : "أصلي"} '
      '(file_type=${pdfPick.pickedFileType}) | '
      'size=${pdfPick.pickedSizeBytes} bytes | '
      'base64 length=${fileBase64.length}',
    );
    log('مسار الملف: ${pdfPick.pickedPath}');

    Response<dynamic> res;
    try {
      res = await _postSaderJson(path, doc, nid, fileBase64);
      if (res.statusCode == 500) {
        log('JSON أعاد 500 — إعادة المحاولة بـ form-urlencoded');
        res = await _postSaderFormUrlEncoded(path, doc, nid, fileBase64);
      }
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        log('رمز الجلسة منتهي أو غير صالح (401) — محاولة تجديد التوكن صامتاً وإعادة المحاولة...');
        final renewed =
            await OnlineReauthService.ensureValidOnlineToken(force: true);
        if (renewed) {
          res = await _postSaderJson(path, doc, nid, fileBase64);
        } else {
          rethrow;
        }
      } else if (e.response?.statusCode == 500) {
        log('JSON فشل 500 — إعادة المحاولة بـ form-urlencoded');
        res = await _postSaderFormUrlEncoded(path, doc, nid, fileBase64);
      } else {
        rethrow;
      }
    }

    _logResponse(res);

    final httpOk = res.statusCode != null &&
        res.statusCode! >= 200 &&
        res.statusCode! < 300;
    final bodyOk = _saderApiBodySucceeded(res.data);
    final ok = httpOk && bodyOk;

    if (!ok) {
      log('فشل الأعمال — HTTP=${res.statusCode} bodyOk=$bodyOk data=${res.data}');
      return SyncAfterEditResult(
        success: false,
        statusCode: res.statusCode,
        message: 'خطأ من السيرفر (${res.statusCode})',
        responseData: res.data,
      );
    }

    await markSaderServerSynced(documentId);
    await purgeSaderRecentAfterServerSync(documentId);
    // بعد الرفع: امسح الكاش في الخلفية بعد لحظة — يقلل تصادم مع العارض/التنقّل
    Future(() async {
      try {
        await Future<void>.delayed(const Duration(milliseconds: 400));
        await DocumentFileService.instance.clearDocumentFileCache(
          docId: documentId,
          filesTable: 'documentFilesSader',
          storagePrefKey: 'extracted_zip_path_sader',
        );
        if (Get.isRegistered<DocumentDownloadQueue>()) {
          Get.find<DocumentDownloadQueue>()
              .markCacheCleared(DocumentInboxKind.sader, documentId);
        }
      } catch (e) {
        log('تحذير — مسح كاش الملف بعد الرفع فشل: $e');
      }
    });

    return SyncAfterEditResult(
      success: true,
      statusCode: res.statusCode,
      message: 'تم الإرسال للسيرفر',
      responseData: res.data,
    );
  } on DioException catch (e) {
    log('──── DIO ERROR ────');
    log('statusCode: ${e.response?.statusCode}');
    log('message: ${e.message}');
    log('error: ${e.error}');
    log('response data: ${e.response?.data}');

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

bool _saderApiBodySucceeded(dynamic data) {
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

Future<Response<dynamic>> _postSaderJson(
  String path,
  Map<String, dynamic> doc,
  String nid,
  String fileBase64,
) {
  final topLevel = doc['TOP_LEVEL']?.toString();
  return DioHelper.post(
    path,
    data: {
      'nid': nid,
      'fileBase64': fileBase64,
      'doc': doc,
      if (topLevel != null && topLevel.isNotEmpty) ...{
        'TOP_LEVEL': topLevel,
        'top_level': topLevel,
        'topLevel': topLevel,
      },
    },
  );
}

Future<Response<dynamic>> _postSaderFormUrlEncoded(
  String path,
  Map<String, dynamic> doc,
  String nid,
  String fileBase64,
) {
  final fields = <String, dynamic>{
    'nid': nid,
    'fileBase64': fileBase64,
  };
  final topLevel = doc['TOP_LEVEL']?.toString();
  if (topLevel != null && topLevel.isNotEmpty) {
    fields['TOP_LEVEL'] = topLevel;
    fields['top_level'] = topLevel;
    fields['topLevel'] = topLevel;
  }
  for (final entry in doc.entries) {
    final value = entry.value;
    if (value == null) continue;
    fields['doc.${entry.key}'] = value;
  }

  return DioHelper.post(
    path,
    data: fields,
    options: Options(
      contentType: Headers.formUrlEncodedContentType,
      listFormat: ListFormat.multiCompatible,
    ),
  );
}

void _logResponse(Response<dynamic> res) {
  debugPrint('[syncSaderAfterEdit] ──── RESPONSE ────');
  debugPrint('[syncSaderAfterEdit] statusCode: ${res.statusCode}');
  debugPrint('[syncSaderAfterEdit] data: ${res.data}');
}

Future<Map<String, dynamic>?> _buildSaderDocPayload(String documentId) async {
  final db = SqlDb();
  final sanitizedId = documentId.replaceAll("'", "''");

  final docs = await db.readData(
    "SELECT * FROM documentsSader WHERE document_id = '$sanitizedId' LIMIT 1",
  );
  if (docs.isEmpty) return null;

  final row = Map<String, dynamic>.from(docs.first);
  final fromDepCode = await _resolveFromDepCode(db, row['from_dep_code']);
  if (fromDepCode.isEmpty) {
    debugPrint('[syncSaderAfterEdit] تحذير — FROM_DEP_CODE فارغ');
  }

  final calcTnzUnitCode = await _readSaderUnitCode(db);
  final dateTimeText = DateTime.now().toString();

  final isConfirmed = int.tryParse(_normalizeFlag(row['is_confirmed'])) ?? 0;
  final topLevelRaw = row['top_level']?.toString().trim() ?? '';
  final topLevel =
      topLevelRaw.isEmpty || topLevelRaw == 'null' ? null : topLevelRaw;

  final payload = <String, dynamic>{
    'DOC_ID': documentId,
    'FROM_DEP_CODE': fromDepCode,
    'IS_CONFIRMED': isConfirmed,
    'DATE': dateTimeText,
    'TIME': dateTimeText,
    'CALC_TNZ_UNIT_CODE': calcTnzUnitCode,
  };

  if (topLevel != null) {
    payload['TOP_LEVEL'] = topLevel;
    payload['top_level'] = topLevel;
    payload['topLevel'] = topLevel;
  }

  return payload;
}

Future<String> _resolveFromDepCode(
  SqlDb db,
  dynamic fromDepValue,
) async {
  final raw = fromDepValue?.toString().trim() ?? '';
  if (raw.isEmpty) {
    return _readCommanderBranchCode(db);
  }

  final normalized = RealApiMapper.normalizeNumericId(raw);
  if (RegExp(r'^\d{6,}$').hasMatch(normalized)) {
    return normalized;
  }

  final byName = await db.readData(
    "SELECT branch_code FROM branches "
    "WHERE branch_name = '${_esc(raw)}' LIMIT 1",
  );
  if (byName.isNotEmpty) {
    return RealApiMapper.normalizeNumericId(byName.first['branch_code']);
  }

  final byCode = await db.readData(
    "SELECT branch_code FROM branches "
    "WHERE branch_code = '${_esc(raw)}' OR branch_code = '${_esc(normalized)}' "
    "LIMIT 1",
  );
  if (byCode.isNotEmpty) {
    return RealApiMapper.normalizeNumericId(byCode.first['branch_code']);
  }

  return _readCommanderBranchCode(db);
}

Future<String> _readSaderUnitCode(SqlDb db) async {
  try {
    final loginUserJson =
        Get.find<MyServices>().sharedPreferences.getString('login_user');
    if (loginUserJson != null && loginUserJson.isNotEmpty) {
      final loginUser =
          Map<String, dynamic>.from(jsonDecode(loginUserJson) as Map);
      for (final key in [
        'sader_unit_code',
        'calc_tnz_unit_code',
        'hia_unit_code',
        'branch_code',
      ]) {
        final code = RealApiMapper.normalizeNumericId(loginUser[key]);
        if (code.isNotEmpty) return code;
      }
    }
  } catch (_) {}

  for (final table in ['unitsSader', 'units']) {
    try {
      final rows = await db.readData('SELECT unit_code FROM $table LIMIT 1');
      if (rows.isNotEmpty) {
        final code =
            RealApiMapper.normalizeNumericId(rows.first['unit_code']);
        if (code.isNotEmpty) return code;
      }
    } catch (_) {}
  }

  return '';
}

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

Future<String> _readCommanderNid() async {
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

String _esc(String value) => value.replaceAll("'", "''");
