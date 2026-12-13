import '../sync/file_download_status.dart';

enum WaredInboxSource {
  recent,
  noBriefing,
  noBriefingAmana,
  archive,
  directionBranch;

  /// وارد بدون إحاطة ومكاتبات الأمانة منه — نفس سلوك التعديل والرفع.
  bool get isNoBriefingInbox =>
      this == WaredInboxSource.noBriefing ||
      this == WaredInboxSource.noBriefingAmana;

  bool get isDirectionBranch => this == WaredInboxSource.directionBranch;
}

/// جداول وإعدادات كل صندوق وارد — عزل كامل بين حديثاً / بدون إحاطة / أرشيف.
class WaredInboxScope {
  const WaredInboxScope({
    required this.source,
    required this.documentsTable,
    required this.filesTable,
    required this.relatedTable,
    required this.distributionsTable,
    required this.storagePrefKey,
    required this.inboxKind,
    required this.isReadOnly,
    required this.syncContextLabel,
  });

  final WaredInboxSource source;
  final String documentsTable;
  final String filesTable;
  final String relatedTable;
  final String distributionsTable;
  final String storagePrefKey;
  final DocumentInboxKind inboxKind;
  final bool isReadOnly;
  final String syncContextLabel;

  static const recent = WaredInboxScope(
    source: WaredInboxSource.recent,
    documentsTable: 'documents',
    filesTable: 'documentFiles',
    relatedTable: 'relatedDocuments',
    distributionsTable: 'distributions',
    storagePrefKey: 'extracted_zip_path_wared',
    inboxKind: DocumentInboxKind.wared,
    isReadOnly: false,
    syncContextLabel: 'وارد حديثاً',
  );

  static const noBriefing = WaredInboxScope(
    source: WaredInboxSource.noBriefing,
    documentsTable: 'documents_no_briefing',
    filesTable: 'documentFilesNoBriefing',
    relatedTable: 'relatedDocumentsNoBriefing',
    distributionsTable: 'distributionsNoBriefing',
    storagePrefKey: 'extracted_zip_path_wared_no_briefing',
    inboxKind: DocumentInboxKind.waredNoBriefing,
    isReadOnly: false,
    syncContextLabel: 'وارد بدون إحاطة',
  );

  static const noBriefingAmana = WaredInboxScope(
    source: WaredInboxSource.noBriefingAmana,
    documentsTable: 'documents_no_briefing_amana',
    filesTable: 'documentFilesNoBriefingAmana',
    relatedTable: 'relatedDocumentsNoBriefingAmana',
    distributionsTable: 'distributionsNoBriefingAmana',
    storagePrefKey: 'extracted_zip_path_wared_no_briefing_amana',
    inboxKind: DocumentInboxKind.waredNoBriefingAmana,
    isReadOnly: false,
    syncContextLabel: 'أمانة بدون إحاطة',
  );

  static const archive = WaredInboxScope(
    source: WaredInboxSource.archive,
    documentsTable: 'documents_archive',
    filesTable: 'documentFilesArchive',
    relatedTable: 'relatedDocumentsArchive',
    distributionsTable: 'distributionsArchive',
    storagePrefKey: 'extracted_zip_path_wared_archive',
    inboxKind: DocumentInboxKind.waredArchive,
    isReadOnly: true,
    syncContextLabel: 'أرشيف الوارد',
  );

  static const directionBranch = WaredInboxScope(
    source: WaredInboxSource.directionBranch,
    documentsTable: 'documents_direction_branch',
    filesTable: 'documentFilesDirectionBranch',
    relatedTable: 'relatedDocumentsDirectionBranch',
    distributionsTable: 'distributionsDirectionBranch',
    storagePrefKey: 'extracted_zip_path_wared_direction_branch',
    inboxKind: DocumentInboxKind.waredDirectionBranch,
    isReadOnly: false,
    syncContextLabel: 'وارد اتجاه/الفرع',
  );

  static WaredInboxScope fromSource(WaredInboxSource source) {
    switch (source) {
      case WaredInboxSource.recent:
        return recent;
      case WaredInboxSource.noBriefing:
        return noBriefing;
      case WaredInboxSource.noBriefingAmana:
        return noBriefingAmana;
      case WaredInboxSource.archive:
        return archive;
      case WaredInboxSource.directionBranch:
        return directionBranch;
    }
  }

  static WaredInboxScope? fromDocumentsTable(String table) {
    if (table == recent.documentsTable) return recent;
    if (table == noBriefing.documentsTable) return noBriefing;
    if (table == noBriefingAmana.documentsTable) return noBriefingAmana;
    if (table == archive.documentsTable) return archive;
    if (table == directionBranch.documentsTable) return directionBranch;
    return null;
  }
}
