import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart' hide Response;

import '../api/app_mode.dart';
import '../api/dio_helper.dart';
import '../auth/online_reauth_service.dart';
import '../database/wared_inbox_tables.dart';
import '../services/connection_service.dart';
import 'server_sync_status.dart';
import 'sync_after_edit.dart';

int _asInt(dynamic value, int fallback) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  final parsedNum = num.tryParse(value?.toString().trim() ?? '');
  if (parsedNum != null) return parsedNum.toInt();
  return fallback;
}

String _asString(dynamic value) {
  if (value == null) return '';
  final text = value.toString();
  if (text.trim().toLowerCase() == 'null') return '';
  return text;
}

/// تنسيق جسم طلب `POST api/ArchiveMobile/Insertarchivewared` (DOCarchive JSON).
Map<String, dynamic> buildInsertArchiveWaredRequest(
  Map<String, dynamic> rawDoc,
) {
  final docId = _asString(rawDoc['DOC_ID']);
  final debCode = _asString(rawDoc['debCODE']);
  final docCalcUnit = _asString(rawDoc['CALC_TNZ_UNIT_CODE']);
  final rawDists = rawDoc['distributions'];

  final distributions = <Map<String, dynamic>>[];
  if (rawDists is List) {
    for (final item in rawDists) {
      if (item is! Map) continue;
      final d = Map<String, dynamic>.from(item);
      final toDepRaw = _asString(d['TO_DEP_CODE']);
      final toDepCode = toDepRaw.isNotEmpty ? toDepRaw : debCode;
      final distCalcUnit = _asString(d['CALC_TNZ_UNIT_CODE']);

      distributions.add({
        'DOC_ID': _asString(d['DOC_ID']).isNotEmpty
            ? _asString(d['DOC_ID'])
            : docId,
        'PERSON_CODE_OPTIONAL': _asString(d['PERSON_CODE_OPTIONAL']),
        'TO_DEP_CODE': toDepCode,
        'DISTRIBUTION_NOTES': _asString(d['DISTRIBUTION_NOTES']),
        'PLANNED_FINISH_DATE': _asString(d['PLANNED_FINISH_DATE']),
        'PLANNED_FINISH_TIME': _asString(d['PLANNED_FINISH_TIME']),
        'MAIN_FLAG': _asInt(d['MAIN_FLAG'], 1),
        'USER_CREATION': _asInt(d['USER_CREATION'], 0),
        'USER_CREATION_DATE': _asString(d['USER_CREATION_DATE']),
        'FROM_DISRT_DEPT_CODE': _asString(d['FROM_DISRT_DEPT_CODE']).isNotEmpty
            ? _asString(d['FROM_DISRT_DEPT_CODE'])
            : debCode,
        'DOC_STATUS': _asInt(d['DOC_STATUS'], 3),
        'MGR_DIRSTRIBUTION_CONF': _asInt(d['MGR_DIRSTRIBUTION_CONF'], 1),
        'CALC_TNZ_UNIT_CODE':
            distCalcUnit.isNotEmpty ? distCalcUnit : docCalcUnit,
      });
    }
  }

  return {
    'doc': {
      'DOC_ID': docId,
      'FROM_DEP_CODE': _asString(rawDoc['FROM_DEP_CODE']),
      'MGRFLAG': _asString(rawDoc['MGRFLAG']),
      'DEBUTYFLAG': _asString(rawDoc['DEBUTYFLAG']),
      'DEPUTY_NOTES': _asString(rawDoc['DEPUTY_NOTES']),
      'MANAGER_NOTES': _asString(rawDoc['MANAGER_NOTES']),
      'checkedVAR': _asInt(rawDoc['checkedVAR'], 0),
      'finishmotab3adate': _asString(rawDoc['finishmotab3adate']),
      'CALC_TNZ_UNIT_CODE': docCalcUnit,
      'debCODE': debCode,
      'MOTABAASETPERSONCODE': _asString(rawDoc['MOTABAASETPERSONCODE']),
      'distributions': distributions,
    },
  };
}

