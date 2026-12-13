import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart' hide Response;

import '../api/app_mode.dart';
import '../api/dio_helper.dart';
import '../api/real_api_mapper.dart';
import '../auth/online_reauth_service.dart';
import '../database/db_handler.dart';
import '../database/wared_inbox_scope.dart';
import '../services/connection_service.dart';
import '../services/services.dart';
import 'sync_after_edit.dart';
import 'sync_pdf_file_resolver.dart';
import 'wared_recent_purge.dart';

/// POST api/ArchiveMobile/Sendtomgr
/// JSON: نفس `doc` بتاع حفظ وتوزيع + حقول التوجيه للمدير + الملف.
Future<SyncAfterEditResult> sendToManagerAfterEdit(
  String documentId, {
  String? syncContext,
  String documentsTable = 'documents',
  String distributionsTable = 'distributions',
  String filesTable = 'documentFiles',
}) async {
  void log(String msg) => debugPrint('[sendToManager] $msg');

  if (documentId.trim().isEmpty) {
    return const SyncAfterEditResult(
      success: false,
      message: 'معرف المكاتبة فارغ',
    );
  }

  if (!Get.isRegistered<ConnectionService>() ||
      Get.find<ConnectionService>().currentMode.value == AppMode.offline) {
    return const SyncAfterEditResult(success: false, message: 'غير متصل');
  }

  try {
    final userNid = await _readCommanderNid();
    if (userNid.isEmpty) {
      return const SyncAfterEditResult(
        success: false,
        message: 'الرقم القومي غير متوفر',
      );
    }

    final doc = await buildWaredOutboundDocPayload(
      documentId,
      userNid,
      documentsTable: documentsTable,
      distributionsTable: distributionsTable,
    );
    if (doc == null) {
      return const SyncAfterEditResult(
        success: false,
        message: 'تعذر بناء بيانات المكاتبة',
      );
    }

    final outboundDists = doc['distributions'];
    if (outboundDists is! List || outboundDists.isEmpty) {
      return const SyncAfterEditResult(
        success: false,
        message: 'اختر أفرع التوزيع قبل الإرسال للمدير',
      );
    }

    doc['checkedVAR'] =
        int.tryParse(doc['checkedVAR']?.toString() ?? '') ?? 0;
    doc['distributions'] = [
      for (final raw in outboundDists)
        if (raw is Map) _distributionForJson(Map<String, dynamic>.from(raw)),
    ];

    final pdfPick = await pickPdfBase64ForSync(
      documentId: documentId,
      filesTable: filesTable,
      logTag: 'sendToManager',
      syncContext: syncContext,
    );
    if (!pdfPick.hasFile) {
      return const SyncAfterEditResult(
        success: false,
        message: 'ملف PDF غير متوفر',
      );
    }

    final prefs = Get.find<MyServices>().sharedPreferences;
    Map<String, dynamic> loginUser = {};
    final loginUserJson = prefs.getString('login_user');
    if (loginUserJson != null && loginUserJson.isNotEmpty) {
      try {
        loginUser =
            Map<String, dynamic>.from(jsonDecode(loginUserJson) as Map);
      } catch (_) {}
    }

    final meta = await _readDocMeta(documentId, documentsTable);
    final planned = _splitDateTime(DateTime.now());
    final sentDists = doc['distributions'] as List;
    final isMain = sentDists.any((d) {
      if (d is! Map) return false;
      return _asInt(d['MAIN_FLAG'], 0) == 1;
    });
    final docStatus = meta.docStatus.isNotEmpty
        ? meta.docStatus
        : (sentDists.isNotEmpty && sentDists.first is Map
            ? sentDists.first['DOC_STATUS']?.toString() ?? ''
            : '');

    final payload = <String, dynamic>{
      'doc': doc,
      'fileBase64': pdfPick.base64,
      'tafweed': '0',
      'MGR_LEVEL': '1',
      'CALC_TNZ_UNIT_CODE': doc['CALC_TNZ_UNIT_CODE']?.toString() ?? '',
      'DOC_IN_NO': meta.docInNo,
      'check': 1,
      'DISTRIBUTION_NOTES': 'برجاء اتخاذ اللازم',
      'PLANNED_FINISH_DATE_STRING': planned.date,
      'PLANNED_FINISH_TIME': planned.time,
      'USER': userNid,
      'DOC_ID': documentId,
      'FROM_DEP_CODE': doc['FROM_DEP_CODE']?.toString() ?? '',
      'FROM_DISRT_DEPT_CODE': doc['debCODE']?.toString() ?? '',
      'MAIN_FLAG': isMain ? '1' : '0',
      'joptype': '14347',
      'roleCode': loginUser['role']?.toString() ?? '3',
      'DOC_STATUS': docStatus,
    };

    log('──── REQUEST ────');
    log('POST Sendtomgr');
    log('Content-Type: application/json');
    log('توزيعات مُرسلة: ${sentDists.length}');
    for (final d in sentDists) {
      if (d is! Map) continue;
      log(
        '  • TO_DEP=${d['TO_DEP_CODE']} person=${d['PERSON_CODE_OPTIONAL']} '
        'main=${d['MAIN_FLAG']} finish=${d['PLANNED_FINISH_DATE']} ${d['PLANNED_FINISH_TIME']}',
      );
    }
    log(
      'ملف مُرسل: ${pdfPick.isEdited ? "معدّل" : "أصلي"} '
      'size=${pdfPick.pickedSizeBytes} base64=${pdfPick.base64!.length}',
    );
    try {
      final preview = Map<String, dynamic>.from(payload)..remove('fileBase64');
      log('JSON بدون الملف: ${jsonEncode(preview)}');
    } catch (_) {}

    final jsonOptions = Options(contentType: Headers.jsonContentType);
    Response<dynamic> res;
    try {
      res = await DioHelper.post(
        'Sendtomgr',
        data: payload,
        options: jsonOptions,
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        final renewed =
            await OnlineReauthService.ensureValidOnlineToken(force: true);
        if (!renewed) rethrow;
        res = await DioHelper.post(
          'Sendtomgr',
          data: payload,
          options: jsonOptions,
        );
      } else {
        rethrow;
      }
    }

    log('──── RESPONSE ────');
    log('statusCode: ${res.statusCode}');
    log('data: ${res.data}');

    final httpOk = res.statusCode != null &&
        res.statusCode! >= 200 &&
        res.statusCode! < 300;
    if (!httpOk || !_apiBodySucceeded(res.data)) {
      return SyncAfterEditResult(
        success: false,
        statusCode: res.statusCode,
        message: _apiBodyFailureMessage(res.data) ??
            'خطأ من السيرفر (${res.statusCode})',
        responseData: res.data,
      );
    }

    if (documentsTable == WaredInboxScope.recent.documentsTable) {
      await purgeWaredRecentAfterServerSync(documentId, pin: true);
    }

    return SyncAfterEditResult(
      success: true,
      statusCode: res.statusCode,
      message: 'تم إرسال المكاتبة للمدير بنجاح',
      responseData: res.data,
    );
  } on DioException catch (e) {
    log('──── DIO ERROR ────');
    log('statusCode: ${e.response?.statusCode}');
    log('data: ${e.response?.data}');
    return SyncAfterEditResult(
      success: false,
      statusCode: e.response?.statusCode,
      message: e.error?.toString() ?? e.message ?? 'فشل الإرسال للمدير',
      responseData: e.response?.data,
    );
  } catch (e, st) {
    log('──── EXCEPTION ────: $e\n$st');
    return SyncAfterEditResult(success: false, message: e.toString());
  }
}

