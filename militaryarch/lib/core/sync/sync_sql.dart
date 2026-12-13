class SyncSql {
  SyncSql._();

  static const _toCharArcFileCode = 'TO_CHAR(TICKETS_IN_TO.ARC_FILE_CODE)';

  static String esc(dynamic value) =>
      value?.toString().replaceAll("'", "''") ?? '';

  /// تواريخ API أحيانًا بتيجي بمسافة في الأول زي `" 2026/09/27"`.
  static String escTrim(dynamic value) => esc(value?.toString().trim());

  /// أرقام عامة (سرية/أولوية/تأكيد...) — null → 0.
  static int arcCode(dynamic value) {
    if (value == null) return 0;
    if (value is num) return value.floor();
    return int.tryParse(value.toString().trim()) ?? 0;
  }

  /// كود موضوع الأرشيف كنص — null/فاضي → null (مش 0 عشان متتلزقش المكاتبات الفاضية).
  static String? subjectCode(dynamic value) {
    if (value == null) return null;
    final raw = value.toString().trim();
    if (raw.isEmpty || raw.toLowerCase() == 'null') return null;
    final asNum = num.tryParse(raw);
    if (asNum != null) return asNum.floor().toString();
    return raw;
  }

  /// يقرأ ARC_FILE_CODE أو alias السيرفر TO_CHAR(TICKETS_IN_TO.ARC_FILE_CODE).
  static dynamic pickArcFileCode(Map map) {
    final direct = map['ARC_FILE_CODE'];
    if (direct != null && direct.toString().trim().isNotEmpty) return direct;

    final toChar = map[_toCharArcFileCode];
    if (toChar != null && toChar.toString().trim().isNotEmpty) return toChar;

    for (final entry in map.entries) {
      final key = entry.key.toString().toUpperCase();
      if (!key.contains('ARC_FILE_CODE')) continue;
      final value = entry.value;
      if (value == null) continue;
      if (value.toString().trim().isEmpty) continue;
      return value;
    }
    return null;
  }

  static String? subjectCodeFromMap(Map map) =>
      subjectCode(pickArcFileCode(map));
}
