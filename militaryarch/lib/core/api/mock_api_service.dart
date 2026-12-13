import '../commitments/commitment.dart';
import 'api_result.dart';
import 'i_api_service.dart';
import 'remote_document_file.dart';

/// بيانات تجريبية تُحاكي الـ backend بالكامل حسب API_CONTRACTS.md
/// لا يوجد فيها أي HTTP calls — تعمل بدون سيرفر
class MockApiService implements IApiService {
  // تأخير اصطناعي يُحاكي زمن الـ network
  Future<void> _delay([int ms = 700]) =>
      Future.delayed(Duration(milliseconds: ms));

  // ── 1. POST /auth/login ──────────────────────────────────────
  @override
  Future<ApiResult<Map<String, dynamic>>> login(
    String username,
    String password,
  ) async {
    await _delay();

    const users = {
      'admin': {'role': 1, 'photo': 'admin.png', 'display_name': 'مدير النظام'},
      'office': {'role': 2, 'photo': 'office.png', 'display_name': 'مستخدم المتابعة'},
      'com': {'role': 3, 'photo': 'commandor.png', 'display_name': 'القائد'},
    };

    if (!users.containsKey(username)) {
      return ApiResult.failure('اسم المستخدم أو كلمة المرور غير صحيحة');
    }

    final user = users[username]!;
    return ApiResult.success({
      'success': true,
      'token': 'mock-token-$username-abc123',
      'user': {
        'nid': '12345678912346',
        'display_name': user['display_name'],
        'username': username,
        'rank_id': '8',
        'photo_path': user['photo'],
        'job_name': 'وظيفة تجريبية',
        'role': user['role'],
        'biometric_login': 0,
        'unit_name': 'وحدة تجريبية',
        'unit_logo_path': 'unitlogo.png',
        'last_login': '22/04/2026',
        'branch_code': user['role'] == 3 ? 'B001' : null,
        'mgr_level': '1',
      },
    });
  }

  // ── 2. GET /definition ───────────────────────────────────────
  @override
  Future<ApiResult<Map<String, dynamic>>> getDefinition(String token) async {
    await _delay();
    return ApiResult.success({
      'USERINFO': {
        'NID': '12345678912346',
        'USER_NAME': 'com',
        'USER_ACTIVATION': true,
        'BRANCH_NO': 'B001',
        'BRANCH_NAME': 'الفرع الأول',
        'JOB_TYPE_NO': 'J01',
        'JOB_NAME': 'قائد',
        'RANK_NO': '8',
        'RANK_NAME': 'لواء',
        'OFF_NAME': 'اسم القائد التجريبي',
        'MGR_LEVEL': '1',
      },
      'UNITINFO': {
        'HIA_UNIT_CODE': 'U001',
        'CALC_TNZ_UNIT_CODE': 'U001',
        'BRANCH_NO': 'B001',
        'BRANCH_NAME': 'الفرع الأول',
      },
      'OFFICERS': [
        {
          'NID': '11111111111111',
          'OFF_NAME': 'الضابط الأول',
          'RANK_NO': '5',
          'BRANCH_NO': 'B001',
          'BRANCH_NAME': 'الفرع الأول',
          'IS_COMM': 'false',
        },
        {
          'NID': '22222222222222',
          'OFF_NAME': 'الضابط الثاني',
          'RANK_NO': '3',
          'BRANCH_NO': 'B002',
          'BRANCH_NAME': 'الفرع الثاني',
          'IS_COMM': 'false',
        },
      ],
      'BRANCHES': [
        {
          'BRANCH_NO': 'B001',
          'BRANCH_NAME': 'الفرع الأول',
          'CIV_ID_CARD_NO': '11111111111111',
          'IS_MAIN_BRANCH': 1,
        },
        {
          'BRANCH_NO': 'B002',
          'BRANCH_NAME': 'الفرع الثاني',
          'CIV_ID_CARD_NO': '22222222222222',
          'IS_MAIN_BRANCH': 0,
        },
      ],
      'TOPLEVELS': [
        {'CIV_ID_CARD_NO': '33333333333333', 'OFF_NAME': 'المسؤول الأعلى'},
      ],
      'SIGNATURES': [
        {'SIGNATURE_NAME': 'توقيع المدير', 'SIGNATURE_ID': 1},
        {'SIGNATURE_NAME': 'توقيع النائب', 'SIGNATURE_ID': 2},
      ],
      'TASHERAT': [
        {'DCSN_STMT_CODE': 'T01', 'DCSN_STMT_NAME': 'للتنفيذ'},
        {'DCSN_STMT_CODE': 'T02', 'DCSN_STMT_NAME': 'للعلم والإحاطة'},
        {'DCSN_STMT_CODE': 'T03', 'DCSN_STMT_NAME': 'للدراسة والرأي'},
      ],
    });
  }

