import 'dart:io';
import 'package:get/get.dart';
import '../api/real_api_mapper.dart';
import '../database/db_handler.dart';
import '../services/services.dart';
import '../utils/military_rank_formatter.dart';
import '../../model/login_response_model.dart';

/// حقول العرض في شاشة الترحيب — تُؤخذ من SQLite عند تطابق المستخدم المحلي.
const _localWelcomeFields = [
  'display_name',
  'photo_path',
  'job_name',
  'unit_name',
  'unit_logo_path',
];

/// أرقام قومية افتراضية من الـ seeder — لا تُعتبر ربطاً حقيقياً بالقائد.
const _placeholderNids = {'12345678912345'};

String _esc(String value) => value.replaceAll("'", "''");

bool _nidsMatch(dynamic a, dynamic b) {
  final na = RealApiMapper.normalizeNumericId(a);
  final nb = RealApiMapper.normalizeNumericId(b);
  return na.isNotEmpty && nb.isNotEmpty && na == nb;
}

bool _isPlaceholderOrEmptyNid(dynamic nid) {
  final normalized = RealApiMapper.normalizeNumericId(nid);
  return normalized.isEmpty || _placeholderNids.contains(normalized);
}

/// يبحث عن مستخدم محلي لدمج شاشة الترحيب:
/// 1) بالرقم القومي
/// 2) للقائد (role=3): صف القائد الوحيد إذا الرقم المحلي غير مربوط بعد أو متطابق
Future<Map<String, dynamic>?> findLocalUserForWelcome({
  required String nid,
  required int role,
}) async {
  final normalized = RealApiMapper.normalizeNumericId(nid);
  if (normalized.isEmpty) return null;

  final db = SqlDb();
  final byNid = await db.readData(
    "SELECT * FROM users WHERE nid = '${_esc(normalized)}' LIMIT 1",
  );
  if (byNid.isNotEmpty) {
    return Map<String, dynamic>.from(byNid.first);
  }

  if (role != 3) return null;

  final commander = await db.readData(
    'SELECT * FROM users WHERE role = 3 LIMIT 1',
  );
  if (commander.isEmpty) return null;

  final local = Map<String, dynamic>.from(commander.first);
  if (_nidsMatch(local['nid'], normalized) ||
      _isPlaceholderOrEmptyNid(local['nid'])) {
    return local;
  }

  return null;
}

Map<String, dynamic> buildWelcomeUserData({
  required LoginUserModel apiUser,
  Map<String, dynamic>? localUser,
}) {
  var resolvedJobName = apiUser.jobName.trim();
  final mgr = RealApiMapper.normalizeNumericId(apiUser.mgrLevel ?? '');
  if (resolvedJobName.isEmpty) {
    if (mgr == '1') {
      resolvedJobName = 'المدير';
    } else if (mgr == '2') {
      resolvedJobName = 'النائب';
    }
  }

  final data = <String, dynamic>{
    'nid': apiUser.nid,
    'display_name': apiUser.displayName,
    'username': apiUser.username,
    'rank_id': apiUser.rankId,
    'photo_path': apiUser.photoPath,
    'job_name': resolvedJobName,
    'role': apiUser.role,
    'biometric_login': apiUser.biometricLogin,
    'unit_name': apiUser.unitName,
    'unit_logo_path': apiUser.unitLogoPath,
    'last_login': apiUser.lastLogin,
    'branch_code': apiUser.branchCode,
    'mgr_level': mgr,
    'hia_unit_code': apiUser.hiaUnitCode,
    'calc_tnz_unit_code': apiUser.calcTnzUnitCode,
  };

  if (localUser != null) {
    for (final field in _localWelcomeFields) {
      final localValue = localUser[field]?.toString().trim() ?? '';
      if (localValue.isNotEmpty) {
        if (field == 'display_name') {
          // إذا كان اسم API يحتوي على الرتبة العسكرية بينما الاسم المحلي لا يحتوي عليها
          if (MilitaryRankFormatter.hasRankPrefix(apiUser.displayName) &&
              !MilitaryRankFormatter.hasRankPrefix(localValue)) {
            // نحتفظ باسم API المنسق بالرتبة
            continue;
          }
        }
        if (field == 'photo_path') {
          // إذا كان المسار المحلي لملف حقيقي أو غير افتراضي فهو أولى دائماً
          if (File(localValue).existsSync() ||
              (localValue != 'commandor.png' &&
                  apiUser.photoPath == 'commandor.png')) {
            data['photo_path'] = localValue;
            continue;
          }
        }
        data[field] = localValue;
      }
    }
  }

  // استعادة الصورة المحفوظة للأدمن إذا لم تكن موجودة أو كانت dummy
  final currentPhoto = data['photo_path']?.toString().trim() ?? '';
  if (currentPhoto.isEmpty ||
      currentPhoto == 'commandor.png' ||
      !File(currentPhoto).existsSync()) {
    if (Get.isRegistered<MyServices>()) {
      final adminPhoto = Get.find<MyServices>()
              .sharedPreferences
              .getString('admin_configured_commander_photo')
              ?.trim() ??
          '';
      if (adminPhoto.isNotEmpty && File(adminPhoto).existsSync()) {
        data['photo_path'] = adminPhoto;
      }
    }
  }

  // التأكد من تنسيق الاسم إذا كانت الرتبة متوفرة
  final finalName = data['display_name']?.toString().trim() ?? '';
  if (finalName.isNotEmpty) {
    data['display_name'] = MilitaryRankFormatter.formatRankAndName(finalName);
  }

  return data;
}
