import 'dart:convert';

import 'package:dio/dio.dart';
import 'app_config.dart';
import 'package:get/get.dart';
import 'api_result.dart';
import 'dio_helper.dart';
import 'i_api_service.dart';
import 'remote_document_file.dart';
import '../constant/app_version.dart';
import '../database/db_handler.dart';
import '../services/services.dart';
import 'real_api_mapper.dart';

/// يُنفّذ الـ API calls الحقيقية عبر Dio عند وجود اتصال بالإنترنت
class RealApiService implements IApiService {
  static const _documentValidateStatus = _acceptAnyHttpStatus;

  static bool _acceptAnyHttpStatus(int? code) => code != null && code < 600;

  // ── مساعد: يحوّل DioException لـ ApiResult.failure ──────────
  ApiResult<T> _handleError<T>(Object e) {
    if (e is DioException) {
      final status = e.response?.statusCode;
      final body = e.response?.data;
      if (status != null) {
        print('⚠️ [API] HTTP $status body=$body');
      }
      return ApiResult.failure(
        e.error?.toString() ?? e.message ?? 'حدث خطأ في الاتصال',
      );
    }
    return ApiResult.failure('حدث خطأ غير متوقع');
  }

  Future<ApiResult<Map<String, dynamic>>> _postDocumentList(
    String path,
    Map<String, dynamic> body,
  ) async {
    try {
      final res = await DioHelper.post(
        path,
        data: body,
        options: Options(validateStatus: _documentValidateStatus),
      );

      if (res.statusCode == 200) {
        return ApiResult.success(
          RealApiMapper.normalizeDocumentsResponse(res.data),
        );
      }

      print('⚠️ [API] HTTP ${res.statusCode} on POST $path body=${res.data}');

      if (res.data is Map) {
        return ApiResult.success(
          RealApiMapper.normalizeDocumentsResponse(res.data),
        );
      }

      if (res.statusCode == 500 || res.statusCode == 404) {
        return ApiResult.success(<String, dynamic>{'DOCS': []});
      }

      return ApiResult.failure('خطأ من السيرفر (${res.statusCode})');
    } catch (e) {
      return _handleError(e);
    }
  }

  Map<String, dynamic> _waredDocsRequestBody({
    required String unitDeptCode,
    required String fromDate,
    required String toDate,
  }) =>
      {
        'unitDeptCode': unitDeptCode,
        'FROM_DATE': fromDate,
        'TO_DATE': toDate,
        'version': AppVersion.display,
      };

  // ── 1. POST /Login  body: { U, P } ──────────────────────────
  @override
  Future<ApiResult<Map<String, dynamic>>> login(
    String username,
    String password,
  ) async {
    try {
      final res = await DioHelper.post(
        'Login',
        data: {'U': username, 'P': password},
        options: Options(headers: {'Authorization': null}),
      );

      final normalized =
          RealApiMapper.normalizeLoginResponse(res.data, username);

      if (normalized['success'] != true) {
        return ApiResult.failure(
          normalized['message']?.toString() ??
              RealApiMapper.loginCredentialsError,
        );
      }

      return ApiResult.success(normalized);
    } catch (e) {
      return _handleError(e);
    }
  }