  // ── 3. GET /definition/signatures/{id}/image ─────────────────
  @override
  Future<ApiResult<List<int>>> getSignatureImage(
      String token, int signatureId) async {
    await _delay(300);
    // يرجع قائمة فارغة — في الـ real سيُرجع bytes الصورة
    return ApiResult.success([]);
  }

  // ── 3b. POST /Getsignatureimages ─────────────────────────────
  @override
  Future<ApiResult<List<Map<String, String>>>> getSignatureImages(
    String token, {
    required String nationalId,
    required String unitCode,
  }) async {
    await _delay(300);
    return ApiResult.success([]);
  }

  // ── 4. GET /wared/documents ───────────────────────────────────
  @override
  Future<ApiResult<Map<String, dynamic>>> getWaredDocuments(
    String token, {
    String? fromDate,
    String? toDate,
  }) async {
    await _delay();
    return ApiResult.success({
      'DOCS': [
        {
          'DOC_ID': 'WDOC001',
          'DOC_NUMBER': '2026/001',
          'DOC_TITLE': 'مكاتبة وارد تجريبية - الأولى',
          'DOC_DATE': '2026/04/20',
          'DOC_TIME': '09:00:00',
          'FROM_DEP_CODE': 'DEP01',
          'TO_DEP_CODE': 'B001',
          'FROM_DISRT_DEPT_CODE': 'DISRT01',
          'SEC_CODE': '1',
          'PRIORITY_CODE': '1',
          'MANAGER_NOTES': '',
          'DEPUTY_NOTES': '',
          'MGRFLAG': '0',
          'FROMMGRFLAG': '0',
          'DEBUTYFLAG': '0',
          'FROMDEPUTYFLAG': '0',
          'DOC_IN_NO': 'IN001',
          'ARC_FILE_CODE': 'ARC01',
        },
        {
          'DOC_ID': 'WDOC002',
          'DOC_NUMBER': '2026/002',
          'DOC_TITLE': 'مكاتبة وارد تجريبية - تم التأشير عليها',
          'DOC_DATE': '2026/04/22',
          'DOC_TIME': '11:30:00',
          'FROM_DEP_CODE': 'DEP02',
          'TO_DEP_CODE': 'B001',
          'FROM_DISRT_DEPT_CODE': 'DISRT01',
          'SEC_CODE': '1',
          'PRIORITY_CODE': '1',
          'MANAGER_NOTES': 'للتنفيذ',
          'DEPUTY_NOTES': '',
          'MGRFLAG': '1',
          'FROMMGRFLAG': '0',
          'DEBUTYFLAG': '0',
          'FROMDEPUTYFLAG': '0',
          'DOC_IN_NO': 'IN002',
          'ARC_FILE_CODE': 'ARC02',
        },
        {
          'DOC_ID': 'WDOC003',
          'DOC_NUMBER': '2026/003',
          'DOC_TITLE': 'مكاتبة وارد تجريبية - موزّعة',
          'DOC_DATE': '2026/04/21',
          'DOC_TIME': '14:00:00',
          'FROM_DEP_CODE': 'DEP01',
          'TO_DEP_CODE': 'B001',
          'FROM_DISRT_DEPT_CODE': 'DISRT01',
          'SEC_CODE': '1',
          'PRIORITY_CODE': '1',
          'MANAGER_NOTES': 'للعلم والإحاطة',
          'DEPUTY_NOTES': '',
          'MGRFLAG': '1',
          'FROMMGRFLAG': '0',
          'DEBUTYFLAG': '1',
          'FROMDEPUTYFLAG': '0',
          'DOC_IN_NO': 'IN003',
          'ARC_FILE_CODE': 'ARC01',
        },
      ],
      'DEPNAMEACC': [
        {'FROM_DEP_CODE': 'DEP01', 'DEP_NAME_ACC': 'الجهة الأولى'},
        {'FROM_DEP_CODE': 'DEP02', 'DEP_NAME_ACC': 'الجهة الثانية'},
      ],
      'DISRTDEPTNAMES': [
        {
          'FROM_DISRT_DEPT_CODE': 'DISRT01',
          'FROM_DISRT_DEPT_NAME': 'إدارة التوزيع',
        },
      ],
      'DISTRIBUTIONSDOCS': [
        {
          'DOC_ID': 'WDOC003',
          'PERSON_CODE_OPTIONAL': '11111111111111',
          'TO_DEP_CODE': 'B001',
          'DISTRIBUTION_NOTES': 'للتنفيذ فوراً',
          'PLANNED_FINISH_DATE': '2026-04-30',
          'PLANNED_FINISH_TIME': '12:00:00',
          'MAIN_FLAG': 1,
          'IS_MAIN_BRANCH': 1,
        },
      ],
      'RELATEDDOCS': [],
      'SUBS': [
        {'ARC_FILE_CODE': 'ARC01', 'ARC_FILE_NAME': 'ملف الموضوع الأول'},
        {'ARC_FILE_CODE': 'ARC02', 'ARC_FILE_NAME': 'ملف الموضوع الثاني'},
      ],
      'TASHERAT': [
        {'DCSN_STMT_CODE': 'T01', 'DCSN_STMT_NAME': 'للتنفيذ'},
        {'DCSN_STMT_CODE': 'T02', 'DCSN_STMT_NAME': 'للعلم والإحاطة'},
      ],
    });
  }

