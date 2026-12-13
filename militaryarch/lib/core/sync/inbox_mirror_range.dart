/// Date helpers for inbox mirror sync (server response vs local SQLite).
class InboxMirrorRange {
  InboxMirrorRange._();

  static DateTime normalize(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  static DateTime? parseDocumentDate(String raw) {
    var trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final space = trimmed.indexOf(' ');
    if (space > 0) {
      trimmed = trimmed.substring(0, space);
    }

    final slashParts = trimmed.split('/');
    if (slashParts.length == 3) {
      final a = int.tryParse(slashParts[0]);
      final b = int.tryParse(slashParts[1]);
      final c = int.tryParse(slashParts[2]);
      if (a != null && b != null && c != null) {
        // YYYY/MM/DD vs DD/MM/YYYY — نفس قواعد DocumentDateTime.
        if (a > 31) return DateTime(a, b, c);
        return DateTime(c, b, a);
      }
    }

    return RealApiMapperParse.tryParse(trimmed);
  }

  static bool contains(String documentDate, DateTime from, DateTime to) {
    final parsed = parseDocumentDate(documentDate);
    if (parsed == null) return false;
    final doc = normalize(parsed);
    final start = normalize(from);
    final end = normalize(to);
    return !doc.isBefore(start) && !doc.isAfter(end);
  }
}

/// Avoid importing real_api_mapper.dart cycle — minimal parse fallback.
class RealApiMapperParse {
  static DateTime? tryParse(String trimmed) {
    var text = trimmed.trim();
    final space = text.indexOf(' ');
    if (space > 0) {
      text = text.substring(0, space);
    }
    final dashParts = text.split('-');
    if (dashParts.length != 3) return null;
    final a = int.tryParse(dashParts[0]);
    final b = int.tryParse(dashParts[1]);
    final c = int.tryParse(dashParts[2]);
    if (a == null || b == null || c == null) return null;
    if (a > 31) return DateTime(a, b, c);
    return DateTime(c, a, b);
  }
}