  // ── 2. POST /Getjsonfile  body: { unitCode, nationalId } ────
  @override
  Future<ApiResult<Map<String, dynamic>>> getDefinition(String token) async {
    try {
      final prefs = Get.find<MyServices>();
      final loginUserJson = prefs.sharedPreferences.getString('login_user');

      Map<String, dynamic> loginUser = {};
      if (loginUserJson != null && loginUserJson.isNotEmpty) {
        try {
          loginUser = Map<String, dynamic>.from(
            jsonDecode(loginUserJson) as Map,
          );
        } catch (_) {}
      }

      var unitCode =
          RealApiMapper.normalizeNumericId(loginUser['calc_tnz_unit_code']);
      if (unitCode.isEmpty) {
        unitCode =
            RealApiMapper.normalizeNumericId(loginUser['hia_unit_code']);
      }
      if (unitCode.isEmpty) {
        unitCode =
            RealApiMapper.normalizeNumericId(loginUser['sader_unit_code']);
      }
      if (unitCode.isEmpty) {
        unitCode =
            RealApiMapper.normalizeNumericId(loginUser['branch_code']);
      }
      if (unitCode.isEmpty) {
        unitCode =
            RealApiMapper.normalizeNumericId(loginUser['unit_code']);
      }

      var nid = RealApiMapper.normalizeNumericId(loginUser['nid']);

      if (unitCode.isEmpty || nid.isEmpty) {
        try {
          final db = SqlDb();
          if (unitCode.isEmpty) {
            final userRows = await db.readData(
              "SELECT branch_code FROM users WHERE role = 3 LIMIT 1",
            );
            if (userRows.isNotEmpty && userRows.first['branch_code'] != null) {
              unitCode = RealApiMapper.normalizeNumericId(
                userRows.first['branch_code'],
              );
            }
          }
          if (unitCode.isEmpty) {
            final unitRows = await db.readData(
              "SELECT unit_code FROM units LIMIT 1",
            );
            if (unitRows.isNotEmpty && unitRows.first['unit_code'] != null) {
              unitCode = RealApiMapper.normalizeNumericId(
                unitRows.first['unit_code'],
              );
            }
          }
          if (nid.isEmpty) {
            final userRows = await db.readData(
              "SELECT nid FROM users WHERE role = 3 LIMIT 1",
            );
            if (userRows.isNotEmpty && userRows.first['nid'] != null) {
              nid = RealApiMapper.normalizeNumericId(userRows.first['nid']);
            }
          }
        } catch (_) {}
      }

      if (nid.isEmpty && token.isNotEmpty) {
        nid = RealApiMapper.normalizeNumericId(token);
      }

      if (unitCode.isEmpty || nid.isEmpty) {
        return ApiResult.failure('بيانات الوحدة أو الرقم القومي غير متوفرة');
      }

      print('🔄 [API] POST Getjsonfile (unitCode: $unitCode, nationalId: $nid)');

      final res = await DioHelper.post(
        'Getjsonfile',
        data: {
          'unitCode': unitCode,
          'nationalId': nid,
        },
      );
      final normalized = RealApiMapper.normalizeDefinitionResponse(res.data);
      return ApiResult.success(normalized);
    } catch (e) {
      return _handleError(e);
    }
  }

  // ── 3. GET /definition/signatures/{id}/image ─────────────────
  @override
  Future<ApiResult<List<int>>> getSignatureImage(
      String token, int signatureId) async {
    try {
      final res = await DioHelper.downloadBytes(
        'definition/signatures/$signatureId/image',
      );
      return ApiResult.success(List<int>.from(res.data));
    } catch (e) {
      return _handleError(e);
    }
  }

  // ── 3b. POST /Getsignatureimages ─────────────────────────────
  @override
  Future<ApiResult<List<Map<String, String>>>> getSignatureImages(
    String token, {
    required String nationalId,
    required String unitCode,
  }) async {
    try {
      final res = await DioHelper.post(
        'Getsignatureimages',
        data: {
          'nationalId': nationalId,
          'unitCode': unitCode,
        },
      );
      return ApiResult.success(
        RealApiMapper.normalizeSignatureImagesResponse(res.data),
      );
    } catch (e) {
      return _handleError(e);
    }
  }

  // ── 4. POST /Wareddocs  body: { unitDeptCode, FROM_DATE, TO_DATE } ──
  @override
  Future<ApiResult<Map<String, dynamic>>> getWaredDocuments(
    String token, {
    String? fromDate,
    String? toDate,
  }) async {
    try {
      final ctx = await _readLoginContext();
      if (ctx == null) {
        return ApiResult.failure('بيانات المستخدم غير متوفرة لجلب الوارد');
      }

      final range = RealApiMapper.resolveWaredDateRange(
        fromDate: fromDate,
        toDate: toDate,
      );

      return _postDocumentList(
        'Wareddocs',
        _waredDocsRequestBody(
          unitDeptCode: ctx['branch_code']?.toString() ?? '',
          fromDate: range.from,
          toDate: range.to,
        ),
      );
    } catch (e) {
      return _handleError(e);
    }
  }

