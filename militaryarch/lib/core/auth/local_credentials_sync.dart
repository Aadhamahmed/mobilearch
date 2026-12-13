import 'dart:convert';
import 'dart:io';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/real_api_mapper.dart';
import '../database/db_handler.dart';
import '../utils/military_rank_formatter.dart';
import '../../model/login_response_model.dart';

String _esc(String value) => value.replaceAll("'", "''");

/// بعد نجاح Login أونلاين: يحدّث كامل بيانات المستخدم في SQLite و SharedPreferences
/// حتى تتطابق تماماً في وضع الأوفلاين (الاسم، الوظيفة، الصورة، المستوى، الوحدة).
Future<void> syncOfflineCredentialsFromOnlineLogin({
  required String loginUsername,
  required String loginPassword,
  required LoginUserModel apiUser,
  SharedPreferences? sharedPreferences,
}) async {
  final username = loginUsername.trim();
  final password = loginPassword.trim();
  if (username.isEmpty || password.isEmpty || apiUser.role == 0) return;

  final db = SqlDb();
  final escUser = _esc(username);
  final escPass = _esc(password);
  final normalizedNid = RealApiMapper.normalizeNumericId(apiUser.nid);
  final role = apiUser.role;

  // تحديد الوظيفة إن كانت فارغة بناءً على مستوى الإدارة (mgr_level)
  var resolvedJobName = apiUser.jobName.trim();
  final mgr = RealApiMapper.normalizeNumericId(apiUser.mgrLevel ?? '');
  if (resolvedJobName.isEmpty) {
    if (mgr == '1') {
      resolvedJobName = 'المدير';
    } else if (mgr == '2') {
      resolvedJobName = 'النائب';
    }
  }

  // استخراج الاسم المنسق بالرتبة العسكرية (مثل: عميد / فلان)
  var resolvedDisplayName = apiUser.displayName.trim();
  if (resolvedDisplayName.isNotEmpty) {
    resolvedDisplayName = await MilitaryRankFormatter.ensureRankPrefix(
      db,
      displayName: resolvedDisplayName,
      rankId: apiUser.rankId,
      nid: normalizedNid,
    );
  }

  final escDisplayName = _esc(resolvedDisplayName);
  final escJobName = _esc(resolvedJobName);

  // استرجاع مسار الصورة المحلي المحفوظ مسبقاً لمنع استبداله بالقيمة الافتراضية
  String? existingLocalPhoto;
  try {
    final existingRows = await db.readData(
      normalizedNid.isNotEmpty
          ? "SELECT photo_path FROM users WHERE nid = '${_esc(normalizedNid)}' LIMIT 1"
          : "SELECT photo_path FROM users WHERE role = $role LIMIT 1",
    );
    if (existingRows.isNotEmpty) {
      final p = existingRows.first['photo_path']?.toString().trim() ?? '';
      if (p.isNotEmpty && p != 'commandor.png') {
        existingLocalPhoto = p;
      }
    }
  } catch (_) {}

  final adminBackup =
      sharedPreferences?.getString('admin_configured_commander_photo')?.trim() ?? '';
  if (adminBackup.isNotEmpty &&
      (existingLocalPhoto == null || existingLocalPhoto.isEmpty)) {
    existingLocalPhoto = adminBackup;
  }

  final apiPhotoTrimmed = apiUser.photoPath.trim();
  final bool apiHasValidRealPhoto = apiPhotoTrimmed.isNotEmpty &&
      apiPhotoTrimmed != 'commandor.png' &&
      File(apiPhotoTrimmed).existsSync();

  final resolvedPhoto = apiHasValidRealPhoto
      ? apiPhotoTrimmed
      : (existingLocalPhoto ??
          (apiPhotoTrimmed.isNotEmpty && apiPhotoTrimmed != 'commandor.png'
              ? apiPhotoTrimmed
              : ''));

  final escPhoto = _esc(resolvedPhoto);
  final escUnitName = _esc(apiUser.unitName.trim());
  final escUnitLogo = _esc(apiUser.unitLogoPath.trim());
  final escRank = _esc(apiUser.rankId.trim());
  final escMgrLevel = _esc(mgr);
  final escBranch = _esc(apiUser.branchCode?.trim() ?? '');
  final escLastLogin = _esc(apiUser.lastLogin.trim());

  final updateFields = <String>[
    "username = '$escUser'",
    "password = '$escPass'",
    if (escDisplayName.isNotEmpty) "display_name = '$escDisplayName'",
    if (escJobName.isNotEmpty) "job_name = '$escJobName'",
    if (escPhoto.isNotEmpty) "photo_path = '$escPhoto'",
    if (escUnitName.isNotEmpty) "unit_name = '$escUnitName'",
    if (escUnitLogo.isNotEmpty) "unit_logo_path = '$escUnitLogo'",
    if (escRank.isNotEmpty) "rank_id = '$escRank'",
    if (escMgrLevel.isNotEmpty) "mgr_level = '$escMgrLevel'",
    if (escBranch.isNotEmpty) "branch_code = '$escBranch'",
    if (escLastLogin.isNotEmpty) "last_login = '$escLastLogin'",
  ].join(', ');

  var affected = 0;

  if (normalizedNid.isNotEmpty) {
    affected = await db.updateData(
      "UPDATE users SET $updateFields WHERE nid = '${_esc(normalizedNid)}'",
    );
  }

  if (affected == 0) {
    final nidClause = normalizedNid.isNotEmpty
        ? ", nid = '${_esc(normalizedNid)}'"
        : '';
    affected = await db.updateData(
      "UPDATE users SET $updateFields$nidClause WHERE role = $role",
    );
  }

  if (affected == 0) {
    // إدراج المستخدم في قاعدة البيانات المحلية إذا لم يكن موجوداً
    await db.insertData(
      "INSERT OR REPLACE INTO users ("
      "nid, display_name, username, password, rank_id, photo_path, "
      "job_name, role, biometric_login, unit_name, unit_logo_path, last_login, branch_code, mgr_level"
      ") VALUES ("
      "'${_esc(normalizedNid)}', '$escDisplayName', '$escUser', '$escPass', '$escRank', '$escPhoto', "
      "'$escJobName', $role, ${apiUser.biometricLogin}, '$escUnitName', '$escUnitLogo', '$escLastLogin', '$escBranch', '$escMgrLevel'"
      ")",
    );
  }

  if (sharedPreferences != null) {
    await sharedPreferences.setString('username', username);
    await sharedPreferences.setString('password', password);
    if (mgr.isNotEmpty) {
      await sharedPreferences.setString('mgr_level', mgr);
    }

    final cacheMap = {
      'nid': normalizedNid,
      'display_name': resolvedDisplayName,
      'job_name': resolvedJobName,
      'username': username,
      'photo_path':
          resolvedPhoto.isNotEmpty ? resolvedPhoto : apiUser.photoPath.trim(),
      'unit_name': apiUser.unitName.trim(),
      'unit_logo_path': apiUser.unitLogoPath.trim(),
      'rank_id': apiUser.rankId.trim(),
      'mgr_level': mgr,
      'role': role,
      'branch_code': apiUser.branchCode?.trim() ?? '',
    };
    final encoded = jsonEncode(cacheMap);
    await sharedPreferences.setString('cached_user_profile_${username.toLowerCase()}', encoded);
    await sharedPreferences.setString('cached_user_profile_role_$role', encoded);
  }
}
