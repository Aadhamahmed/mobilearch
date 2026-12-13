/// جداول الوارد المعزولة (منفصلة عن `documents` للوارد حديثاً).
class WaredInboxTables {
  WaredInboxTables._();

  static const String noBriefing = 'documents_no_briefing';
  static const String noBriefingAmana = 'documents_no_briefing_amana';
  static const String archive = 'documents_archive';
  static const String directionBranch = 'documents_direction_branch';

  static const all = {noBriefing, noBriefingAmana, archive, directionBranch};

  static bool isValid(String table) => all.contains(table);
}