/// POST api/ArchiveMobile/Insertarchivewared
/// يُستخدم لحفظ وتوزيع مكاتبات شاشة «وارد اتجاه/الفرع».
Future<SyncAfterEditResult> syncArchiveWared(
  String documentId, {
  String? syncContext,
  String documentsTable = WaredInboxTables.directionBranch,
  String distributionsTable = 'distributionsDirectionBranch',
}) async {
  void log(String msg) => debugPrint('[insertArchiveWared] $msg');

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
      log('فشل — الرقم القومي للمستخدم غير متوفر');
      return const SyncAfterEditResult(
        success: false,
        message: 'الرقم القومي للمستخدم غير متوفر',
      );
    }

    final rawDoc = await buildWaredOutboundDocPayload(
      documentId,
      nid,
      documentsTable: documentsTable,
      distributionsTable: distributionsTable,
    );
    if (rawDoc == null) {
      log('فشل — تعذر بناء بيانات المكاتبة من SQLite');
      return const SyncAfterEditResult(
        success: false,
        message: 'تعذر بناء بيانات المكاتبة',
      );
    }

    final payload = buildInsertArchiveWaredRequest(rawDoc);
    final docMap = payload['doc'] as Map<String, dynamic>;
    final outboundDists = docMap['distributions'] as List;
    if (outboundDists.isEmpty) {
      log('تخطي الإرسال — لا توجد توزيعات (distributions=0)');
      return const SyncAfterEditResult(
        success: false,
        message: 'لا توجد توزيعات للإرسال',
      );
    }

    log('──── REQUEST ────');
    log('POST Insertarchivewared (${syncContext ?? "وارد اتجاه/الفرع"})');
    log('Content-Type: application/json');
    log('توزيعات مُرسلة: ${outboundDists.length}');
    for (final item in outboundDists) {
      final m = Map<String, dynamic>.from(item as Map);
      log(
        '  • TO_DEP=${m['TO_DEP_CODE']} person=${m['PERSON_CODE_OPTIONAL']} '
        'main=${m['MAIN_FLAG']} finish=${m['PLANNED_FINISH_DATE']} ${m['PLANNED_FINISH_TIME']}',
      );
    }
    try {
      log('JSON payload: ${jsonEncode(payload)}');
    } catch (_) {}

    final jsonOptions = Options(contentType: Headers.jsonContentType);
    Future<Response<dynamic>> postJson() => DioHelper.post(
          'Insertarchivewared',
          data: payload,
          options: jsonOptions,
        );
    Future<Response<dynamic>> postFormUrlEncoded() {
      final formBody = docToFormUrlEncoded(docMap);
      log('إعادة المحاولة بصيغة form-urlencoded (${formBody.length} حقل)');
      return DioHelper.post(
        'Insertarchivewared',
        data: formBody,
        options: Options(
          contentType: Headers.formUrlEncodedContentType,
          listFormat: ListFormat.multiCompatible,
        ),
      );
    }

    Response<dynamic> res;
    try {
      res = await postJson();
      if (res.statusCode == 500) {
        log('JSON أعاد 500 — إعادة المحاولة بـ form-urlencoded');
        res = await postFormUrlEncoded();
      }
    } on DioException catch (e) {
      if (e.response?.statusCode == 401) {
        log('رمز الجلسة منتهي أو غير صالح (401) — محاولة تجديد التوكن صامتاً وإعادة المحاولة...');
        final renewed =
            await OnlineReauthService.ensureValidOnlineToken(force: true);
        if (!renewed) rethrow;
        try {
          res = await postJson();
        } on DioException catch (retryErr) {
          if (retryErr.response?.statusCode == 500) {
            log('JSON أعاد 500 بعد تجديد التوكن — إعادة المحاولة بـ form-urlencoded');
            res = await postFormUrlEncoded();
          } else {
            rethrow;
          }
        }
      } else if (e.response?.statusCode == 500) {
        log('JSON أعاد 500 — إعادة المحاولة بـ form-urlencoded');
        res = await postFormUrlEncoded();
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
    final bodyOk = apiBodySucceeded(res.data);

    if (!httpOk || !bodyOk) {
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

    await markWaredServerSynced(
      documentId,
      documentsTable: documentsTable,
    );
    log('تم حفظ وتوزيع المكاتبة $documentId بنجاح عبر Insertarchivewared');

    return SyncAfterEditResult(
      success: true,
      statusCode: res.statusCode,
      message: 'تم التوزيع والحفظ بنجاح',
      responseData: res.data,
    );
  } on DioException catch (e) {
    log('──── DIO ERROR ────');
    log('statusCode: ${e.response?.statusCode}');
    log('message: ${e.message}');
    log('response data: ${e.response?.data}');

    final serverDetail = apiBodyFailureMessage(e.response?.data);
    return SyncAfterEditResult(
      success: false,
      statusCode: e.response?.statusCode,
      message: serverDetail ?? e.error?.toString() ?? e.message ?? 'فشل الإرسال',
      responseData: e.response?.data,
    );
  } catch (e, st) {
    log('──── EXCEPTION ────: $e\n$st');
    return SyncAfterEditResult(success: false, message: e.toString());
  }
}
