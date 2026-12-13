/// جداول الوارد المعزولة (منفصلة عن `documents` للوارد حديثاً).
class WaredInboxTables {
  WaredInboxTables._();

  static const String noBriefing = 'documents_no_briefing';
  static const String archive = 'documents_archive';

  static const all = {noBriefing, archive};

  static bool isValid(String table) => all.contains(table);
}
