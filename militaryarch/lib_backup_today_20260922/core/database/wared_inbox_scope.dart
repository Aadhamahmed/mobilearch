import '../sync/file_download_status.dart';

enum WaredInboxSource { recent, noBriefing, archive }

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

  static WaredInboxScope fromSource(WaredInboxSource source) {
    switch (source) {
      case WaredInboxSource.recent:
        return recent;
      case WaredInboxSource.noBriefing:
        return noBriefing;
      case WaredInboxSource.archive:
        return archive;
    }
  }

  static WaredInboxScope? fromDocumentsTable(String table) {
    if (table == recent.documentsTable) return recent;
    if (table == noBriefing.documentsTable) return noBriefing;
    if (table == archive.documentsTable) return archive;
    return null;
  }
}
