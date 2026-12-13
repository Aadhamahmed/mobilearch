class DocumentModelSader {
  final int? id;
  final String documentId;
  final String documentNumber;
  final String documentTitle;
  final String documentSubject;
  final String documentDate;
  final String documentTime;
  final String fromDep;
  final String toDep;
  final String security;
  final String priority;
  final int isChanged;
  final String? exportedDate;
  final String? importedDate;
  final String? lastModified;
  final int isConfirmed;
  final String? topLevel;
  final String sender;
  final String? senderRank;
  final String lastSender;
  final String? lastSenderRank;
  final String? serverSyncedAt;

  DocumentModelSader({
    this.id,
    required this.documentId,
    required this.documentNumber,
    required this.documentTitle,
    required this.documentSubject,
    required this.documentDate,
    required this.documentTime,
    required this.fromDep,
    required this.toDep,
    required this.security,
    required this.priority,
    this.isChanged = 0,
    this.exportedDate,
    this.importedDate,
    this.lastModified,
    this.isConfirmed = 0,
    this.topLevel,
    required this.sender,
    this.senderRank,
    required this.lastSender,
    this.lastSenderRank,
    this.serverSyncedAt,
  });

  String get senderWithRank =>
      _joinRankAndName(senderRank, sender, separator: ' / ');

  String get lastSenderWithRank =>
      _joinRankAndName(lastSenderRank, lastSender, separator: ' / ');

  static String _joinRankAndName(String? rank, String? name,
      {String separator = ' '}) {
    final safeRank = rank ?? '';
    final safeName = name ?? '';
    if (safeRank.isEmpty) return safeName;
    if (safeName.isEmpty) return safeRank;
    return '$safeRank$separator$safeName';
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
        'security': security,
        'priority': priority,
        'is_changed': isChanged,
        'exported_date': exportedDate,
        'imported_date': importedDate,
        'last_modified': lastModified,
        'is_confirmed': isConfirmed,
        'top_level': topLevel,
        'sender': sender,
        'sender_rank': senderRank ?? '',
        'last_sender': lastSender,
        'last_sender_rank': lastSenderRank ?? '',
        'server_synced_at': serverSyncedAt,
      };

  static DocumentModelSader fromMap(Map<dynamic, dynamic> map) =>
      DocumentModelSader(
        id: map['id'],
        documentId: map['document_id']?.toString() ?? '',
        documentNumber: map['document_number']?.toString() ?? '',
        documentTitle: map['document_title']?.toString() ?? '',
        documentSubject: map['document_subject']?.toString() ?? '',
        documentDate: map['document_date']?.toString() ?? '',
        documentTime: map['document_time']?.toString() ?? '',
        fromDep: (map['from_dep_display'] ?? map['from_dep_code'])?.toString() ??
            '',
        toDep: map['to_dep_code']?.toString() ?? '',
        security: map['security_code']?.toString() ?? '',
        priority: map['priority_code']?.toString() ?? '',
        isChanged: map['is_changed'] is int
            ? map['is_changed'] as int
            : int.tryParse(map['is_changed']?.toString() ?? '') ?? 0,
        exportedDate: map['exported_date']?.toString(),
        importedDate: map['imported_date']?.toString(),
        lastModified: map['last_modified']?.toString(),
        isConfirmed: map['is_confirmed'] is int
            ? map['is_confirmed'] as int
            : int.tryParse(map['is_confirmed']?.toString() ?? '') ?? 0,
        topLevel: map['top_level']?.toString() ?? '',
        sender: map['sender']?.toString() ?? '',
        senderRank: map['sender_rank']?.toString(),
        lastSender: map['last_sender']?.toString() ?? '',
        lastSenderRank: map['last_sender_rank']?.toString(),
        serverSyncedAt: map['server_synced_at']?.toString(),
      );
}
