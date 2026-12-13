import 'package:flutter/foundation.dart';

/// Diagnostics for Wareddocs / Saderdocs API payloads (summary only).
class SyncResponseLogger {
  static void logDocumentsResponse(String label, Map<String, dynamic> data) {
    final docs = _list(data, 'DOCS');
    final related = _list(data, 'RELATEDDOCS');
    final distributions = _list(data, 'DISTRIBUTIONSDOCS');

    debugPrint('═══════════════════════════════════════════════════════');
    debugPrint('[$label] ملخص رد المكاتبات من API');
    debugPrint('  DOCS: ${docs.length}');
    debugPrint('  RELATEDDOCS (إيماء): ${related.length}');
    debugPrint('  DISTRIBUTIONSDOCS: ${distributions.length}');
    debugPrint('  مفاتيح الرد: ${data.keys.toList()}');

    if (related.isEmpty) {
      _logAlternateRelatedKeys(data);
    } else {
      debugPrint('  عينة RELATEDDOCS[0]: ${_compactMap(related.first)}');
      _logRelatedGroupedByParent(related);
    }

    if (distributions.isNotEmpty) {
      debugPrint(
        '  عينة DISTRIBUTIONSDOCS[0]: ${_compactMap(distributions.first)}',
      );
    }

    debugPrint('═══════════════════════════════════════════════════════');
  }

  static void logRelatedSyncResult({
    required String inbox,
    required int inApiResponse,
    required int inserted,
    required int skippedUnknownParent,
    required int skippedEmptyParent,
  }) {
    debugPrint(
      '[$inbox-SYNC] RELATEDDOCS: في الرد=$inApiResponse '
      'أُدرج=$inserted تخطي(أب غير محلي)=$skippedUnknownParent '
      'تخطي(PARENT_DOC_ID فاضي)=$skippedEmptyParent',
    );
  }

  static void logRelatedForDocument({
    required String inbox,
    required String parentDocId,
    required List<Map<String, dynamic>> relatedRows,
  }) {
    debugPrint(
      '[$inbox] إيماء للمكاتبة $parentDocId: ${relatedRows.length} سجل',
    );
    for (final row in relatedRows.take(20)) {
      debugPrint('  → ${_compactMap(row)}');
    }
    if (relatedRows.length > 20) {
      debugPrint('  ... و${relatedRows.length - 20} سجل إضافي');
    }
  }

  static void _logAlternateRelatedKeys(Map<String, dynamic> data) {
    for (final key in data.keys) {
      final lower = key.toString().toLowerCase();
      if (!lower.contains('related')) continue;
      final count = _list(data, key.toString()).length;
      debugPrint('  ⚠️ مفتاح مشابه لـ RELATEDDOCS: $key ($count عنصر)');
    }
  }

  static void _logRelatedGroupedByParent(List<dynamic> related) {
    final parentCounts = <String, int>{};
    for (final raw in related) {
      if (raw is! Map) continue;
      final parentId = raw['PARENT_DOC_ID']?.toString() ?? '';
      if (parentId.isEmpty) continue;
      parentCounts[parentId] = (parentCounts[parentId] ?? 0) + 1;
    }

    debugPrint('  آباء لهم إيماء في الرد: ${parentCounts.length}');
    final sorted = parentCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    var printed = 0;
    for (final entry in sorted) {
      if (printed >= 10) break;
      debugPrint('    PARENT_DOC_ID=${entry.key} → ${entry.value} إيماء');
      printed++;
    }

    var detailCount = 0;
    for (final entry in sorted.take(5)) {
      for (final raw in related) {
        if (detailCount >= 15) break;
        if (raw is! Map) continue;
        if (raw['PARENT_DOC_ID']?.toString() != entry.key) continue;
        debugPrint('      ${_compactMap(raw)}');
        detailCount++;
      }
      if (detailCount >= 15) break;
    }
  }

  static List<dynamic> _list(Map<String, dynamic> data, String key) {
    final value = data[key];
    return value is List ? value : const [];
  }

  static String _compactMap(dynamic item) {
    if (item is! Map) return item.toString();
    final map = Map<String, dynamic>.from(item);
    const keys = [
      'DOC_ID',
      'PARENT_DOC_ID',
      'DOCNUM',
      'PARENTDOCNUM',
      'DOC_TITLE',
      'DOC_DATE',
      'TO_DEP_CODE',
      'PERSON_CODE_OPTIONAL',
      'MAIN_FLAG',
      'IS_MAIN_BRANCH',
      'DISTRIBUTION_NOTES',
    ];
    final subset = <String, dynamic>{};
    for (final key in keys) {
      if (map.containsKey(key)) subset[key] = map[key];
    }
    return subset.isEmpty ? map.toString() : subset.toString();
  }
}
