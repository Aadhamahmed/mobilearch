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
import '../commitments/commitment.dart';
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
    Map<String, dynamic> body, {
    bool logConsole = false,
    Duration? receiveTimeout,
  }) async {
    if (logConsole) {
      print('[AMANA-NO-BRIEFING] REQUEST POST /$path');
      print(const JsonEncoder.withIndent('  ').convert(body));
    }
    try {
      final res = await DioHelper.post(
        path,
        data: body,
        options: Options(
          validateStatus: _documentValidateStatus,
          receiveTimeout: receiveTimeout,
        ),
      );

      if (logConsole) {
        print('[AMANA-NO-BRIEFING] RESPONSE HTTP ${res.statusCode}');
        print(_consoleBody(res.data));
      }

      if (res.statusCode == 200) {
        return ApiResult.success(
          RealApiMapper.normalizeDocumentsResponse(res.data),
        );
      }

      if (!logConsole) {
        print('⚠️ [API] HTTP ${res.statusCode} on POST $path body=${res.data}');
      }

      if (res.data is Map) {
        final dataMap = res.data as Map;
        final inner = dataMap['data'] ?? dataMap['Data'] ?? dataMap;
        if (inner is Map && (inner['DOCS'] is List || inner['docs'] is List)) {
          return ApiResult.success(
            RealApiMapper.normalizeDocumentsResponse(res.data),
          );
        }
      }

      if (res.statusCode == 500 || res.statusCode == 404) {
        return ApiResult.success(<String, dynamic>{
          'DOCS': [],
          'DISTRIBUTIONSDOCS': [],
        });
      }

      final errorMsg = (res.data is Map)
          ? ((res.data as Map)['Message'] ?? (res.data as Map)['message'])?.toString()
          : null;
      return ApiResult.failure(errorMsg ?? 'خطأ من السيرفر (${res.statusCode})');
    } catch (e) {
      if (logConsole) {
        print('[AMANA-NO-BRIEFING] RESPONSE ERROR $e');
      }
      return _handleError(e);
    }
  }

  String _consoleBody(Object? data) {
    try {
      if (data is Map || data is List) {
        final sanitized = _sanitizeForLog(data);
        return const JsonEncoder.withIndent('  ').convert(sanitized);
      }
      return data?.toString() ?? 'null';
    } catch (_) {
      return data?.toString() ?? 'null';
    }
  }

  dynamic _sanitizeForLog(dynamic data) {
    if (data is Map) {
      return data.map((key, value) {
        if (value is String && value.length > 80) {
          final k = key.toString().toLowerCase();
          if (k.contains('base64') || k.contains('dataurl') || value.startsWith('data:')) {
            return MapEntry(key, '<Base64 data: ${(value.length / 1024).toStringAsFixed(1)} KB>');
          }
        }
        return MapEntry(key, _sanitizeForLog(value));
      });
    } else if (data is List) {
      return data.map(_sanitizeForLog).toList();
    }
    return data;
  }

  static const String etgahFaraaPath = 'etgahfaraa';

  static Map<String, dynamic> buildEtgahFaraaRequestBody({
    required String unitDeptCode,
    required String fromDate,
    required String toDate,
  }) =>
      {
        'unitDeptCode': unitDeptCode,
        'FROM_DATE': fromDate,
        'TO_DATE': toDate,
      };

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

      return await _postDocumentList(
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

      return await _postDocumentList(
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

  // ── 4b2. POST /Wareddocsalldocstaklefamana  body: { unitDeptCode, FROM_DATE, TO_DATE } ──
  @override
  Future<ApiResult<Map<String, dynamic>>> getWaredNoBriefingAmanaDocuments(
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

      return await _postDocumentList(
        'Wareddocsalldocstaklefamana',
        _waredDocsRequestBody(
          unitDeptCode: ctx['branch_code']?.toString() ?? '',
          fromDate: range.from,
          toDate: range.to,
        ),
        logConsole: true,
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

      return await _postDocumentList(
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

  // ── 4d. POST /etgahfaraa  body: { unitDeptCode, FROM_DATE, TO_DATE } ──
  @override
  Future<ApiResult<Map<String, dynamic>>> getWaredDirectionBranchDocuments(
    String token, {
    String? fromDate,
    String? toDate,
  }) async {
    try {
      final branchCode = await _resolveUserBranchCode();
      if (branchCode.isEmpty) {
        return ApiResult.failure(
          'بيانات الفرع غير متوفرة لجلب وارد الاتجاه/الفرع',
        );
      }

      final range = RealApiMapper.resolveEtgahFaraaDateRange(
        fromDate: fromDate,
        toDate: toDate,
      );

      final body = buildEtgahFaraaRequestBody(
        unitDeptCode: branchCode,
        fromDate: range.from,
        toDate: range.to,
      );

      print(
        '🔄 [ETGAH-FARAA] POST $etgahFaraaPath '
        '(unitDeptCode=$branchCode, FROM_DATE=${range.from}, TO_DATE=${range.to})',
      );

      return await _postDocumentList(etgahFaraaPath, body);
    } catch (e) {
      return _handleError(e);
    }
  }

  /// استخراج رقم الفرع (`branch_code`) للمستخدم المسجّل دخولاً.
  Future<String> _resolveUserBranchCode() async {
    final ctx = await _readLoginContext();
    final fromCtx = RealApiMapper.normalizeNumericId(ctx?['branch_code']);
    if (fromCtx.isNotEmpty) return fromCtx;

    try {
      final prefs = Get.find<MyServices>().sharedPreferences;
      for (final key in const ['login_user', 'user_data']) {
        final raw = prefs.getString(key);
        if (raw == null || raw.isEmpty) continue;
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final branch = RealApiMapper.normalizeNumericId(
            decoded['branch_code'] ??
                decoded['BRANCH_CODE'] ??
                decoded['BRANCH_NO'],
          );
          if (branch.isNotEmpty) return branch;
        }
      }
    } catch (_) {}

    try {
      final rows = await SqlDb().readData(
        'SELECT branch_code FROM users WHERE role = 3 LIMIT 1',
      );
      if (rows.isNotEmpty) {
        final branch =
            RealApiMapper.normalizeNumericId(rows.first['branch_code']);
        if (branch.isNotEmpty) return branch;
      }
    } catch (_) {}

    return '';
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

  @override
  Future<ApiResult<List<RemoteDocumentFile>>> getMoaydatFiles(
    String token,
    String docId,
  ) async {
    try {
      final encodedId = Uri.encodeComponent(docId);
      final res = await DioHelper.post(
        'GETMO2YDAT/$encodedId',
        options: Options(
          receiveTimeout: AppConfig.fileDownloadReceiveTimeout,
          sendTimeout: AppConfig.connectTimeout,
        ),
      );
      return ApiResult.success(
        RealApiMapper.normalizeMoaydatResponse(res.data, docId),
      );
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
    if (fromPrefs == '1' || fromPrefs == '2') return fromPrefs;

    final ctx = await _readLoginContext();
    final fromLogin = RealApiMapper.normalizeNumericId(ctx?['mgr_level']);
    if (fromLogin == '1' || fromLogin == '2') return fromLogin;

    // لباقي المستخدمين والضباط (غير القيادة) — مسار GETFILES/{doc_id}/{mgr_level}
    // يتطلب قيمة صريحة ('1' أو '2')، والافتراضي '1' لجلب النسخة المعتمدة دون كسر الـ endpoint.
    return '1';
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

  // ── 6b. POST /Sendtomgr ──────────────────────────────────────
  @override
  Future<ApiResult<Map<String, dynamic>>> sendToManager(
    Map<String, dynamic> body,
  ) async {
    try {
      final res = await DioHelper.post(
        'Sendtomgr',
        data: body,
        options: Options(contentType: Headers.jsonContentType),
      );
      if (res.data is Map<String, dynamic>) {
        return ApiResult.success(res.data as Map<String, dynamic>);
      }
      return ApiResult.success({'data': res.data});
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

      return await _postDocumentList(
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

      return await _postAllSaderDocs(
        unitCode: ctx['unit_code']!,
        fromDate: range.from,
        toDate: range.to,
      );
    } catch (e) {
      return _handleError(e);
    }
  }

  Future<ApiResult<Map<String, dynamic>>> _postAllSaderDocs({
    required String unitCode,
    required String fromDate,
    required String toDate,
  }) {
    return _postDocumentList(
      'AllSaderDocs',
      {
        'unitDeptCode': unitCode,
        'FROM_DATE': fromDate,
        'TO_DATE': toDate,
      },
    );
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

  // ── 14. POST الإحصائيات (5 Endpoints منفصلة) ─────────────────
  Future<ApiResult<dynamic>> _postStatsEndpoint(
    String endpoint, {
    required String branchNo,
    required String fromDate,
    required String toDate,
    required String calcTnzUnitCode,
    required String mgrLevel,
  }) async {
    final body = {
      'branch_no': branchNo,
      'FROM_DATE': fromDate,
      'TO_DATE': toDate,
      'CALC_TNZ_UNIT_CODE': calcTnzUnitCode,
      'mgr_level': mgrLevel,
    };
    print('[STATS-API] REQUEST POST /$endpoint');
    print(const JsonEncoder.withIndent('  ').convert(body));
    try {
      final res = await DioHelper.post(
        endpoint,
        data: body,
        options: Options(validateStatus: _documentValidateStatus),
      );
      print('[STATS-API] RESPONSE $endpoint HTTP ${res.statusCode}');
      print(_consoleBody(res.data));
      if (res.statusCode == 200) {
        return ApiResult.success(res.data);
      }
      return ApiResult.failure('خطأ من السيرفر (${res.statusCode})');
    } catch (e) {
      print('[STATS-API] RESPONSE $endpoint ERROR $e');
      return _handleError(e);
    }
  }

  @override
  Future<ApiResult<dynamic>> getAllWaredCount({
    required String branchNo,
    required String fromDate,
    required String toDate,
    required String calcTnzUnitCode,
    required String mgrLevel,
  }) =>
      _postStatsEndpoint(
        'ALLWAREDCOUNT',
        branchNo: branchNo,
        fromDate: fromDate,
        toDate: toDate,
        calcTnzUnitCode: calcTnzUnitCode,
        mgrLevel: mgrLevel,
      );

  @override
  Future<ApiResult<dynamic>> getAllSaderCount({
    required String branchNo,
    required String fromDate,
    required String toDate,
    required String calcTnzUnitCode,
    required String mgrLevel,
  }) =>
      _postStatsEndpoint(
        'ALLSADERCOUNT',
        branchNo: branchNo,
        fromDate: fromDate,
        toDate: toDate,
        calcTnzUnitCode: calcTnzUnitCode,
        mgrLevel: mgrLevel,
      );

  @override
  Future<ApiResult<dynamic>> getAllWaredPersonCount({
    required String branchNo,
    required String fromDate,
    required String toDate,
    required String calcTnzUnitCode,
    required String mgrLevel,
  }) =>
      _postStatsEndpoint(
        'ALLWAREDPERSONCOUNT',
        branchNo: branchNo,
        fromDate: fromDate,
        toDate: toDate,
        calcTnzUnitCode: calcTnzUnitCode,
        mgrLevel: mgrLevel,
      );

  @override
  Future<ApiResult<dynamic>> getSaderPersonCount({
    required String branchNo,
    required String fromDate,
    required String toDate,
    required String calcTnzUnitCode,
    required String mgrLevel,
  }) =>
      _postStatsEndpoint(
        'SADERPERSONCOUNT',
        branchNo: branchNo,
        fromDate: fromDate,
        toDate: toDate,
        calcTnzUnitCode: calcTnzUnitCode,
        mgrLevel: mgrLevel,
      );

  @override
  Future<ApiResult<dynamic>> getTaklefsDashboard({
    required String branchNo,
    required String fromDate,
    required String toDate,
    required String calcTnzUnitCode,
    required String mgrLevel,
  }) =>
      _postStatsEndpoint(
        'taklefsdashboard',
        branchNo: branchNo,
        fromDate: fromDate,
        toDate: toDate,
        calcTnzUnitCode: calcTnzUnitCode,
        mgrLevel: mgrLevel,
      );

  @override
  Future<ApiResult<dynamic>> getTaklefTabletDashboard({
    required String branchNo,
    required String fromDate,
    required String toDate,
    required String calcTnzUnitCode,
    required String mgrLevel,
  }) =>
      getTaklefsDashboard(
        branchNo: branchNo,
        fromDate: fromDate,
        toDate: toDate,
        calcTnzUnitCode: calcTnzUnitCode,
        mgrLevel: mgrLevel,
      );

  // ── 15. POST /getcalenderdata_tablet_all ──────────────────────
  @override
  Future<ApiResult<List<Commitment>>> getCalendarCommitments({
    required String branchNo,
    required String calcTnzUnitCode,
  }) async {
    final body = {
      'branch_no': branchNo,
      'CALC_TNZ_UNIT_CODE': calcTnzUnitCode,
    };
    final sw = Stopwatch()..start();
    print('════════════════════ [COMMITMENTS API REQUEST] ════════════════════');
    print('🚀 URL: ${AppConfig.baseUrl}getcalenderdata_tablet_all');
    print('📦 Body: ${const JsonEncoder.withIndent('  ').convert(body)}');
    print('⏳ جاري انتظار استجابة السيرفر...');
    print('═══════════════════════════════════════════════════════════════════');
    try {
      final res = await DioHelper.post(
        'getcalenderdata_tablet_all',
        data: body,
        options: Options(
          validateStatus: _documentValidateStatus,
          sendTimeout: const Duration(seconds: 60),
          receiveTimeout: const Duration(seconds: 60),
        ),
      );
      sw.stop();
      print('════════════════════ [COMMITMENTS API RESPONSE (${sw.elapsedMilliseconds}ms)] ════════════════════');
      print('📥 Status Code: ${res.statusCode}');
      print('📄 Response Body: ${_consoleBody(res.data)}');
      print('════════════════════════════════════════════════════════════════════');
      if (res.statusCode == 200) {
        return ApiResult.success(Commitment.parseApi(res.data));
      }
      return ApiResult.failure('خطأ من السيرفر (${res.statusCode})');
    } catch (e) {
      sw.stop();
      print('════════════════════ [COMMITMENTS API ERROR (${sw.elapsedMilliseconds}ms)] ════════════════════');
      print('🚨 Error: $e');
      if (e is DioException) {
        print('🚨 Type: ${e.type}');
        print('🚨 Message: ${e.message}');
        print('🚨 Status: ${e.response?.statusCode}');
      }
      print('═══════════════════════════════════════════════════════════════════');
      return _handleError(e);
    }
  }

  // ── 16. POST /GetWaredActiveAds (الإعلانات النشطة) ─────────────
  @override
  Future<ApiResult<dynamic>> getWaredActiveAds({
    required String depCode,
    required String mgrLevel,
  }) async {
    final body = {
      'depCode': depCode,
      'mgrLevel': mgrLevel,
    };
    print('[ADS] 📤 POST GetWaredActiveAds -> $body');
    try {
      final res = await DioHelper.post(
        'GetWaredActiveAds',
        data: body,
        options: Options(
          validateStatus: _acceptAnyHttpStatus,
          receiveTimeout: const Duration(seconds: 60),
          sendTimeout: const Duration(seconds: 30),
        ),
      );
      print('[ADS] 📥 GetWaredActiveAds status: ${res.statusCode} type=${res.data.runtimeType}');
      if (res.statusCode == 200) {
        if (res.data is Map) {
          print('[ADS] 📥 keys=${(res.data as Map).keys.toList()}');
        } else if (res.data is List) {
          print('[ADS] 📥 list length=${(res.data as List).length}');
        }
        return ApiResult.success(res.data);
      }
      print('[ADS] ❌ GetWaredActiveAds body:\n${_consoleBody(res.data)}');
      return ApiResult.failure('خطأ من السيرفر (${res.statusCode})');
    } catch (e) {
      print('[ADS] ❌ GetWaredActiveAds error: $e');
      if (e is DioException) {
        print('[ADS] ❌ status: ${e.response?.statusCode}');
        print('[ADS] ❌ body:\n${_consoleBody(e.response?.data)}');
      }
      return _handleError(e);
    }
  }

  // ── 17. POST /get_doc_timeline (مسار التوزيع للمكاتبة) ──────────
  @override
  Future<ApiResult<dynamic>> getDocTimeline({
    required String calcTnzUnitCode,
    required String docId,
  }) async {
    final body = {
      'CALC_TNZ_UNIT_CODE': calcTnzUnitCode,
      'DOC_ID': docId,
    };
    final sw = Stopwatch()..start();
    print('════════════════════ [DOC TIMELINE API REQUEST] ════════════════════');
    print('🚀 URL: ${AppConfig.baseUrl}get_doc_timeline');
    print('📦 Body: ${const JsonEncoder.withIndent('  ').convert(body)}');
    try {
      final res = await DioHelper.post(
        'get_doc_timeline',
        data: body,
        options: Options(
          validateStatus: _acceptAnyHttpStatus,
          receiveTimeout: const Duration(seconds: 45),
          sendTimeout: const Duration(seconds: 30),
        ),
      );
      sw.stop();
      print(
          '════════════════════ [DOC TIMELINE API RESPONSE (${sw.elapsedMilliseconds}ms)] ════════════════════');
      print('📥 Status Code: ${res.statusCode}');
      _printFullJson('📄 [DOC TIMELINE FULL JSON]', res.data);
      print(
          '════════════════════════════════════════════════════════════════════');
      if (res.statusCode == 200) {
        return ApiResult.success(res.data);
      }
      final errorMsg = (res.data is Map)
          ? ((res.data as Map)['Message'] ?? (res.data as Map)['message'])
              ?.toString()
          : null;
      return ApiResult.failure(errorMsg ?? 'خطأ من السيرفر (${res.statusCode})');
    } catch (e) {
      sw.stop();
      print(
          '════════════════════ [DOC TIMELINE API ERROR (${sw.elapsedMilliseconds}ms)] ════════════════════');
      print('🚨 Error: $e');
      if (e is DioException) {
        print('🚨 Type: ${e.type} | Status: ${e.response?.statusCode}');
      }
      print(
          '════════════════════════════════════════════════════════════════════');
      return _handleError(e);
    }
  }

  /// يطبع كامل الـ JSON سطراً بسطر لتفادي قصّ Android logcat عند ~1024 بايت.
  void _printFullJson(String header, dynamic data) {
    print(header);
    String formatted;
    try {
      formatted = const JsonEncoder.withIndent('  ').convert(data);
    } catch (_) {
      formatted = data.toString();
    }
    for (final line in formatted.split('\n')) {
      if (line.length <= 700) {
        print(line);
      } else {
        for (var i = 0; i < line.length; i += 700) {
          final end = (i + 700 < line.length) ? i + 700 : line.length;
          print(line.substring(i, end));
        }
      }
    }
  }
}


