import '../core/api/real_api_mapper.dart';

/// Model لـ response الـ POST /auth/login
class LoginResponseModel {
  final bool success;
  final String token;
  final LoginUserModel user;

  LoginResponseModel({
    required this.success,
    required this.token,
    required this.user,
  });

  factory LoginResponseModel.fromJson(Map<String, dynamic> json) {
    return LoginResponseModel(
      success: json['success'] as bool? ?? false,
      token: json['token']?.toString() ?? '',
      user: LoginUserModel.fromJson(_extractUserMap(json['user'])),
    );
  }

  static Map<String, dynamic> _extractUserMap(dynamic user) {
    if (user is Map<String, dynamic>) return user;
    if (user is Map) return Map<String, dynamic>.from(user);
    if (user is List && user.isNotEmpty && user.first is Map) {
      return Map<String, dynamic>.from(user.first as Map);
    }
    return {};
  }

  Map<String, dynamic> toJson() => {
        'success': success,
        'token': token,
        'user': user.toJson(),
      };
}

// ─────────────────────────────────────────────
/// بيانات المستخدم الواردة في login response
class LoginUserModel {
  final String nid;
  final String displayName;
  final String username;
  final String rankId;
  final String photoPath;
  final String jobName;
  final int role;
  final int biometricLogin;
  final String unitName;
  final String unitLogoPath;
  final String lastLogin;
  final String? branchCode;
  final String? mgrLevel;
  final String? hiaUnitCode;
  final String? calcTnzUnitCode;

  LoginUserModel({
    required this.nid,
    required this.displayName,
    required this.username,
    required this.rankId,
    required this.photoPath,
    required this.jobName,
    required this.role,
    required this.biometricLogin,
    required this.unitName,
    required this.unitLogoPath,
    required this.lastLogin,
    this.branchCode,
    this.mgrLevel,
    this.hiaUnitCode,
    this.calcTnzUnitCode,
  });

  factory LoginUserModel.fromJson(Map<String, dynamic> json) {
    String field(String upper, String lower) =>
        json[upper]?.toString() ?? json[lower]?.toString() ?? '';

    int intField(String upper, String lower) {
      final value = json[upper] ?? json[lower];
      if (value is num) return value.toInt();
      return int.tryParse(value?.toString() ?? '') ?? 0;
    }

    String? optionalNumericId(String upper, String lower) {
      final value = json[upper] ?? json[lower];
      if (value == null) return null;
      final text = RealApiMapper.normalizeNumericId(value);
      return text.isEmpty ? null : text;
    }

    final photo = field('PHOTO_PATH', 'photo_path');
    final unitLogo = field('UNIT_LOGO_PATH', 'unit_logo_path');
    final hiaUnitCode =
        RealApiMapper.normalizeNumericId(json['HIA_UNIT_CODE'] ?? json['hia_unit_code']);
    final calcUnitCode = RealApiMapper.normalizeNumericId(
      json['CALC_TNZ_UNIT_CODE'] ?? json['calc_tnz_unit_code'],
    );

    return LoginUserModel(
      nid: RealApiMapper.normalizeNumericId(json['NID'] ?? json['nid']),
      displayName: field('DISPLAY_NAME', 'display_name'),
      username: field('USERNAME', 'username'),
      rankId: RealApiMapper.normalizeNumericId(json['RANK_ID'] ?? json['rank_id']),
      photoPath: photo.isEmpty ? 'commandor.png' : photo,
      jobName: field('JOB_NAME', 'job_name'),
      role: intField('ROLE', 'role'),
      biometricLogin: intField('BIOMETRIC_LOGIN', 'biometric_login'),
      unitName: field('UNIT_NAME', 'unit_name'),
      unitLogoPath: unitLogo.isEmpty ? 'unitlogo.png' : unitLogo,
      lastLogin: field('LAST_LOGIN', 'last_login'),
      branchCode: optionalNumericId('BRANCH_CODE', 'branch_code'),
      mgrLevel: optionalNumericId('MGR_LEVEL', 'mgr_level'),
      hiaUnitCode: hiaUnitCode.isNotEmpty ? hiaUnitCode : calcUnitCode,
      calcTnzUnitCode: calcUnitCode.isNotEmpty ? calcUnitCode : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'nid': nid,
        'display_name': displayName,
        'username': username,
        'rank_id': rankId,
        'photo_path': photoPath,
        'job_name': jobName,
        'role': role,
        'biometric_login': biometricLogin,
        'unit_name': unitName,
        'unit_logo_path': unitLogoPath,
        'last_login': lastLogin,
        'branch_code': branchCode,
        'mgr_level': mgrLevel,
        'hia_unit_code': hiaUnitCode,
        'calc_tnz_unit_code': calcTnzUnitCode,
      };
}
