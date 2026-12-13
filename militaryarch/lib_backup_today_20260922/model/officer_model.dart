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
  bool isSelected;
  String? distributionNote = "";
  int? distributionType = 0; // 0 for معلومية , 1 for اساسي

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
      };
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
    );
  }
}