  // ── 4b. POST /Wareddocsalldocstaklef  body: { unitDeptCode, FROM_DATE, TO_DATE } ──
  @override
  Future<ApiResult<Map<String, dynamic>>> getWaredNoBriefingDocuments(
    String token, {
    String? fromDate,
    String? toDate,
  }) async {
    try {
      final ctx = await _readLoginContext();
      if (ctx == null) {
        return ApiResult.failure('بيانات المستخدم غير متوفرة لجلب الوارد');
      }

      final range = RealApiMapper.resolveWaredDateRange(
        fromDate: fromDate,
        toDate: toDate,
      );

      return _postDocumentList(
        'Wareddocsalldocstaklef',
        _waredDocsRequestBody(
          unitDeptCode: ctx['branch_code']?.toString() ?? '',
          fromDate: range.from,
          toDate: range.to,
        ),
      );
    } catch (e) {
      return _handleError(e);
    }
  }

  // ── 4c. POST /Allwareddocs  body: { unitDeptCode, FROM_DATE, TO_DATE } ──
  @override
  Future<ApiResult<Map<String, dynamic>>> getWaredArchiveDocuments(
    String token, {
    String? fromDate,
    String? toDate,
  }) async {
    try {
      final ctx = await _readLoginContext();
      if (ctx == null) {
        return ApiResult.failure('بيانات المستخدم غير متوفرة لجلب الوارد');
      }

      final range = RealApiMapper.resolveWaredDateRange(
        fromDate: fromDate,
        toDate: toDate,
      );

      return _postDocumentList(
        'Allwareddocs',
        _waredDocsRequestBody(
          unitDeptCode: ctx['branch_code']?.toString() ?? '',
          fromDate: range.from,
          toDate: range.to,
        ),
      );
    } catch (e) {
      return _handleError(e);
    }
  }

  // ── 5. POST /GETFILES/{doc_id}/{mgr_level} ───────────────────
  @override
  Future<ApiResult<List<RemoteDocumentFile>>> getDocumentFiles(
    String token,
    String docId,
  ) async {
    try {
      final encodedId = Uri.encodeComponent(docId);
      final mgrLevel = await _readMgrLevelForGetFiles();
      final res = await DioHelper.post(
        'GETFILES/$encodedId/$mgrLevel',
        options: Options(
          receiveTimeout: AppConfig.fileDownloadReceiveTimeout,
          sendTimeout: AppConfig.connectTimeout,
        ),
      );
      final files =
          RealApiMapper.normalizeGetFilesResponse(res.data, docId);
      final hasMain = files.any((f) => f.isMain && f.bytes.isNotEmpty);
      if (!hasMain) {
        return ApiResult.failure('ملف المكاتبة غير موجود');
      }
      return ApiResult.success(files);
    } catch (e) {
      return _handleError(e);
    }
  }

  /// مستوى المدير للمستخدم الحالي — يُضاف في مسار GETFILES.
  Future<String> _readMgrLevelForGetFiles() async {
    final prefs = Get.find<MyServices>();
    final fromPrefs = RealApiMapper.normalizeNumericId(
      prefs.sharedPreferences.getString('mgr_level'),
    );
    if (fromPrefs.isNotEmpty) return fromPrefs;

    final ctx = await _readLoginContext();
    final fromLogin = RealApiMapper.normalizeNumericId(ctx?['mgr_level']);
    if (fromLogin.isNotEmpty) return fromLogin;

    return '';
  }

  @override
  Future<ApiResult<List<int>>> getDocumentFile(
      String token, String docId) async {
    final result = await getDocumentFiles(token, docId);
    return result.when(
      success: (files) {
        for (final file in files) {
          if (file.isMain && file.bytes.isNotEmpty) {
            return ApiResult.success(file.bytes);
          }
        }
        return ApiResult.failure('ملف المكاتبة غير موجود');
      },
      failure: (error) => ApiResult.failure(error),
    );
  }