Map<String, dynamic> _distributionForJson(Map<String, dynamic> dist) {
  dist['USER_CREATION'] = dist['USER_CREATION']?.toString() ?? '';
  return dist;
}

Future<({String docInNo, String docStatus})> _readDocMeta(
  String documentId,
  String documentsTable,
) async {
  final sanitizedId = documentId.replaceAll("'", "''");
  final db = SqlDb();
  var rows = await db.readData(
    "SELECT doc_in_no, doc_status FROM $documentsTable "
    "WHERE document_id = '$sanitizedId' LIMIT 1",
  );
  if (rows.isEmpty && documentsTable != 'documents') {
    rows = await db.readData(
      "SELECT doc_in_no, doc_status FROM documents "
      "WHERE document_id = '$sanitizedId' LIMIT 1",
    );
  }
  if (rows.isEmpty) return (docInNo: '', docStatus: '');
  final row = rows.first;
  return (
    docInNo: row['doc_in_no']?.toString().trim() ?? '',
    docStatus: row['doc_status']?.toString().trim() ?? '',
  );
}

Future<String> _readCommanderNid() async {
  try {
    final prefs = Get.find<MyServices>().sharedPreferences;
    final loginUserJson = prefs.getString('login_user');
    if (loginUserJson != null && loginUserJson.isNotEmpty) {
      final loginUser =
          Map<String, dynamic>.from(jsonDecode(loginUserJson) as Map);
      final nid = RealApiMapper.normalizeNumericId(loginUser['nid']);
      if (nid.isNotEmpty) return nid;
    }
    final userDataJson = prefs.getString('user_data');
    if (userDataJson != null && userDataJson.isNotEmpty) {
      final userData =
          Map<String, dynamic>.from(jsonDecode(userDataJson) as Map);
      final nid = RealApiMapper.normalizeNumericId(
        userData['nid'] ??
            userData['CIV_ID_CARD_NO'] ??
            userData['civ_id_card_no'],
      );
      if (nid.isNotEmpty) return nid;
    }
  } catch (_) {}
  return '';
}

({String date, String time}) _splitDateTime(DateTime value) => (
      date:
          '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}',
      time:
          '${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}',
    );

int _asInt(dynamic value, int fallback) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}

bool _apiBodySucceeded(dynamic data) {
  if (data == null) return true;
  Map<String, dynamic>? body;
  if (data is Map<String, dynamic>) {
    body = data;
  } else if (data is Map) {
    body = Map<String, dynamic>.from(data);
  } else if (data is String) {
    try {
      final decoded = jsonDecode(data);
      if (decoded is Map) body = Map<String, dynamic>.from(decoded);
    } catch (_) {}
  }
  if (body == null) return true;
  final statusCode = body['statusCode'] ?? body['StatusCode'];
  if (statusCode != null) {
    final code = int.tryParse(statusCode.toString());
    if (code != null && code != 200 && code != 0) return false;
  }
  final success = body['success'] ?? body['Success'];
  if (success is bool && !success) return false;
  return true;
}

String? _apiBodyFailureMessage(dynamic data) {
  if (data is! Map) return null;
  final message = (data['message'] ?? data['Message'])?.toString().trim() ?? '';
  if (message.isNotEmpty) return message;
  return null;
}
