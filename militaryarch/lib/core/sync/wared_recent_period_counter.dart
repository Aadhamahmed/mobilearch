import 'package:flutter/foundation.dart';

import '../database/db_handler.dart';
import '../utils/document_datetime.dart';

/// إجمالي مكاتبات فترة الوارد حديثاً.
/// الرقم بيزيد لما يوصل جواب جديد، ومبينقصش لما مكاتبة تتوزع وتسيب الجدول.
class WaredRecentPeriodCounter {
  WaredRecentPeriodCounter._();

  static final Map<String, Set<String>> _arrivedByPeriod = {};
  static final Map<String, DateTime> _leftRecentOn = {};
  static final Set<String> fetchedPeriods = {};
  static final Set<String> fetchingPeriods = {};

  static String periodKey(DateTime start, DateTime end) {
    final from = _day(start);
    final to = _day(end);
    return '${from.year.toString().padLeft(4, '0')}-'
        '${from.month.toString().padLeft(2, '0')}-'
        '${from.day.toString().padLeft(2, '0')}_'
        '${to.year.toString().padLeft(4, '0')}-'
        '${to.month.toString().padLeft(2, '0')}-'
        '${to.day.toString().padLeft(2, '0')}';
  }

  static bool containsDay(DateTime day, DateTime start, DateTime end) {
    final date = _day(day);
    return !date.isBefore(_day(start)) && !date.isAfter(_day(end));
  }

  static void absorb(DateTime start, DateTime end, Iterable<String> ids) {
    final bucket = _arrivedByPeriod.putIfAbsent(periodKey(start, end), () => {});
    for (final id in ids) {
      final trimmed = id.trim();
      if (trimmed.isNotEmpty) bucket.add(trimmed);
    }
    _foldLeftRecent(start, end, bucket);
  }

  static void rememberLeftRecent(String documentId, DateTime day) {
    final id = documentId.trim();
    if (id.isEmpty) return;
    _leftRecentOn[id] = _day(day);
    for (final entry in _arrivedByPeriod.entries) {
      final bounds = _parseKey(entry.key);
      if (bounds == null) continue;
      if (containsDay(day, bounds.start, bounds.end)) {
        entry.value.add(id);
      }
    }
  }

  static int total(DateTime start, DateTime end) {
    final bucket = _arrivedByPeriod.putIfAbsent(periodKey(start, end), () => {});
    _foldLeftRecent(start, end, bucket);
    return bucket.length;
  }

  static Future<void> captureLeavingRecent(SqlDb db, String documentId) async {
    final id = documentId.trim();
    if (id.isEmpty) return;
    final esc = id.replaceAll("'", "''");
    try {
      final rows = await db.readData(
        "SELECT document_date FROM documents WHERE document_id = '$esc' LIMIT 1",
      );
      if (rows.isEmpty) return;
      final parsed = DocumentDateTime.parse(rows.first['document_date']?.toString());
      if (parsed == null) return;
      rememberLeftRecent(id, parsed);
    } catch (e) {
      debugPrint('[WARED-COUNT] تعذر حفظ المكاتبة $id في إجمالي الفترة: $e');
    }
  }

  static void _foldLeftRecent(DateTime start, DateTime end, Set<String> bucket) {
    for (final entry in _leftRecentOn.entries) {
      if (containsDay(entry.value, start, end)) bucket.add(entry.key);
    }
  }

  static DateTime _day(DateTime value) => DateTime(value.year, value.month, value.day);

  static ({DateTime start, DateTime end})? _parseKey(String key) {
    final parts = key.split('_');
    if (parts.length != 2) return null;
    final start = DateTime.tryParse(parts[0]);
    final end = DateTime.tryParse(parts[1]);
    if (start == null || end == null) return null;
    return (start: start, end: end);
  }

  @visibleForTesting
  static void debugReset() {
    _arrivedByPeriod.clear();
    _leftRecentOn.clear();
    fetchedPeriods.clear();
    fetchingPeriods.clear();
  }
}
