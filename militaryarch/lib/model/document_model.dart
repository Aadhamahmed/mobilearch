class DocumentModel {
  final int? id;
  final String documentId;
  final String documentNumber;
  final String documentTitle;
  final String documentSubject;
  final String documentDate;
  final String documentTime;
  final String fromDep;
  final String toDep;
  final String fromDistDep;
  final String security;
  final String priority;
  final String managerNotes;
  final String deputyNotes;
  final String managerFlag;
  final String deputyFlag;
  final String? subject;
  final String fromManager;
  final String fromDeputy;
  final int isChanged;
  final String? exportedDate;
  final String? importedDate;
  final String? lastModified;
  final int isDistributed;
  final int? isConfirmed;
  final String? docInNo;
  /// 0/1 — متابعة المكاتبة (checkedVAR)
  final int followUpFlag;
  /// تاريخ المتابعة بصيغة yyyy/MM/dd (finishmotab3adate)
  final String? followUpDate;
  /// تاريخ الورود/المكاتبة الأصلي (DOC_DATE)
  final String? docDate;
  /// توقيت الورود/المكاتبة الأصلي (DOC_TIME)
  final String? docTime;
  /// تاريخ التوزيع (tawze3date)
  final String? tawze3Date;
  /// توقيت التوزيع (tawze3time)
  final String? tawze3Time;

  DocumentModel({
    this.id,
    required this.documentId,
    required this.documentNumber,
    required this.documentTitle,
    required this.documentSubject,
    required this.documentDate,
    required this.documentTime,
    required this.fromDep,
    required this.toDep,
    required this.fromDistDep,
    required this.security,
    required this.priority,
    required this.managerNotes,
    required this.deputyNotes,
    required this.managerFlag,
    required this.deputyFlag,
    required this.fromManager,
    required this.fromDeputy,
    this.subject,
    this.isChanged = 0,
    this.exportedDate,
    this.importedDate,
    this.lastModified,
    this.isDistributed = 0,
    this.isConfirmed,
    this.docInNo,
    this.followUpFlag = 0,
    this.followUpDate,
    this.docDate,
    this.docTime,
    this.tawze3Date,
    this.tawze3Time,
  });

  /// تاريخ الورود الفعلي (DOC_DATE الأصلي، مع الرجوع لـ documentDate كبديل)
  String get effectiveDocDate {
    final d = docDate?.trim();
    if (d != null && d.isNotEmpty && d != 'null') return d;
    return documentDate;
  }

  /// توقيت الورود الفعلي (DOC_TIME الأصلي، مع الرجوع لـ documentTime كبديل)
  String get effectiveDocTime {
    final t = docTime?.trim();
    if (t != null && t.isNotEmpty && t != 'null') return t;
    return documentTime;
  }

  /// تاريخ التوزيع الفعلي إن وجد
  String get effectiveTawze3Date {
    final d = tawze3Date?.trim();
    if (d != null && d.isNotEmpty && d != 'null') return d;
    return documentDate;
  }

  /// توقيت التوزيع الفعلي إن وجد
  String get effectiveTawze3Time {
    final t = tawze3Time?.trim();
    if (t != null && t.isNotEmpty && t != 'null') return t;
    return documentTime;
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'document_id': documentId,
        'document_number': documentNumber,
        'document_title': documentTitle,
        'document_subject': documentSubject,
        'document_date': documentDate,
        'document_time': documentTime,
        'from_dep_code': fromDep,
        'to_dep_code': toDep,
        'from_dist_dep_code': fromDistDep,
        'security': security,
        'priority': priority,
        'manager_notes': managerNotes,
        'deputy_notes': deputyNotes,
        'manager_flag': managerFlag,
        'deputy_flag': deputyFlag,
        'subject': subject,
        'from_manager': fromManager,
        'from_deputy_flag': fromDeputy,
        'is_changed': isChanged,
        'exported_date': exportedDate,
        'imported_date': importedDate,
        'last_modified': lastModified,
        'is_distributed': isDistributed,
        'is_confirmed': isConfirmed,
        'doc_in_no': docInNo,
        'follow_up_flag': followUpFlag,
        'follow_up_date': followUpDate,
        'doc_date': docDate,
        'doc_time': docTime,
        'tawze3_date': tawze3Date,
        'tawze3_time': tawze3Time,
      };

  static DocumentModel fromMap(Map<dynamic, dynamic> map) => DocumentModel(
        id: map['id'],
        documentId: map['document_id']?.toString() ?? '',
        documentNumber: map['document_number']?.toString() ?? '',
        documentTitle: map['document_title']?.toString() ?? '',
        documentSubject: map['document_subject']?.toString() ?? '',
        documentDate: map['document_date']?.toString() ?? '',
        documentTime: map['document_time']?.toString() ?? '',
        fromDep: map['from_dep_code']?.toString() ?? '',
        toDep: map['to_dep_code']?.toString() ?? '',
        fromDistDep: map['from_dist_dep_code']?.toString() ?? '',
        security: map['security_code']?.toString() ?? '',
        priority: map['priority_code']?.toString() ?? '',
        managerNotes: map['manager_notes']?.toString() ?? '',
        deputyNotes: map['deputy_notes']?.toString() ?? '',
        managerFlag: map['manager_flag']?.toString() ?? '',
        deputyFlag: map['deputy_flag']?.toString() ?? '',
        subject: map['subject']?.toString(),
        fromManager: map['from_manager_flag']?.toString() ?? '',
        fromDeputy: map['from_deputy_flag']?.toString() ?? '0',
        isChanged: _asInt(map['is_changed']),
        exportedDate: map['exported_date']?.toString(),
        importedDate: map['imported_date']?.toString(),
        lastModified: map['last_modified']?.toString(),
        isDistributed: _asInt(map['is_distributed']),
        isConfirmed: map['is_confirmed'] == null
            ? null
            : _asInt(map['is_confirmed']),
        docInNo: map['doc_in_no']?.toString(),
        followUpFlag: _asInt(map['follow_up_flag']),
        followUpDate: map['follow_up_date']?.toString(),
        docDate: (map['doc_date'] ?? map['DOC_DATE'])?.toString(),
        docTime: (map['doc_time'] ?? map['DOC_TIME'])?.toString(),
        tawze3Date: (map['tawze3_date'] ?? map['tawze3date'] ?? map['TAWZE3DATE'])?.toString(),
        tawze3Time: (map['tawze3_time'] ?? map['tawze3time'] ?? map['TAWZE3TIME'])?.toString(),
      );

  static int _asInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  DocumentModel copyWith({
    int? id,
    String? documentId,
    String? documentNumber,
    String? documentTitle,
    String? documentSubject,
    String? documentDate,
    String? documentTime,
    String? fromDep,
    String? toDep,
    String? fromDistDep,
    String? security,
    String? priority,
    String? managerNotes,
    String? deputyNotes,
    String? managerFlag,
    String? deputyFlag,
    String? subject,
    String? fromManager,
    String? fromDeputy,
    int? isChanged,
    String? exportedDate,
    String? importedDate,
    String? lastModified,
    int? isDistributed,
    int? isConfirmed,
    String? docInNo,
    int? followUpFlag,
    String? followUpDate,
    String? docDate,
    String? docTime,
    String? tawze3Date,
    String? tawze3Time,
  }) =>
      DocumentModel(
        id: id ?? this.id,
        documentId: documentId ?? this.documentId,
        documentNumber: documentNumber ?? this.documentNumber,
        documentTitle: documentTitle ?? this.documentTitle,
        documentSubject: documentSubject ?? this.documentSubject,
        documentDate: documentDate ?? this.documentDate,
        documentTime: documentTime ?? this.documentTime,
        fromDep: fromDep ?? this.fromDep,
        toDep: toDep ?? this.toDep,
        fromDistDep: fromDistDep ?? this.fromDistDep,
        security: security ?? this.security,
        priority: priority ?? this.priority,
        managerNotes: managerNotes ?? this.managerNotes,
        deputyNotes: deputyNotes ?? this.deputyNotes,
        managerFlag: managerFlag ?? this.managerFlag,
        deputyFlag: deputyFlag ?? this.deputyFlag,
        subject: subject ?? this.subject,
        fromManager: fromManager ?? this.fromManager,
        fromDeputy: fromDeputy ?? this.fromDeputy,
        isChanged: isChanged ?? this.isChanged,
        exportedDate: exportedDate ?? this.exportedDate,
        importedDate: importedDate ?? this.importedDate,
        lastModified: lastModified ?? this.lastModified,
        isDistributed: isDistributed ?? this.isDistributed,
        isConfirmed: isConfirmed ?? this.isConfirmed,
        docInNo: docInNo ?? this.docInNo,
        followUpFlag: followUpFlag ?? this.followUpFlag,
        followUpDate: followUpDate ?? this.followUpDate,
        docDate: docDate ?? this.docDate,
        docTime: docTime ?? this.docTime,
        tawze3Date: tawze3Date ?? this.tawze3Date,
        tawze3Time: tawze3Time ?? this.tawze3Time,
      );
}
