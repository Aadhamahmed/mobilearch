import '../database/db_handler.dart';

/// مساعدة لتنسيق والتحقق من الرتبة العسكرية قبل اسم القائد
class MilitaryRankFormatter {
  /// قائمة الرتب العسكرية الشائعة
  static const List<String> knownRanks = [
    'ملازم أول',
    'ملازم اول',
    'ملازم',
    'نقيب',
    'رائد',
    'مقدم',
    'عقيد',
    'عميد',
    'لواء',
    'فريق أول',
    'فريق اول',
    'فريق',
    'مشير',
    'مساعد أول',
    'مساعد اول',
    'مساعد',
    'رقيب أول',
    'رقيب اول',
    'رقيب',
    'عريف',
    'جندي',
  ];

  /// هل يحتوي الاسم بالفعل على رتبة عسكرية مسبوقة أو فاصل '/'؟
  static bool hasRankPrefix(String? text) {
    if (text == null) return false;
    final trimmed = text.trim();
    if (trimmed.isEmpty) return false;

    // إذا كان يحتوي على الفاصل التقليدي للرتبة والاسم " / "
    if (trimmed.contains('/')) return true;

    for (final rank in knownRanks) {
      if (trimmed.startsWith('$rank ') ||
          trimmed.startsWith('$rank أح ') ||
          trimmed.startsWith('$rank أ ح ') ||
          trimmed.startsWith('$rank أ.ح ') ||
          trimmed.startsWith('$rank-') ||
          trimmed.startsWith('$rank -')) {
        return true;
      }
    }
    return false;
  }

  /// ينسق الرتبة والاسم بالصيغة القياسية: "الرتبة / الاسم"
  static String formatRankAndName(String name, {String? rankName}) {
    var cleanName = name.trim();
    var cleanRank = (rankName ?? '').trim();

    if (cleanName.isEmpty) return cleanRank;
    if (cleanName == 'No Name Available') return cleanRank.isNotEmpty ? cleanRank : cleanName;

    // إذا كان الاسم يحتوي بالفعل على الفاصل '/'
    if (cleanName.contains('/')) {
      return cleanName;
    }

    // فحص ما إذا كان الاسم يبدأ برتبة معينة بدون فاصل '/'
    for (final rank in knownRanks) {
      final patterns = [
        '$rank أ ح ',
        '$rank أح ',
        '$rank أ.ح ',
        '$rank - ',
        '$rank-',
        '$rank ',
      ];
      for (final p in patterns) {
        if (cleanName.startsWith(p)) {
          final prefix = p.replaceAll('-', '').trim();
          final rest = cleanName.substring(p.length).trim();
          if (rest.isNotEmpty) {
            return '$prefix / $rest';
          }
        }
      }
    }

    // إذا لم تكن الرتبة معطاة، نعيد الاسم كما هو
    if (cleanRank.isEmpty) return cleanName;

    // إزالة أي تكرار للرتبة إذا كان الاسم يبدأ بها
    if (cleanName.startsWith(cleanRank)) {
      cleanName = cleanName.substring(cleanRank.length).trim();
      if (cleanName.startsWith('/')) {
        cleanName = cleanName.substring(1).trim();
      }
    }

    if (cleanName.isEmpty) return cleanRank;
    return '$cleanRank / $cleanName';
  }

  /// يستخرج اسم الرتبة من قاعدة البيانات المحلية (ranks أو officers)
  static Future<String> resolveRankFromDb(
    SqlDb db, {
    String? rankId,
    String? nid,
  }) async {
    try {
      final cleanRankId = rankId?.trim() ?? '';
      if (cleanRankId.isNotEmpty) {
        final rankRows = await db.readData(
          "SELECT rank_name FROM ranks WHERE rank_code = '$cleanRankId' LIMIT 1",
        );
        if (rankRows.isNotEmpty) {
          final r = rankRows.first['rank_name']?.toString().trim() ?? '';
          if (r.isNotEmpty) return r;
        }
      }

      final cleanNid = nid?.trim() ?? '';
      final officerRows = await db.readData(
        "SELECT rank_name FROM officers WHERE is_comm = 1 ${cleanNid.isNotEmpty ? "OR officer_nid = '$cleanNid'" : ""} LIMIT 1",
      );
      if (officerRows.isNotEmpty) {
        final r = officerRows.first['rank_name']?.toString().trim() ?? '';
        if (r.isNotEmpty) return r;
      }
    } catch (_) {}
    return '';
  }

  /// يسترجع اسم الضابط ورتبته للقائد من جدول officers
  static Future<Map<String, String>> resolveCommanderProfileFromDb(
    SqlDb db, {
    String? nid,
  }) async {
    try {
      final cleanNid = nid?.trim() ?? '';
      final officerRows = await db.readData(
        "SELECT rank_name, officer_name FROM officers WHERE is_comm = 1 ${cleanNid.isNotEmpty ? "OR officer_nid = '$cleanNid'" : ""} LIMIT 1",
      );
      if (officerRows.isNotEmpty) {
        final r = officerRows.first['rank_name']?.toString().trim() ?? '';
        final o = officerRows.first['officer_name']?.toString().trim() ?? '';
        return {'rank_name': r, 'officer_name': o};
      }
    } catch (_) {}
    return {};
  }

  /// يضمن أن الاسم يشتمل على الرتبة العسكرية بصيغة "الرتبة / الاسم"
  static Future<String> ensureRankPrefix(
    SqlDb db, {
    required String displayName,
    String? rankId,
    String? nid,
  }) async {
    var trimmed = displayName.trim();
    if (trimmed == 'No Name Available') trimmed = '';

    if (trimmed.isNotEmpty && hasRankPrefix(trimmed)) {
      return formatRankAndName(trimmed);
    }

    // محاولة جلب الرتبة والاسم من officers إذا كان الاسم فارغاً
    if (trimmed.isEmpty) {
      final profile = await resolveCommanderProfileFromDb(db, nid: nid);
      final oName = profile['officer_name'] ?? '';
      final rName = profile['rank_name'] ?? '';
      if (oName.isNotEmpty) {
        return formatRankAndName(oName, rankName: rName);
      }
    }

    final rankName = await resolveRankFromDb(db, rankId: rankId, nid: nid);
    if (rankName.isNotEmpty && trimmed.isNotEmpty) {
      return formatRankAndName(trimmed, rankName: rankName);
    } else if (rankName.isNotEmpty && trimmed.isEmpty) {
      return rankName;
    }

    return trimmed;
  }
}
