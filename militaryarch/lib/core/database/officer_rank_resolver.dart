import 'db_handler.dart';

/// Resolves officer rank labels from API definition data.
///
/// Prefers [RANK_NAME] from the server, then falls back to the local [ranks]
/// table via [RANK_NO].
class OfficerRankResolver {
  static const String unknownRank = 'غير محدد';

  static String? apiRankName(Map<String, dynamic> officer) {
    final raw = officer['RANK_NAME']?.toString().trim();
    if (raw == null || raw.isEmpty || raw.toLowerCase() == 'null') {
      return null;
    }
    return raw;
  }

  static Future<String> resolve(
    SqlDb db,
    Map<String, dynamic> officer, {
    String fallback = unknownRank,
  }) async {
    final fromApi = apiRankName(officer);
    if (fromApi != null) return fromApi;

    final rankNo = officer['RANK_NO'];
    if (rankNo == null) return fallback;

    final ranks = await db.readData(
      "SELECT rank_name FROM ranks WHERE rank_code = '$rankNo'",
    );
    if (ranks.isNotEmpty) {
      final fromTable = ranks.first['rank_name']?.toString().trim();
      if (fromTable != null && fromTable.isNotEmpty) {
        return fromTable;
      }
    }
    return fallback;
  }
}