  // ── 4b. POST /Wareddocsalldocstaklef (وارد بدون إحاطة) ───────
  @override
  Future<ApiResult<Map<String, dynamic>>> getWaredNoBriefingDocuments(
    String token, {
    String? fromDate,
    String? toDate,
  }) async {
    await _delay();
    return ApiResult.success({
      'DOCS': [
        {
          'DOC_ID': 'WNB001',
          'DOC_NUMBER': '2026/101',
          'DOC_TITLE': 'وارد بدون إحاطة - تجريبي',
          'DOC_DATE': '2026/04/18',
          'DOC_TIME': '08:30:00',
          'FROM_DEP_CODE': 'DEP01',
          'TO_DEP_CODE': 'B001',
          'FROM_DISRT_DEPT_CODE': 'DISRT01',
          'SEC_CODE': '1',
          'PRIORITY_CODE': '1',
          'MANAGER_NOTES': '',
          'DEPUTY_NOTES': '',
          'MGRFLAG': '0',
          'FROMMGRFLAG': '0',
          'DEBUTYFLAG': '0',
          'FROMDEPUTYFLAG': '0',
          'DOC_IN_NO': 'IN101',
          'ARC_FILE_CODE': 'ARC01',
        },
      ],
      'DEPNAMEACC': [
        {'FROM_DEP_CODE': 'DEP01', 'DEP_NAME_ACC': 'الجهة الأولى'},
      ],
      'DISRTDEPTNAMES': [
        {
          'FROM_DISRT_DEPT_CODE': 'DISRT01',
          'FROM_DISRT_DEPT_NAME': 'إدارة التوزيع',
        },
      ],
      'DISTRIBUTIONSDOCS': [],
      'RELATEDDOCS': [],
      'SUBS': [
        {'ARC_FILE_CODE': 'ARC01', 'ARC_FILE_NAME': 'ملف الموضوع الأول'},
      ],
      'TASHERAT': [],
    });
  }