  // ── 5b. GET /wared/documents/{doc_id}/file (legacy alias) ────
  @override
  Future<ApiResult<List<int>>> getWaredDocumentFile(
          String token, String docId) =>
      getDocumentFile(token, docId);

  // ── 6. PATCH /wared/documents/{doc_id} ───────────────────────
  @override
  Future<ApiResult<Map<String, dynamic>>> patchWaredDocument(
    String token,
    String docId,
    Map<String, dynamic> body,
  ) async {
    try {
      final res = await DioHelper.patch(
        'wared/documents/$docId',
        data: body,
      );
      return ApiResult.success(Map<String, dynamic>.from(res.data));
    } catch (e) {
      return _handleError(e);
    }
  }

  // ── 7. POST /Saderdocs  body: { unitDeptCode, FROM_DATE, TO_DATE } ──
  @override
  Future<ApiResult<Map<String, dynamic>>> getSaderDocuments(
    String token, {
    String? fromDate,
    String? toDate,
  }) async {
    try {
      final ctx = await _readSaderContext();
      if (ctx == null) {
        return ApiResult.failure('بيانات المستخدم غير متوفرة لجلب الصادر');
      }

      final range = RealApiMapper.resolveSaderDateRange(
        fromDate: fromDate,
        toDate: toDate,
      );

      return _postDocumentList(
        'Saderdocs',
        {
          'unitDeptCode': ctx['unit_code'],
          'FROM_DATE': range.from,
          'TO_DATE': range.to,
        },
      );
    } catch (e) {
      return _handleError(e);
    }
  }

  // ── 7b. POST /AllSaderDocs  body: { unitDeptCode, FROM_DATE, TO_DATE } ──
  @override
  Future<ApiResult<Map<String, dynamic>>> getSaderArchiveDocuments(
    String token, {
    String? fromDate,
    String? toDate,
  }) async {
    try {
      final ctx = await _readSaderContext();
      if (ctx == null) {
        return ApiResult.failure('بيانات المستخدم غير متوفرة لجلب الصادر');
      }

      final range = RealApiMapper.resolveSaderDateRange(
        fromDate: fromDate,
        toDate: toDate,
      );

      return _postDocumentList(
        'AllSaderDocs',
        {
          'unitDeptCode': ctx['unit_code'],
          'FROM_DATE': range.from,
          'TO_DATE': range.to,
        },
      );
    } catch (e) {
      return _handleError(e);
    }
  }

  Future<Map<String, String>?> _readSaderContext() async {
    final prefs = Get.find<MyServices>();
    final loginUserJson = prefs.sharedPreferences.getString('login_user');
    if (loginUserJson == null || loginUserJson.isEmpty) return null;

    var loginUser = Map<String, dynamic>.from(
      jsonDecode(loginUserJson) as Map,
    );

    if (RealApiMapper.normalizeNumericId(loginUser['sader_unit_code']).isEmpty &&
        RealApiMapper.normalizeNumericId(loginUser['calc_tnz_unit_code']).isEmpty &&
        RealApiMapper.normalizeNumericId(loginUser['hia_unit_code']).isEmpty) {
      try {
        final defResult = await getDefinition('');
        if (defResult.isSuccess && defResult.data != null) {
          final unitInfo = RealApiMapper.firstMap(defResult.data!['UNITINFO']);
          final calcTnz = RealApiMapper.normalizeNumericId(
            unitInfo?['CALC_TNZ_UNIT_CODE'],
          );
          final hia = RealApiMapper.normalizeNumericId(
            unitInfo?['HIA_UNIT_CODE'] ?? unitInfo?['BRANCH_NO'],
          );
          final saderUnit = calcTnz.isNotEmpty ? calcTnz : hia;
          if (saderUnit.isNotEmpty) {
            loginUser['calc_tnz_unit_code'] = calcTnz;
            loginUser['hia_unit_code'] = hia;
            loginUser['sader_unit_code'] = saderUnit;
            await prefs.sharedPreferences.setString(
              'login_user',
              jsonEncode(loginUser),
            );
          }
        }
      } catch (_) {}
    }

    return RealApiMapper.readSaderApiContext(loginUser);
  }

