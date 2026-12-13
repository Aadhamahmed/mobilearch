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

  /// تنسيق وقت المكاتبة لعرض الساعة والدقيقة فقط (HH:mm) بدلاً من الثانية.
  static String formatTime(String? rawTime) {
    if (rawTime == null) return '';
    final trimmed = rawTime.trim();
    if (trimmed.isEmpty) return '';

    final match = RegExp(
            r'([\d٠-٩]{1,2}:[\d٠-٩]{2})(?::[\d٠-٩]{2})?(.*)')
        .firstMatch(trimmed);
    if (match != null) {
      final hhMm = match.group(1) ?? '';
      final period = (match.group(2) ?? '').trim();
      return period.isEmpty ? hhMm : '$hhMm $period';
    }

    return trimmed;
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

    // Check if AM or PM is present (including Arabic ص / م)
    final isPm = trimmed.toLowerCase().contains('pm') || trimmed.contains('م');
    final isAm = trimmed.toLowerCase().contains('am') || trimmed.contains('ص');

    // If there is a date prefix with space, e.g. "2026/10/19 14:30:00", extract the time part
    final space = trimmed.indexOf(' ');
    if (space >= 0) {
      final firstPart = trimmed.substring(0, space).trim();
      final restPart = trimmed.substring(space + 1).trim();
      if (firstPart.contains('/') || firstPart.contains('-')) {
        trimmed = restPart;
      } else if (firstPart.contains(':')) {
        trimmed = firstPart;
      }
    }

    trimmed = trimmed.replaceAll(RegExp(r'[^0-9:]'), '');
    final parts = trimmed.split(':');
    if (parts.isEmpty || parts[0].isEmpty) return empty;

    var hour = int.tryParse(parts[0]) ?? 0;
    final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    final second = parts.length > 2 ? int.tryParse(parts[2]) ?? 0 : 0;

    if (isPm && hour < 12) {
      hour += 12;
    } else if (isAm && hour == 12) {
      hour = 0;
    }

    return (
      hour: hour.clamp(0, 23),
      minute: minute.clamp(0, 59),
      second: second.clamp(0, 59),
    );
  }
}