  // ── 4b2. POST /Wareddocsalldocstaklefamana (أمانة بدون إحاطة) ─
  @override
  Future<ApiResult<Map<String, dynamic>>> getWaredNoBriefingAmanaDocuments(
    String token, {
    String? fromDate,
    String? toDate,
  }) async {
    await _delay();
    return ApiResult.success({
      'DOCS': [
        {
          'DOC_ID': 'WNBA001',
          'DOC_NUMBER': '2026/151',
          'DOC_TITLE': 'أمانة بدون إحاطة - تجريبي',
          'DOC_DATE': '2026/04/18',
          'DOC_TIME': '09:00:00',
          'FROM_DEP_CODE': 'DEP01',
          'TO_DEP_CODE': 'B001',
          'FROM_DISRT_DEPT_CODE': 'DISRT01',
          'SEC_CODE': '1',
          'PRIORITY_CODE': '1',
          'MANAGER_NOTES': '',
          'DEPUTY_NOTES': '',
          'MGRFLAG': '0',
          'FROMMGRFLAG': '0',
          'DEBUTYFLAG': '0',
          'FROMDEPUTYFLAG': '0',
          'DOC_IN_NO': 'IN151',
          'ARC_FILE_CODE': 'ARC01',
        },
      ],
      'DEPNAMEACC': [
        {'FROM_DEP_CODE': 'DEP01', 'DEP_NAME_ACC': 'الجهة الأولى'},
      ],
      'DISRTDEPTNAMES': [
        {
          'FROM_DISRT_DEPT_CODE': 'DISRT01',
          'FROM_DISRT_DEPT_NAME': 'إدارة التوزيع',
        },
      ],
      'DISTRIBUTIONSDOCS': [],
      'RELATEDDOCS': [],
      'SUBS': [
        {'ARC_FILE_CODE': 'ARC01', 'ARC_FILE_NAME': 'ملف الموضوع الأول'},
      ],
      'TASHERAT': [],
    });
  }

  // ── 4c. POST /Allwareddocs (أرشيف الوارد) ────────────────────
  @override
  Future<ApiResult<Map<String, dynamic>>> getWaredArchiveDocuments(
    String token, {
    String? fromDate,
    String? toDate,
  }) async {
    await _delay();
    return ApiResult.success({
      'DOCS': [
        {
          'DOC_ID': 'WARC001',
          'DOC_NUMBER': '2025/501',
          'DOC_TITLE': 'أرشيف وارد - تجريبي',
          'DOC_DATE': '2025/12/10',
          'DOC_TIME': '10:00:00',
          'FROM_DEP_CODE': 'DEP02',
          'TO_DEP_CODE': 'B001',
          'FROM_DISRT_DEPT_CODE': 'DISRT01',
          'SEC_CODE': '1',
          'PRIORITY_CODE': '1',
          'MANAGER_NOTES': 'تمت المعالجة',
          'DEPUTY_NOTES': '',
          'MGRFLAG': '1',
          'FROMMGRFLAG': '0',
          'DEBUTYFLAG': '0',
          'FROMDEPUTYFLAG': '0',
          'DOC_IN_NO': 'IN501',
          'ARC_FILE_CODE': 'ARC02',
        },
      ],
      'DEPNAMEACC': [
        {'FROM_DEP_CODE': 'DEP02', 'DEP_NAME_ACC': 'الجهة الثانية'},
      ],
      'DISRTDEPTNAMES': [
        {
          'FROM_DISRT_DEPT_CODE': 'DISRT01',
          'FROM_DISRT_DEPT_NAME': 'إدارة التوزيع',
        },
      ],
      'DISTRIBUTIONSDOCS': [],
      'RELATEDDOCS': [],
      'SUBS': [
        {'ARC_FILE_CODE': 'ARC02', 'ARC_FILE_NAME': 'ملف الموضوع الثاني'},
      ],
      'TASHERAT': [],
    });
  }

