import '../database/db_handler.dart';

String _esc(String id) => id.replaceAll("'", "''");

String _syncTimestamp() =>
    DateTime.now().toLocal().add(const Duration(hours: 3)).toString();

Future<void> clearWaredServerSynced(String documentId) async {
  if (documentId.trim().isEmpty) return;
  final db = SqlDb();
  await db.updateData(
    "UPDATE documents SET server_synced_at = NULL "
    "WHERE document_id = '${_esc(documentId)}'",
  );
}

Future<void> clearSaderServerSynced(String documentId) async {
  if (documentId.trim().isEmpty) return;
  final db = SqlDb();
  await db.updateData(
    "UPDATE documentsSader SET server_synced_at = NULL "
    "WHERE document_id = '${_esc(documentId)}'",
  );
}

Future<void> markWaredServerSynced(
  String documentId, {
  String documentsTable = 'documents',
}) async {
  if (documentId.trim().isEmpty) return;
  final db = SqlDb();
  final ts = _syncTimestamp();
  await db.updateData(
    "UPDATE $documentsTable SET server_synced_at = '$ts' "
    "WHERE document_id = '${_esc(documentId)}'",
  );
}

Future<void> markSaderServerSynced(String documentId) async {
  if (documentId.trim().isEmpty) return;
  final db = SqlDb();
  final ts = _syncTimestamp();
  await db.updateData(
    "UPDATE documentsSader SET server_synced_at = '$ts' "
    "WHERE document_id = '${_esc(documentId)}'",
  );
}

Future<List<String>> _pendingChangedDocumentIds(String table) async {
  final db = SqlDb();
  final rows = await db.readData(
    "SELECT document_id FROM $table "
    "WHERE is_distributed = 1 "
    "AND is_changed = 1 "
    "AND (server_synced_at IS NULL OR server_synced_at = '')",
  );
  return rows
      .map((r) => r['document_id']?.toString() ?? '')
      .where((id) => id.isNotEmpty)
      .toList();
}

/// مكاتبات وارد بدون إحاطة معدّلة محلياً ولم تُرفع للسيرفر بعد.
Future<List<String>> pendingWaredNoBriefingDocumentIds() {
  return _pendingChangedDocumentIds('documents_no_briefing');
}

/// مكاتبات أمانة بدون إحاطة معدّلة محلياً ولم تُرفع للسيرفر بعد.
Future<List<String>> pendingWaredNoBriefingAmanaDocumentIds() {
  return _pendingChangedDocumentIds('documents_no_briefing_amana');
}

/// مكاتبات وارد اتجاه/الفرع معدّلة محلياً ولم تُرفع للسيرفر بعد.
Future<List<String>> pendingWaredDirectionBranchDocumentIds() {
  return _pendingChangedDocumentIds('documents_direction_branch');
}

/// مكاتبات وارد معدّلة محلياً ولم تُرفع للسيرفر بعد.
Future<List<String>> pendingWaredDocumentIds() async {
  final db = SqlDb();
  final rows = await db.readData(
    "SELECT document_id FROM documents "
    "WHERE is_distributed = 1 "
    "AND is_changed = 1 "
    "AND (server_synced_at IS NULL OR server_synced_at = '')",
  );
  return rows
      .map((r) => r['document_id']?.toString() ?? '')
      .where((id) => id.isNotEmpty)
      .toList();
}

/// مكاتبات صادر معدّلة محلياً ولم تُرفع للسيرفر بعد.
Future<List<String>> pendingSaderDocumentIds() async {
  final db = SqlDb();
  final rows = await db.readData(
    "SELECT document_id FROM documentsSader "
    "WHERE is_confirmed IN (1, 2) "
    "AND is_changed = 1 "
    "AND (server_synced_at IS NULL OR server_synced_at = '')",
  );
  return rows
      .map((r) => r['document_id']?.toString() ?? '')
      .where((id) => id.isNotEmpty)
      .toList();
}

Future<int> countPendingServerSync() async {
  final wared = await pendingWaredDocumentIds();
  final waredNoBriefing = await pendingWaredNoBriefingDocumentIds();
  final waredNoBriefingAmana = await pendingWaredNoBriefingAmanaDocumentIds();
  final waredDirectionBranch = await pendingWaredDirectionBranchDocumentIds();
  final sader = await pendingSaderDocumentIds();
  return wared.length +
      waredNoBriefing.length +
      waredNoBriefingAmana.length +
      waredDirectionBranch.length +
      sader.length;
}

/// يعلّم المكاتبات القادمة من السيرفر (غير المعدّلة محلياً) كمتزامنة — لا تُرفع لاحقاً.
Future<void> markUnchangedServerDocumentsAsSynced() async {
  final db = SqlDb();
  final ts = _syncTimestamp();
  await db.updateData(
    "UPDATE documents SET server_synced_at = '$ts' "
    "WHERE is_distributed = 1 "
    "AND (is_changed IS NULL OR is_changed = 0) "
    "AND (server_synced_at IS NULL OR server_synced_at = '')",
  );
  await db.updateData(
    "UPDATE documentsSader SET server_synced_at = '$ts' "
    "WHERE is_confirmed IN (1, 2) "
    "AND (is_changed IS NULL OR is_changed = 0) "
    "AND (server_synced_at IS NULL OR server_synced_at = '')",
  );
}
