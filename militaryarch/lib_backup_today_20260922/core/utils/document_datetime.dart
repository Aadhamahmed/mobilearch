/// Parse and compare inbox document date + time (newest-first by default).
class DocumentDateTime {
  DocumentDateTime._();

  static DateTime? parse(String? date, [String? time]) {
    final day = _parseDate(date);
    if (day == null) return null;
    final clock = _parseTime(time);
    return DateTime(
      day.year,
      day.month,
      day.day,
      clock.hour,
      clock.minute,
      clock.second,
    );
  }

  static int compare({
    required String dateA,
    required String timeA,
    required String dateB,
    required String timeB,
    bool descending = true,
  }) {
    final a = parse(dateA, timeA);
    final b = parse(dateB, timeB);
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    final cmp = a.compareTo(b);
    return descending ? -cmp : cmp;
  }

  static DateTime? _parseDate(String? raw) {
    if (raw == null) return null;
    var trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final space = trimmed.indexOf(' ');
    if (space > 0) {
      trimmed = trimmed.substring(0, space);
    }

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

    // YYYY/MM/DD (API + local storage) vs DD/MM/YYYY fallback.
    if (a > 31) return DateTime(a, b, c);
    return DateTime(c, b, a);
  }

  static ({int hour, int minute, int second}) _parseTime(String? raw) {
    const empty = (hour: 0, minute: 0, second: 0);
    if (raw == null) return empty;
    var trimmed = raw.trim();
    if (trimmed.isEmpty) return empty;

    final space = trimmed.indexOf(' ');
    if (space >= 0) {
      trimmed = trimmed.substring(space + 1).trim();
    }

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
}