  // ── 4d. POST /etgahfaraa (وارد اتجاه/الفرع) ──────────────────
  @override
  Future<ApiResult<Map<String, dynamic>>> getWaredDirectionBranchDocuments(
    String token, {
    String? fromDate,
    String? toDate,
  }) async {
    await _delay();
    return ApiResult.success({
      'DOCS': [
        {
          'DOC_ID': 'WDB001',
          'DOC_NUMBER': '2026/701',
          'DOC_TITLE': 'مكاتبة وارد اتجاه/الفرع - تجريبي',
          'DOC_DATE': '2026/11/23',
          'DOC_TIME': '11:15:00',
          'FROM_DEP_CODE': 'DEP01',
          'TO_DEP_CODE': 'B001',
          'FROM_DISRT_DEPT_CODE': 'DISRT01',
          'SEC_CODE': '1',
          'PRIORITY_CODE': '1',
          'MANAGER_NOTES': '',
          'DEPUTY_NOTES': '',
          'MGRFLAG': '0',
          'FROMMGRFLAG': '0',
          'DEBUTYFLAG': '0',
          'FROMDEPUTYFLAG': '0',
          'DOC_IN_NO': 'IN701',
          'ARC_FILE_CODE': 'ARC01',
        },
      ],
      'DEPNAMEACC': [
        {'FROM_DEP_CODE': 'DEP01', 'DEP_NAME_ACC': 'الجهة الأولى'},
      ],
      'DISRTDEPTNAMES': [
        {
          'FROM_DISRT_DEPT_CODE': 'DISRT01',
          'FROM_DISRT_DEPT_NAME': 'إدارة التوزيع',
        },
      ],
      'DISTRIBUTIONSDOCS': [],
      'RELATEDDOCS': [],
      'SUBS': [
        {'ARC_FILE_CODE': 'ARC01', 'ARC_FILE_NAME': 'ملف الموضوع الأول'},
      ],
      'TASHERAT': [],
    });
  }

  // ── 5. POST /GETFILES/{doc_id}/{mgr_level} ───────────────────
  @override
  Future<ApiResult<List<RemoteDocumentFile>>> getDocumentFiles(
    String token,
    String docId,
  ) async {
    await _delay(500);
    return ApiResult.success([]);
  }

  @override
  Future<ApiResult<List<RemoteDocumentFile>>> getMoaydatFiles(
    String token,
    String docId,
  ) async {
    await _delay(200);
    return ApiResult.success([]);
  }

  @override
  Future<ApiResult<List<int>>> getDocumentFile(
      String token, String docId) async {
    await _delay(500);
    return ApiResult.success([]);
  }

