class BranchModel {
  final int? id;
  final String branchName;
  final String branchHeadNid;
  final String branchCode;
  final int isMainBranch;
  final int isSub;
  bool isSelected;
  String? isFromManager = "0.0"; // 0 for not from manager, 1 for from manager
  String? isFromDeputy = "0.0"; // 0 for not from deputy, 1 for from deputy
  int? distributionType = 0; // 0 for معلومية (default), 1 for اساسي
  bool isDimmed = false;

  bool get isSubBranch => isSub == 1;

  BranchModel({
    this.id,
    required this.branchName,
    required this.branchCode,
    required this.branchHeadNid,
    required this.isMainBranch,
    this.isSub = 0,
    this.isSelected = false,
    this.distributionType = 0,
    this.isFromManager = "0.0",
    this.isFromDeputy = "0.0",
    this.isDimmed = false,
  });

  Map<String, dynamic> toMap() => {
        'id': id,
        'branch_head_nid': branchHeadNid,
        'branch_name': branchName,
        'branch_code': branchCode,
        'is_main_branch': isMainBranch,
        'is_sub': isSub,
        'is_from_manager': isFromManager ?? "0.0",
        'is_from_deputy': isFromDeputy ?? "0.0",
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

  static BranchModel fromMap(Map<dynamic, dynamic> map) => BranchModel(
      id: map['id'] is num ? (map['id'] as num).toInt() : map['id'],
      branchHeadNid: map['branch_head_nid']?.toString() ?? '',
      branchName: map['branch_name']?.toString() ?? '',
      branchCode: map['branch_code']?.toString() ?? '',
      isFromManager: map['is_from_manager']?.toString() ?? "0.0",
      isFromDeputy: map['is_from_deputy']?.toString() ?? "0.0",
      isSelected: map['isSelected'] == true,
      distributionType: _asInt(map['MAIN_FLAG']),
      isMainBranch: _asInt(map['is_main_branch']),
      isSub: _asInt(map['is_sub'] ?? map['IS_SUB']));

  BranchModel copyWith({
    int? id,
    String? branchName,
    String? branchCode,
    String? branchHeadNid,
    int? isSub,
    bool? isSelected,
    String? isFromManager,
    String? isFromDeputy,
    int? distributionType,
    bool? isDimmed,
  }) {
    return BranchModel(
      id: id ?? this.id,
      branchName: branchName ?? this.branchName,
      branchCode: branchCode ?? this.branchCode,
      branchHeadNid: branchHeadNid ?? this.branchHeadNid,
      isMainBranch: isMainBranch,
      isSub: isSub ?? this.isSub,
      isFromManager: isFromManager ?? this.isFromManager,
      isFromDeputy: isFromDeputy ?? this.isFromDeputy,
      isSelected: isSelected ?? this.isSelected,
      distributionType: distributionType ?? this.distributionType,
      isDimmed: isDimmed ?? this.isDimmed,
    );
  }
}
