enum FileDownloadStatus {
  notStarted,
  pending,
  downloading,
  downloaded,
  failed,
}

enum DocumentInboxKind {
  wared,
  waredNoBriefing,
  waredNoBriefingAmana,
  waredArchive,
  waredDirectionBranch,
  sader,
  saderArchive,
}

extension DocumentInboxKindX on DocumentInboxKind {
  String get filesTable {
    switch (this) {
      case DocumentInboxKind.wared:
        return 'documentFiles';
      case DocumentInboxKind.waredNoBriefing:
        return 'documentFilesNoBriefing';
      case DocumentInboxKind.waredNoBriefingAmana:
        return 'documentFilesNoBriefingAmana';
      case DocumentInboxKind.waredArchive:
        return 'documentFilesArchive';
      case DocumentInboxKind.waredDirectionBranch:
        return 'documentFilesDirectionBranch';
      case DocumentInboxKind.sader:
        return 'documentFilesSader';
      case DocumentInboxKind.saderArchive:
        return 'documentFilesSaderArchive';
    }
  }

  String get storagePrefKey {
    switch (this) {
      case DocumentInboxKind.wared:
        return 'extracted_zip_path_wared';
      case DocumentInboxKind.waredNoBriefing:
        return 'extracted_zip_path_wared_no_briefing';
      case DocumentInboxKind.waredNoBriefingAmana:
        return 'extracted_zip_path_wared_no_briefing_amana';
      case DocumentInboxKind.waredArchive:
        return 'extracted_zip_path_wared_archive';
      case DocumentInboxKind.waredDirectionBranch:
        return 'extracted_zip_path_wared_direction_branch';
      case DocumentInboxKind.sader:
        return 'extracted_zip_path_sader';
      case DocumentInboxKind.saderArchive:
        return 'extracted_zip_path_sader_archive';
    }
  }

  String get label {
    switch (this) {
      case DocumentInboxKind.wared:
        return 'وارد';
      case DocumentInboxKind.waredNoBriefing:
        return 'وارد بدون إحاطة';
      case DocumentInboxKind.waredNoBriefingAmana:
        return 'أمانة بدون إحاطة';
      case DocumentInboxKind.waredArchive:
        return 'أرشيف الوارد';
      case DocumentInboxKind.waredDirectionBranch:
        return 'وارد اتجاه/الفرع';
      case DocumentInboxKind.sader:
        return 'صادر';
      case DocumentInboxKind.saderArchive:
        return 'أرشيف الصادر';
    }
  }

  String queueKey(String docId) => '$name:$docId';
}