  // ── 5b. GET /wared/documents/{doc_id}/file (legacy alias) ───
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
    await _delay(400);
    return ApiResult.success({
      'success': true,
      'message': 'Document updated successfully',
    });
  }

  // ── 6b. POST /Sendtomgr ──────────────────────────────────────
  @override
  Future<ApiResult<Map<String, dynamic>>> sendToManager(
    Map<String, dynamic> body,
  ) async {
    await _delay(300);
    return ApiResult.success({
      'statusCode': 200,
      'message': 'تم إرسال المكاتبة للمدير بنجاح',
    });
  }

  // ── 7. GET /sader/documents ───────────────────────────────────
  @override
  Future<ApiResult<Map<String, dynamic>>> getSaderDocuments(
    String token, {
    String? fromDate,
    String? toDate,
  }) async {
    await _delay();
    return ApiResult.success({
      'DOCS': [
        {
          'DOC_ID': 'SDOC001',
          'DOC_NUMBER': '2026/S001',
          'DOC_TITLE': 'مكاتبة صادر تجريبية - الأولى',
          'DOC_DATE': '2026/04/19',
          'DOC_TIME': '10:00:00',
          'FROM_DEP_CODE': 'B001',
          'TO_DEP_CODE': 'DEP01,DEP02',
          'SEC_CODE': 1,
          'PRIORITY_CODE': 1,
          'SENDERS': '12345678912346,11111111111111',
          'ARC_FILE_CODE': 1.0,
        },
        {
          'DOC_ID': 'SDOC002',
          'DOC_NUMBER': '2026/S002',
          'DOC_TITLE': 'مكاتبة صادر تجريبية - تم تأكيدها',
          'DOC_DATE': '2026/04/21',
          'DOC_TIME': '13:00:00',
          'FROM_DEP_CODE': 'B001',
          'TO_DEP_CODE': 'DEP01',
          'SEC_CODE': 1,
          'PRIORITY_CODE': 1,
          'SENDERS': '12345678912346',
          'ARC_FILE_CODE': 2.0,
        },
      ],
      'UNITS': [
        {'BRANCH_NO': 'DEP01', 'BRANCH_NAME': 'الوحدة الأولى'},
        {'BRANCH_NO': 'DEP02', 'BRANCH_NAME': 'الوحدة الثانية'},
      ],
      'timeline': [
        {
          'DOC_ID': 'SDOC001',
          'SENDER': 'القائد',
          'SEND_DATE': '2026/04/19',
          'SEND_TIME': '10:00:00',
          'RECEIVER': 'الوحدة الأولى',
          'RECIEVE_DATE': '2026/04/19',
          'RECIEVE_TIME': '10:30:00',
        },
      ],
      'RELATEDDOCS': [],
      'SUBS': [
        {'ARC_FILE_CODE': 1.0, 'ARC_FILE_NAME': 'ملف الموضوع الأول'},
        {'ARC_FILE_CODE': 2.0, 'ARC_FILE_NAME': 'ملف الموضوع الثاني'},
      ],
    });
  }

  // ── 7b. POST /AllSaderDocs (أرشيف الصادر) ─────────────────────
  @override
  Future<ApiResult<Map<String, dynamic>>> getSaderArchiveDocuments(
    String token, {
    String? fromDate,
    String? toDate,
  }) async {
    await _delay();
    return ApiResult.success({
      'DOCS': [
        {
          'DOC_ID': 'SARC001',
          'DOC_NUMBER': '2025/S501',
          'DOC_TITLE': 'أرشيف صادر - تجريبي',
          'DOC_DATE': '2025/12/11',
          'DOC_TIME': '09:30:00',
          'FROM_DEP_CODE': 'B001',
          'TO_DEP_CODE': 'DEP01,DEP02',
          'TO_DEP_NAME': 'أساسي (الوحدة الأولى, الوحدة الثانية,)',
          'SEC_CODE': 1,
          'PRIORITY_CODE': 1,
          'SENDERS': '12345678912346',
          'ARC_FILE_CODE': 1.0,
        },
      ],
      'UNITS': [
        {'BRANCH_NO': 'DEP01', 'BRANCH_NAME': 'الوحدة الأولى'},
        {'BRANCH_NO': 'DEP02', 'BRANCH_NAME': 'الوحدة الثانية'},
      ],
      'timeline': [],
      'RELATEDDOCS': [],
      'SUBS': [
        {'ARC_FILE_CODE': 1.0, 'ARC_FILE_NAME': 'ملف الموضوع الأول'},
      ],
    });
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
    await _delay(400);
    return ApiResult.success({
      'success': true,
      'message': 'Document confirmation saved successfully',
    });
  }

  @override
  Future<ApiResult<Map<String, dynamic>>> addDecision({
    required String name,
    required String depCode,
  }) async {
    await _delay(300);
    return ApiResult.success({
      'statusCode': 200,
      'message': 'تمت إضافة التأشيرة',
      'DCSN_STMT_NAME': name,
      'DEP_CODE': depCode,
    });
  }

  @override
  Future<ApiResult<Map<String, dynamic>>> deleteDecision({
    required String code,
  }) async {
    await _delay(300);
    return ApiResult.success({
      'statusCode': 200,
      'message': 'تم حذف التأشيرة',
      'DCSN_STMT_CODE': code,
    });
  }

  @override
  Future<ApiResult<List<Map<String, dynamic>>>> getArchiveComments({
    required String docId,
    required String dep,
  }) async {
    await _delay(300);
    return ApiResult.success([
      {
        'DOC_ID': docId,
        'FROM_DEP_CODE': dep,
        'DOC_ID_INT_SERIAL': '1',
        'PERSON_CODE': '123',
        'NOTES': 'ملاحظة تجريبية',
        'NOTE_DATE': '2026/08/20',
        'OFF_NAME': 'ضابط تجريبي',
      },
    ]);
  }

  @override
  Future<ApiResult<String>> saveArchiveComment({
    required String docId,
    required String dep,
    required String message,
  }) async {
    await _delay(300);
    return ApiResult.success('تم تسجيل الملاحظات');
  }

  @override
  Future<ApiResult<dynamic>> getAllWaredCount({
    required String branchNo,
    required String fromDate,
    required String toDate,
    required String calcTnzUnitCode,
    required String mgrLevel,
  }) async {
    await _delay(300);
    return ApiResult.success({'COUNT': 120});
  }

  @override
  Future<ApiResult<dynamic>> getAllSaderCount({
    required String branchNo,
    required String fromDate,
    required String toDate,
    required String calcTnzUnitCode,
    required String mgrLevel,
  }) async {
    await _delay(400);
    return ApiResult.success({'COUNT': 85});
  }

  @override
  Future<ApiResult<dynamic>> getAllWaredPersonCount({
    required String branchNo,
    required String fromDate,
    required String toDate,
    required String calcTnzUnitCode,
    required String mgrLevel,
  }) async {
    await _delay(250);
    return ApiResult.success({'COUNT': 45});
  }

  @override
  Future<ApiResult<dynamic>> getSaderPersonCount({
    required String branchNo,
    required String fromDate,
    required String toDate,
    required String calcTnzUnitCode,
    required String mgrLevel,
  }) async {
    await _delay(350);
    return ApiResult.success({'COUNT': 30});
  }

  @override
  Future<ApiResult<dynamic>> getTaklefsDashboard({
    required String branchNo,
    required String fromDate,
    required String toDate,
    required String calcTnzUnitCode,
    required String mgrLevel,
  }) async {
    await _delay(450);
    return ApiResult.success({
      'COUNTS': [
        {
          'BRANCH_NAME': 'الفرع الرئيسي',
          'TAKLEFCOUNT': 25,
          'TAKLEFOPENED': 20,
          'TAKLEFNOTOPENED': 5,
        }
      ]
    });
  }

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

  @override
  Future<ApiResult<List<Commitment>>> getCalendarCommitments({
    required String branchNo,
    required String calcTnzUnitCode,
  }) async {
    await _delay(400);
    return ApiResult.success(
      Commitment.parseApi({
        'statusCode': 200,
        'data': {
          'COMMITMENTS': [
            {
              'id': '105',
              'title':
                  'الالتزام: اجتماع متابعة / المكان: قاعة المؤتمرات / الفرع: فرع نظم المعلومات',
              'start': '2026-10-20T10:30',
              'color': '#dc3545',
              'rawTitle': 'اجتماع متابعة',
              'location': 'قاعة المؤتمرات',
              'commitmentTime': '10:30',
              'presenceTime': '10:00',
              'dressCode': 'الزي الرسمي',
              'roleLevel': 1,
            },
            {
              'id': '102',
              'title':
                  'الالتزام: مرور دوري / المكان: المبنى الرئيسي / الفرع: فرع نظم المعلومات',
              'start': '2026-10-15',
              'color': '#28a745',
              'rawTitle': 'مرور دوري',
              'location': 'المبنى الرئيسي',
              'commitmentTime': '',
              'presenceTime': '09:00',
              'dressCode': '',
              'roleLevel': 2,
            },
            {
              'id': '110',
              'title':
                  'الالتزام: مراجعة فرع / المكان: فرع العمليات / الفرع: فرع العمليات',
              'start': '2026-10-22T11:00',
              'color': '#2563eb',
              'rawTitle': 'مراجعة فرع',
              'location': 'فرع العمليات',
              'commitmentTime': '11:00',
              'presenceTime': '10:45',
              'dressCode': 'الميداني',
              'levelrole': 3,
            },
          ],
        },
      }),
    );
  }

  // ── 16. POST /GetWaredActiveAds (الإعلانات النشطة) ─────────────
  @override
  Future<ApiResult<dynamic>> getWaredActiveAds({
    required String depCode,
    required String mgrLevel,
  }) async {
    await _delay(300);
    return ApiResult.success([]);
  }

  // ── 17. POST /get_doc_timeline (مسار التوزيع للمكاتبة) ──────────
  @override
  Future<ApiResult<dynamic>> getDocTimeline({
    required String calcTnzUnitCode,
    required String docId,
  }) async {
    await _delay(300);
    return ApiResult.success({
      'statusCode': 200,
      'data': [
        {
          'DOC_ID': docId,
          'SENDER': 'الأرشيف العام',
          'SEND_DATE': '2026/11/22',
          'SEND_TIME': '09:15',
          'RECEIVER': 'السيد مدير الإدارة',
        },
        {
          'DOC_ID': docId,
          'SENDER': 'السيد مدير الإدارة',
          'SEND_DATE': '2026/11/22',
          'SEND_TIME': '10:30',
          'RECEIVER': 'فرع نظم المعلومات',
        },
      ],
    });
  }
}