  Future<Map<String, String>?> _readLoginContext() async {
    final prefs = Get.find<MyServices>();
    final loginUserJson = prefs.sharedPreferences.getString('login_user');
    if (loginUserJson == null || loginUserJson.isEmpty) return null;

    final loginUser = Map<String, dynamic>.from(
      jsonDecode(loginUserJson) as Map,
    );
    return RealApiMapper.readLoginUserContext(loginUser);
  }

  // ── 8. GET /sader/documents/{doc_id}/file (legacy alias) ─────
  @override
  Future<ApiResult<List<int>>> getSaderDocumentFile(
          String token, String docId) =>
      getDocumentFile(token, docId);

  // ── 9. PATCH /sader/documents/{doc_id}/confirm ───────────────
  @override
  Future<ApiResult<Map<String, dynamic>>> confirmSaderDocument(
    String token,
    String docId,
    Map<String, dynamic> body,
  ) async {
    try {
      final res = await DioHelper.patch(
        'sader/documents/$docId/confirm',
        data: body,
      );
      return ApiResult.success(Map<String, dynamic>.from(res.data));
    } catch (e) {
      return _handleError(e);
    }
  }

  // ── 10. POST /addDecisionFN ───────────────────────────────────
  @override
  Future<ApiResult<Map<String, dynamic>>> addDecision({
    required String name,
    required String depCode,
  }) async {
    try {
      final res = await DioHelper.post(
        'addDecisionFN',
        data: {
          'DCSN_STMT_NAME': name,
          'DEP_CODE': depCode,
        },
      );
      return ApiResult.success(_normalizeMutationResponse(res.data));
    } catch (e) {
      return _handleError(e);
    }
  }

  // ── 11. POST /deleteDecisionFN ────────────────────────────────
  @override
  Future<ApiResult<Map<String, dynamic>>> deleteDecision({
    required String code,
  }) async {
    try {
      final res = await DioHelper.post(
        'deleteDecisionFN',
        data: {
          'DCSN_STMT_CODE': code,
        },
      );
      return ApiResult.success(_normalizeMutationResponse(res.data));
    } catch (e) {
      return _handleError(e);
    }
  }

  // ── 12. POST /getComments ─────────────────────────────────────
  @override
  Future<ApiResult<List<Map<String, dynamic>>>> getArchiveComments({
    required String docId,
    required String dep,
  }) async {
    try {
      final res = await DioHelper.post(
        'getComments',
        data: {
          'DOC_ID': docId,
          'dep': dep,
          'message': '',
        },
      );
      return ApiResult.success(
        RealApiMapper.normalizeArchiveCommentsResponse(res.data),
      );
    } catch (e) {
      return _handleError(e);
    }
  }

  // ── 13. POST /saveComments ────────────────────────────────────
  @override
  Future<ApiResult<String>> saveArchiveComment({
    required String docId,
    required String dep,
    required String message,
  }) async {
    try {
      final res = await DioHelper.post(
        'saveComments',
        data: {
          'DOC_ID': docId,
          'dep': dep,
          'message': message,
        },
      );
      final root = res.data is Map
          ? Map<String, dynamic>.from(res.data as Map)
          : <String, dynamic>{};
      final status = root['statusCode'];
      final ok = status == null ||
          status == 200 ||
          status == 200.0 ||
          status.toString() == '200';
      if (!ok) {
        return ApiResult.failure(
          root['message']?.toString() ?? 'فشل تسجيل الملاحظة',
        );
      }
      return ApiResult.success(
        root['message']?.toString() ?? 'تم تسجيل الملاحظات',
      );
    } catch (e) {
      return _handleError(e);
    }
  }

  Map<String, dynamic> _normalizeMutationResponse(dynamic raw) {
    if (raw is Map) {
      return Map<String, dynamic>.from(raw);
    }
    return {'data': raw};
  }
}
