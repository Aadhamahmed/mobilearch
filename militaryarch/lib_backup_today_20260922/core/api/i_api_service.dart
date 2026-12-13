import 'api_result.dart';
import 'remote_document_file.dart';

/// العقد الموحّد — كل الـ implementations (Mock / Real) لازم تطبّق الـ interface ده
abstract class IApiService {
  // ── 1. POST /auth/login ───────────────────────────────────────
  Future<ApiResult<Map<String, dynamic>>> login(
    String username,
    String password,
  );

  // ── 2. GET /definition ───────────────────────────────────────
  Future<ApiResult<Map<String, dynamic>>> getDefinition(String token);

  // ── 3. GET /definition/signatures/{id}/image ─────────────────
  /// يرجع الصورة كـ bytes (Uint8List)
  Future<ApiResult<List<int>>> getSignatureImage(String token, int signatureId);

  // ── 3b. POST /Getsignatureimages ─────────────────────────────
  /// يرجع قائمة {fileName, base64Data} من imagepaths
  Future<ApiResult<List<Map<String, String>>>> getSignatureImages(
    String token, {
    required String nationalId,
    required String unitCode,
  });

  // ── 4. GET /wared/documents ───────────────────────────────────
  Future<ApiResult<Map<String, dynamic>>> getWaredDocuments(
    String token, {
    String? fromDate,
    String? toDate,
  });

  // ── 4b. POST /Wareddocsalldocstaklef (وارد بدون إحاطة) ───────
  Future<ApiResult<Map<String, dynamic>>> getWaredNoBriefingDocuments(
    String token, {
    String? fromDate,
    String? toDate,
  });

  // ── 4c. POST /Allwareddocs (أرشيف الوارد) ────────────────────
  Future<ApiResult<Map<String, dynamic>>> getWaredArchiveDocuments(
    String token, {
    String? fromDate,
    String? toDate,
  });

  // ── 5. POST /GETFILES/{doc_id}/{mgr_level} ────────────────────
  /// العنصر الأول = المكاتبة، الباقي = مرفقات.
  Future<ApiResult<List<RemoteDocumentFile>>> getDocumentFiles(
    String token,
    String docId,
  );

  /// يرجع bytes الملف الرئيسي فقط (للتوافق).
  Future<ApiResult<List<int>>> getDocumentFile(
    String token,
    String docId,
  );

  // ── 5b. GET /wared/documents/{doc_id}/file (legacy alias) ────
  /// يرجع ملف الـ PDF كـ bytes
  Future<ApiResult<List<int>>> getWaredDocumentFile(
    String token,
    String docId,
  );

  // ── 6. PATCH /wared/documents/{doc_id} ───────────────────────
  Future<ApiResult<Map<String, dynamic>>> patchWaredDocument(
    String token,
    String docId,
    Map<String, dynamic> body,
  );

  // ── 7. GET /sader/documents ───────────────────────────────────
  Future<ApiResult<Map<String, dynamic>>> getSaderDocuments(
    String token, {
    String? fromDate,
    String? toDate,
  });

  // ── 7b. POST /AllSaderDocs (أرشيف الصادر) ─────────────────────
  Future<ApiResult<Map<String, dynamic>>> getSaderArchiveDocuments(
    String token, {
    String? fromDate,
    String? toDate,
  });

  // ── 8. GET /sader/documents/{doc_id}/file ────────────────────
  /// يرجع ملف الـ PDF كـ bytes
  Future<ApiResult<List<int>>> getSaderDocumentFile(
    String token,
    String docId,
  );

  // ── 9. PATCH /sader/documents/{doc_id}/confirm ───────────────
  Future<ApiResult<Map<String, dynamic>>> confirmSaderDocument(
    String token,
    String docId,
    Map<String, dynamic> body,
  );

  // ── 10. POST /addDecisionFN ───────────────────────────────────
  Future<ApiResult<Map<String, dynamic>>> addDecision({
    required String name,
    required String depCode,
  });

  // ── 11. POST /deleteDecisionFN ────────────────────────────────
  Future<ApiResult<Map<String, dynamic>>> deleteDecision({
    required String code,
  });

  // ── 12. POST /getComments (أرشيف الصادر — ملاحظات) ────────────
  Future<ApiResult<List<Map<String, dynamic>>>> getArchiveComments({
    required String docId,
    required String dep,
  });

  // ── 13. POST /saveComments (أرشيف الصادر — حفظ ملاحظة) ───────
  Future<ApiResult<String>> saveArchiveComment({
    required String docId,
    required String dep,
    required String message,
  });
}
