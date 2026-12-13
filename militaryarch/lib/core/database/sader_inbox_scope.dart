import '../sync/file_download_status.dart';

enum SaderInboxSource { recent, archive }

/// جداول وإعدادات كل صندوق صادر — عزل كامل بين الصادر حديثاً وأرشيف الصادر.
class SaderInboxScope {
  const SaderInboxScope({
    required this.source,
    required this.documentsTable,
    required this.filesTable,
    required this.relatedTable,
    required this.timelineTable,
    required this.storagePrefKey,
    required this.inboxKind,
    required this.isReadOnly,
    required this.syncContextLabel,
  });

  final SaderInboxSource source;
  final String documentsTable;
  final String filesTable;
  final String relatedTable;
  final String timelineTable;
  final String storagePrefKey;
  final DocumentInboxKind inboxKind;
  final bool isReadOnly;
  final String syncContextLabel;

  static const recent = SaderInboxScope(
    source: SaderInboxSource.recent,
    documentsTable: 'documentsSader',
    filesTable: 'documentFilesSader',
    relatedTable: 'relatedDocumentsSader',
    timelineTable: 'timeLineSader',
    storagePrefKey: 'extracted_zip_path_sader',
    inboxKind: DocumentInboxKind.sader,
    isReadOnly: false,
    syncContextLabel: 'صادر حديثاً',
  );

  static const archive = SaderInboxScope(
    source: SaderInboxSource.archive,
    documentsTable: 'documentsSaderArchive',
    filesTable: 'documentFilesSaderArchive',
    relatedTable: 'relatedDocumentsSaderArchive',
    timelineTable: 'timeLineSaderArchive',
    storagePrefKey: 'extracted_zip_path_sader_archive',
    inboxKind: DocumentInboxKind.saderArchive,
    isReadOnly: true,
    syncContextLabel: 'أرشيف الصادر',
  );

  static SaderInboxScope fromSource(SaderInboxSource source) {
    switch (source) {
      case SaderInboxSource.recent:
        return recent;
      case SaderInboxSource.archive:
        return archive;
    }
  }

  static SaderInboxScope? fromDocumentsTable(String table) {
    if (table == recent.documentsTable) return recent;
    if (table == archive.documentsTable) return archive;
    return null;
  }
}
