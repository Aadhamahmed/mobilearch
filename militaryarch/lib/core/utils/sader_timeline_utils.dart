/// Filter, dedupe, and sort Sader API timeline rows for storage/display.
class SaderTimelineUtils {
  SaderTimelineUtils._();

  /// Active rows only (`REVERSEFLAGLOG == 1`), deduped by [LOG_SERIAL], oldest first.
  static List<Map<String, dynamic>> activeEntries(
    List<dynamic>? timeline, {
    String? docId,
  }) {
    final filtered = <Map<String, dynamic>>[];
    for (final raw in timeline ?? const []) {
      if (raw is! Map) continue;
      final row = Map<String, dynamic>.from(raw);
      if (docId != null && row['DOC_ID']?.toString() != docId) continue;
      if (!isActiveRow(row)) continue;
      filtered.add(row);
    }
    return _dedupeByLogSerial(filtered)..sort(_compareBySendDateTime);
  }

  static bool isActiveRow(Map<String, dynamic> row) {
    final flag = row['REVERSEFLAGLOG']?.toString().trim();
    if (flag == null || flag.isEmpty) return true;
    return flag == '1' || flag == '1.0';
  }

  static List<Map<String, dynamic>> _dedupeByLogSerial(
    List<Map<String, dynamic>> rows,
  ) {
    final withSerial = <String, Map<String, dynamic>>{};
    final withoutSerial = <Map<String, dynamic>>[];

    for (final row in rows) {
      final serial = row['LOG_SERIAL']?.toString().trim() ?? '';
      if (serial.isEmpty) {
        withoutSerial.add(row);
        continue;
      }
      final existing = withSerial[serial];
      if (existing == null || _compareBySendDateTime(row, existing) > 0) {
        withSerial[serial] = row;
      }
    }

    return [...withSerial.values, ...withoutSerial];
  }

  static int _compareBySendDateTime(
    Map<String, dynamic> a,
    Map<String, dynamic> b,
  ) {
    final da = parseSendDateTime(
      a['SEND_DATE']?.toString(),
      a['SEND_TIME']?.toString(),
    );
    final db = parseSendDateTime(
      b['SEND_DATE']?.toString(),
      b['SEND_TIME']?.toString(),
    );
    if (da == null && db == null) return 0;
    if (da == null) return 1;
    if (db == null) return -1;
    return da.compareTo(db);
  }

  /// Parses API `SEND_DATE` (e.g. `2026/08/15 (14:15:40 )`) plus optional `SEND_TIME`.
  static DateTime? parseSendDateTime(String? sendDate, [String? sendTime]) {
    final fromSendDate = _parseEmbeddedSendDate(sendDate);
    if (fromSendDate != null) return fromSendDate;

    final day = _parseDatePart(sendDate);
    if (day == null) return null;
    final clock = _parseClock(sendTime ?? sendDate);
    return DateTime(day.year, day.month, day.day, clock.hour, clock.minute,
        clock.second);
  }

  /// Parses stored timeline row date/time from SQLite.
  static DateTime? parseStoredEntry({
    required String senderDate,
    String? senderTime,
  }) =>
      parseSendDateTime(senderDate, senderTime);

  static DateTime? _parseEmbeddedSendDate(String? raw) {
    if (raw == null) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final open = trimmed.indexOf('(');
    final close = trimmed.indexOf(')');
    if (open < 0 || close <= open) return null;

    final datePart = trimmed.substring(0, open).trim();
    final timePart = trimmed.substring(open + 1, close).trim();
    final day = _parseDatePart(datePart);
    if (day == null) return null;
    final clock = _parseClock(timePart);
    return DateTime(day.year, day.month, day.day, clock.hour, clock.minute,
        clock.second);
  }

  static DateTime? _parseDatePart(String? raw) {
    if (raw == null) return null;
    var trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final space = trimmed.indexOf(' ');
    if (space > 0) trimmed = trimmed.substring(0, space);

    final parts = trimmed.contains('/')
        ? trimmed.split('/')
        : trimmed.contains('-')
            ? trimmed.split('-')
            : const <String>[];
    if (parts.length != 3) return null;

    final a = int.tryParse(parts[0]);
    final b = int.tryParse(parts[1]);
    final c = int.tryParse(parts[2]);
    if (a == null || b == null || c == null) return null;

    if (a > 31) return DateTime(a, b, c);
    return DateTime(c, b, a);
  }

  static ({int hour, int minute, int second}) _parseClock(String? raw) {
    const empty = (hour: 0, minute: 0, second: 0);
    if (raw == null) return empty;
    var trimmed = raw.trim();
    if (trimmed.isEmpty) return empty;

    final space = trimmed.indexOf(' ');
    if (space >= 0) trimmed = trimmed.substring(space + 1).trim();

    final parts = trimmed.split(':');
    if (parts.isEmpty) return empty;
    final hour = int.tryParse(parts[0]) ?? 0;
    final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    final second = parts.length > 2 ? int.tryParse(parts[2]) ?? 0 : 0;
    return (
      hour: hour.clamp(0, 23),
      minute: minute.clamp(0, 59),
      second: second.clamp(0, 59),
    );
  }

  static int compareStoredEntries({
    required String dateA,
    required String timeA,
    required String dateB,
    required String timeB,
  }) {
    final a = parseStoredEntry(senderDate: dateA, senderTime: timeA);
    final b = parseStoredEntry(senderDate: dateB, senderTime: timeB);
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    return a.compareTo(b);
  }

  static String formatDisplayTime(String senderDate, [String? senderTime]) {
    final embedded = _parseEmbeddedSendDate(senderDate);
    if (embedded != null) {
      return '${_twoDigits(embedded.hour)}:${_twoDigits(embedded.minute)}';
    }

    final clock = _parseClock(senderTime);
    if (clock.hour != 0 || clock.minute != 0 || (senderTime?.trim().isNotEmpty ?? false)) {
      return '${_twoDigits(clock.hour)}:${_twoDigits(clock.minute)}';
    }

    final fromDateOnly = _parseClock(senderDate);
    if (fromDateOnly.hour != 0 || fromDateOnly.minute != 0) {
      return '${_twoDigits(fromDateOnly.hour)}:${_twoDigits(fromDateOnly.minute)}';
    }
    return '';
  }

  static String _twoDigits(int value) => value.toString().padLeft(2, '0');
}
