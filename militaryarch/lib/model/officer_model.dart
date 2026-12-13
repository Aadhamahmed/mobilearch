class OfficerModel {
  final int? id;
  final String? branchCode;
  final String? branchName;
  final String rankName;
  final String officerName;
  final String? isFromManager; // 0 for not from manager, 1 for from manager
  final String? isFromDeputy; // 0 for not from deputy, 1 for from deputy
  final String officerNid;
  final String? assignmentEndDate;
  int? isComm = 0;
  final int isSub;
  bool isSelected;
  String? distributionNote = "";
  int? distributionType = 0; // 0 for معلومية , 1 for اساسي
  bool isDimmed = false;

  bool get isSubOfficer => isSub == 1;

  OfficerModel({
    this.id,
    this.branchCode,
    this.branchName,
    required this.rankName,
    required this.officerName,
    required this.officerNid,
    this.isSelected = false,
    this.isFromManager = "0.0",
    this.isFromDeputy = "0.0",
    this.distributionNote = "",
    this.distributionType = 0,
    this.assignmentEndDate,
    this.isComm = 0,
    this.isSub = 0,
    this.isDimmed = false,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'branch_code': branchCode,
        'branch_name': branchName,
        'rank_name': rankName,
        'is_from_manager': isFromManager ?? "0.0",
        'is_from_deputy': isFromDeputy ?? "0.0",
        'officer_name': officerName,
        'officer_nid': officerNid,
        'assignment_end_date': assignmentEndDate ?? DateTime.now().toString(),
        'is_comm': isComm ?? 0,
        'is_sub': isSub,
      };

  static int _asInt(dynamic value, [int fallback = 0]) {
    if (value == null) return fallback;
    if (value is bool) return value ? 1 : 0;
    if (value is int) return value;
    if (value is num) return value.toInt();
    final s = value.toString().trim().toLowerCase();
    if (s == 'true') return 1;
    if (s == 'false') return 0;
    return int.tryParse(s) ?? double.tryParse(s)?.toInt() ?? fallback;
  }

  static OfficerModel fromMap(Map<dynamic, dynamic> map) => OfficerModel(
        id: map['id'],
        branchCode: map['branch_code'],
        branchName: map['branch_name'],
        rankName: map['rank_name'],
        isFromManager: map['is_from_manager'] ?? "0.0",
        isFromDeputy: map['is_from_deputy'] ?? "0.0",
        officerName: map['officer_name'],
        officerNid: map['officer_nid'],
        isSelected: map['is_selected'] ?? false,
        assignmentEndDate:
            map['assignment_end_date'] ?? DateTime.now().toString(),
        isComm: map['is_comm'] ?? 0,
        isSub: _asInt(map['is_sub'] ?? map['IS_SUB']),
      );

  OfficerModel copyWith({
    int? id,
    String? branchCode,
    String? branchName,
    String? rankName,
    String? isFromManager,
    String? isFromDeputy,
    String? officerName,
    String? officerNid,
    bool? isSelected,
    String? distributionNote,
    int? distributionType,
    String? assignmentEndDate,
    int? isComm,
    int? isSub,
    bool? isDimmed,
  }) {
    return OfficerModel(
      id: id ?? this.id,
      branchCode: branchCode ?? this.branchCode,
      branchName: branchName ?? this.branchName,
      rankName: rankName ?? this.rankName,
      isFromManager: isFromManager ?? this.isFromManager,
      isFromDeputy: isFromDeputy ?? this.isFromDeputy,
      officerName: officerName ?? this.officerName,
      officerNid: officerNid ?? this.officerNid,
      isSelected: isSelected ?? this.isSelected,
      distributionNote: distributionNote ?? this.distributionNote,
      distributionType: distributionType ?? this.distributionType,
      assignmentEndDate: assignmentEndDate ?? this.assignmentEndDate,
      isComm: isComm ?? this.isComm,
      isSub: isSub ?? this.isSub,
      isDimmed: isDimmed ?? this.isDimmed,
    );
  }
}
