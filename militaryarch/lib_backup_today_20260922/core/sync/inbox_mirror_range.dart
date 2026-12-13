/// Date helpers for inbox mirror sync (server response vs local SQLite).
class InboxMirrorRange {
  InboxMirrorRange._();

  static DateTime normalize(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  static DateTime? parseDocumentDate(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;

    final slashParts = trimmed.split('/');
    if (slashParts.length == 3) {
      final y = int.tryParse(slashParts[0]);
      final m = int.tryParse(slashParts[1]);
      final d = int.tryParse(slashParts[2]);
      if (y != null && m != null && d != null) {
        return DateTime(y, m, d);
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
    final dashParts = trimmed.split('-');
    if (dashParts.length != 3) return null;
    final a = int.tryParse(dashParts[0]);
    final b = int.tryParse(dashParts[1]);
    final c = int.tryParse(dashParts[2]);
    if (a == null || b == null || c == null) return null;
    if (a > 31) return DateTime(a, b, c);
    return DateTime(c, a, b);
  }
}
