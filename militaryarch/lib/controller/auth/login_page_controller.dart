import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:get/get.dart';
import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/constant/routes.dart';
import '../../core/api/app_mode.dart';
import '../../core/api/firmwork_api.dart';
import '../../core/api/unit_tamam_store.dart';
import '../../core/api/definition_cache.dart';
import '../../core/api/real_api_mapper.dart';
import '../../core/api/i_api_service.dart';
import '../../core/auth/local_credentials_sync.dart';
import '../../core/auth/remember_me_session.dart';
import '../../core/commitments/commitment_reminder_service.dart';
import '../../core/notes/note_reminder_service.dart';
import '../../core/auth/user_welcome_profile_merge.dart';
import '../../core/database/definition_local_backup.dart';
import '../../core/functions/validation_input.dart';
import '../../core/services/connection_service.dart';
import '../../core/services/services.dart';
import '../../view/widgets/login/offline_login_confirm_dialog.dart';
import '../../core/database/db_handler.dart';
import '../../core/database/officer_rank_resolver.dart';
import '../../core/utils/military_rank_formatter.dart';
import '../../core/sync/tasherat_definition_sync.dart';
import '../../model/login_response_model.dart';

class LoginPageController extends GetxController {
  final MyServices myServices = Get.find<MyServices>();
  final ConnectionService _conn = Get.find<ConnectionService>();
  final SqlDb _db = SqlDb();

  final formKey = GlobalKey<FormState>();
  final TextEditingController usernameController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final FocusNode usernameFocus = FocusNode();
  final FocusNode passwordFocus = FocusNode();

  final RxBool isLoading = false.obs;
  final RxString error = ''.obs;
  final RxBool isKeyboardVisible = false.obs;
  final RxBool rememberMe = false.obs;

  void updateKeyboardVisibility(BuildContext context) {
    final keyboardHeight = MediaQuery.of(context).viewInsets.bottom;
    isKeyboardVisible.value = keyboardHeight > 0;
  }

  @override
  void onInit() {
    super.onInit();
    usernameFocus.addListener(_handleFocusChange);
    passwordFocus.addListener(_handleFocusChange);
    _restoreRememberedCredentials();
  }

  void _restoreRememberedCredentials() {
    final prefs = myServices.sharedPreferences;
    rememberMe.value = RememberMeSession.isEnabled(prefs);
    if (!rememberMe.value) return;
    final username = prefs.getString('username') ?? '';
    final password = prefs.getString('password') ?? '';
    if (username.isNotEmpty) usernameController.text = username;
    if (password.isNotEmpty) passwordController.text = password;
  }

  void _handleFocusChange() {
    if (Get.context != null) updateKeyboardVisibility(Get.context!);
  }

  void _ensureCommanderInboxDateDefaults() {
    RememberMeSession.ensureCommanderInboxDateDefaults();
  }

  Future<void> _persistRememberPreference() async {
    await RememberMeSession.persistAfterLogin(
      prefs: myServices.sharedPreferences,
      remember: rememberMe.value,
      username: usernameController.text,
      password: passwordController.text,
    );
  }

  @override
  void onClose() {
    usernameController.dispose();
    passwordController.dispose();
    usernameFocus.removeListener(_handleFocusChange);
    passwordFocus.removeListener(_handleFocusChange);
    usernameFocus.dispose();
    passwordFocus.dispose();
    super.onClose();
  }

  bool validateForm() => formKey.currentState?.validate() ?? false;

  String? validateUsername(String? value) =>
      validateInput(value ?? '', 3, 40, 'username');

  String? validatePassword(String? value) =>
      validateInput(value ?? '', 3, 40, 'password');

  Future<void> login() async {
    if (!validateForm()) return;

    isLoading.value = true;
    error.value = '';

    print('🔐 [LOGIN] mode=${_conn.currentMode.value}  user=${usernameController.text.trim()}');

    try {
      switch (_conn.currentMode.value) {

        // ── في نت → API الحقيقي ────────────────────────────────────
        case AppMode.online:
          print('🔐 [LOGIN] → _loginApi()');
          await _loginApi();
          break;

        // ── لا نت → SQLite فقط ────────────────────────────────────
        case AppMode.offline:
          print('🔐 [LOGIN] → _loginOffline()');
          await _loginOffline();
          break;
      }
    } finally {
      isLoading.value = false;
    }
  }

  // ── Login من SQLite المحلي (لا نت) ───────────────────────────
  Future<void> _loginOffline() async {
    final user = await _findOfflineUser();
    if (user == null) {
      error.value = 'اسم المستخدم أو كلمة المرور غير صحيحة';
      return;
    }

    final context = Get.context;
    if (context == null || !context.mounted) return;

    isLoading.value = false;
    final confirmed = await showOfflineLoginConfirmDialog(context);
    if (confirmed != true) return;

    isLoading.value = true;

    // إثراء بيانات المستخدم بالاسم والوظيفة من الذاكرة المؤقتة لضمان ظهورها تماماً كالأونلاين
    await _enrichOfflineUser(user);

    myServices.setUserData(Map<String, dynamic>.from(user));
    final offMgrLevel = RealApiMapper.normalizeNumericId(user['mgr_level']);
    if (offMgrLevel == '1' || offMgrLevel == '2') {
      await myServices.sharedPreferences.setString('mgr_level', offMgrLevel);
    } else {
      await myServices.sharedPreferences.setString('mgr_level', '');
    }
    await _persistRememberPreference();
    final role = user['role'] as int;
    if (role == 3) {
      _ensureCommanderInboxDateDefaults();
    }
    _startFirmworkLogin();
    _navigateByRole(role);
  }

  Future<void> _enrichOfflineUser(Map<String, dynamic> user) async {
    final username = usernameController.text.trim().toLowerCase();
    final prefs = myServices.sharedPreferences;

    // 1. استرجاع الملف التعريفي المحفوظ من الشاشات السابقة
    Map<String, dynamic>? cachedProfile;
    final cachedStr = prefs.getString('cached_user_profile_$username') ??
        prefs.getString('cached_user_profile_role_${user['role']}');
    if (cachedStr != null) {
      try {
        final decoded = jsonDecode(cachedStr);
        if (decoded is Map<String, dynamic>) {
          cachedProfile = decoded;
        }
      } catch (_) {}
    }

    // 2. فحص كائن login_user المحفوظ من تسجيل الدخول الأونلاين
    Map<String, dynamic>? loginUserJson;
    final loginUserStr = prefs.getString('login_user');
    if (loginUserStr != null) {
      try {
        final decoded = jsonDecode(loginUserStr);
        if (decoded is Map<String, dynamic>) {
          loginUserJson = decoded;
        }
      } catch (_) {}
    }

    // 3. فحص user_data السابق
    Map<String, dynamic>? prevUserData;
    final userDataStr = prefs.getString('user_data');
    if (userDataStr != null) {
      try {
        final decoded = jsonDecode(userDataStr);
        if (decoded is Map<String, dynamic>) {
          prevUserData = decoded;
        }
      } catch (_) {}
    }

    String getField(String key) {
      final val = user[key]?.toString().trim() ?? '';
      if (val.isNotEmpty && val != 'No Name Available' && val != 'No Job Available') return val;
      if (cachedProfile != null) {
        final cVal = cachedProfile[key]?.toString().trim() ?? '';
        if (cVal.isNotEmpty) return cVal;
      }
      if (loginUserJson != null) {
        final lVal = loginUserJson[key]?.toString().trim() ?? '';
        if (lVal.isNotEmpty) return lVal;
      }
      if (prevUserData != null) {
        final pVal = prevUserData[key]?.toString().trim() ?? '';
        if (pVal.isNotEmpty) return pVal;
      }
      return '';
    }

    // استخراج اسم القائد (display_name) مع الرتبة العسكرية (مثل: عميد / فلان)
    var displayName = '';

    // أ) التحقق من كائن login_user المحفوظ من الأونلاين إذا كان به رتبة
    if (loginUserJson != null) {
      final luName = loginUserJson['display_name']?.toString().trim() ?? '';
      if (luName.isNotEmpty && luName != 'No Name Available') {
        if (MilitaryRankFormatter.hasRankPrefix(luName)) {
          displayName = MilitaryRankFormatter.formatRankAndName(luName);
        }
      }
    }

    // ب) إذا لم نجد اسماً برتبة، نأخذ الاسم المحفوظ
    if (displayName.isEmpty) {
      displayName = getField('display_name');
    }

    // ج) إذا كان الاسم فارغاً، نحاول الاستعلام من جدول الضباط المحلي
    if (displayName.isEmpty) {
      try {
        final nid = user['nid']?.toString() ?? '';
        final officerRows = await _db.readData(
          "SELECT officer_name, rank_name FROM officers WHERE is_comm = 1 ${nid.isNotEmpty ? "OR officer_nid = '$nid'" : ""} LIMIT 1",
        );
        if (officerRows.isNotEmpty) {
          final rName = officerRows.first['rank_name']?.toString().trim() ?? '';
          final oName = officerRows.first['officer_name']?.toString().trim() ?? '';
          displayName = MilitaryRankFormatter.formatRankAndName(oName, rankName: rName);
        }
      } catch (_) {}
    }

    // د) ضمان إلحاق الرتبة العسكرية بالاسم تماماً كالأونلاين (مثل: عميد / فلان)
    if (displayName.isNotEmpty) {
      displayName = await MilitaryRankFormatter.ensureRankPrefix(
        _db,
        displayName: displayName,
        rankId: (user['rank_id'] ?? loginUserJson?['rank_id'] ?? cachedProfile?['rank_id'])?.toString(),
        nid: (user['nid'] ?? loginUserJson?['nid'] ?? cachedProfile?['nid'])?.toString(),
      );
      user['display_name'] = displayName;
    }

    // استخراج مستوى الإدارة (mgr_level)
    var mgrLevel = getField('mgr_level');
    if (mgrLevel.isEmpty) {
      mgrLevel = prefs.getString('mgr_level')?.trim() ?? '';
    }
    if (mgrLevel.isNotEmpty) {
      user['mgr_level'] = mgrLevel;
      await prefs.setString('mgr_level', mgrLevel);
    }

    // استخراج وظيفة القائد (job_name: المدير / النائب)
    var jobName = getField('job_name');
    if (jobName.isEmpty || jobName == 'No Job Available') {
      if (mgrLevel == '1') {
        jobName = 'المدير';
      } else if (mgrLevel == '2') {
        jobName = 'النائب';
      } else if (user['role'] == 3) {
        jobName = 'المدير';
      }
    }
    if (jobName.isNotEmpty) {
      user['job_name'] = jobName;
    }

    // استخراج الصورة والوحدة
    final photo = getField('photo_path');
    if (photo.isNotEmpty && photo != 'commandor.png' && File(photo).existsSync()) {
      user['photo_path'] = photo;
    }
    final unitLogo = getField('unit_logo_path');
    if (unitLogo.isNotEmpty) user['unit_logo_path'] = unitLogo;
    final unitName = getField('unit_name');
    if (unitName.isNotEmpty) user['unit_name'] = unitName;
    await _restoreUnitCodes(user, username);

    // حفظ البيانات المكتملة في جدول users المحلي للاستخدام المستقبلي الفوري
    try {
      final escName = (user['display_name'] ?? '').toString().replaceAll("'", "''");
      final escJob = (user['job_name'] ?? '').toString().replaceAll("'", "''");
      final escPhoto = (user['photo_path'] ?? '').toString().replaceAll("'", "''");
      final escMgr = (user['mgr_level'] ?? '').toString().replaceAll("'", "''");
      final escUnit = (user['unit_name'] ?? '').toString().replaceAll("'", "''");
      final escLogo = (user['unit_logo_path'] ?? '').toString().replaceAll("'", "''");
      final escUser = username.replaceAll("'", "''");

      final photoClause = (escPhoto.isNotEmpty &&
              escPhoto != 'commandor.png' &&
              File(escPhoto).existsSync())
          ? "photo_path = '$escPhoto', "
          : "";

      await _db.updateData(
        "UPDATE users SET "
        "display_name = '$escName', "
        "job_name = '$escJob', "
        "mgr_level = '$escMgr', "
        "$photoClause"
        "unit_name = '$escUnit', "
        "unit_logo_path = '$escLogo' "
        "WHERE LOWER(username) = '$escUser'",
      );
    } catch (_) {}
  }

  Future<void> _restoreUnitCodes(
    Map<String, dynamic> user,
    String username,
  ) async {
    final remembered = await UnitTamamStore.codesForUsername(username);
    var calc = RealApiMapper.normalizeNumericId(user['calc_tnz_unit_code']);
    var hia = RealApiMapper.normalizeNumericId(user['hia_unit_code']);
    if (calc.isEmpty) calc = remembered?.calc ?? '';
    if (hia.isEmpty) hia = remembered?.hia ?? '';
    if (calc.isEmpty && hia.isEmpty) {
      calc = await UnitTamamStore.soleFirmCode() ?? '';
    }
    if (calc.isNotEmpty) user['calc_tnz_unit_code'] = calc;
    if (hia.isNotEmpty) {
      user['hia_unit_code'] = hia;
    } else if (calc.isNotEmpty) {
      user['hia_unit_code'] = calc;
    }
  }

  Future<Map<String, dynamic>?> _findOfflineUser() async {
    final username = usernameController.text.trim().replaceAll("'", "''");
    final password = passwordController.text.trim().replaceAll("'", "''");

    var result = await _db.readData(
      "SELECT * FROM users"
      " WHERE LOWER(username) = '${username.toLowerCase()}'"
      " AND password = '$password'",
    );

    if (result.isEmpty) {
      result = await _db.readData(
        "SELECT * FROM users"
        " WHERE username = '$username'"
        " AND password = '$password'",
      );
    }

    if (result.isEmpty) return null;
    return Map<String, dynamic>.from(result.first);
  }

  // ── Login من API الحقيقي ───────────────────────────────────────
  Future<void> _loginApi() async {
    final api = Get.find<IApiService>();

    final result = await api.login(
      usernameController.text.trim(),
      passwordController.text.trim(),
    );

    if (!result.isSuccess) {
      error.value =
          result.error ?? RealApiMapper.loginCredentialsError;
      return;
    }

    final response = LoginResponseModel.fromJson(result.data!);
    final user = response.user;

    if (user.nid.isEmpty || user.role == 0) {
      error.value = RealApiMapper.loginCredentialsError;
      return;
    }

    // حفظ الـ token
    myServices.sharedPreferences.setString('token', response.token);

    // استرجاع المستخدم المحلي الأصلي من SQLite قبل أي تحديث
    final localUser = await findLocalUserForWelcome(
      nid: user.nid,
      role: user.role,
    );

    // ربط الرقم القومي وبيانات الدخول محلياً مع الحفاظ على البيانات المخصصة محلياً
    await syncOfflineCredentialsFromOnlineLogin(
      loginUsername: usernameController.text.trim(),
      loginPassword: passwordController.text.trim(),
      apiUser: user,
      sharedPreferences: myServices.sharedPreferences,
    );

    final welcomeData = buildWelcomeUserData(
      apiUser: user,
      localUser: localUser,
    );
    if (localUser != null) {
      print(
        '👤 [LOGIN] مستخدم محلي مطابق — استخدام بيانات الترحيب المحلية',
      );
    }

    // حفظ بيانات المستخدم بنفس صيغة الـ SQLite حتى يعمل الكود القديم
    myServices.setUserData(welcomeData);
    await _persistRememberPreference();

    // حفظ الـ LoginUserModel كاملاً كـ JSON
    myServices.sharedPreferences.setString(
      'login_user',
      jsonEncode(user.toJson()),
    );
    await UnitTamamStore.rememberUser(
      usernameController.text,
      calc: user.calcTnzUnitCode,
      hia: user.hiaUnitCode,
    );
    final loginMgrLevel =
        RealApiMapper.normalizeNumericId(user.mgrLevel ?? '');
    if (loginMgrLevel == '1' || loginMgrLevel == '2') {
      await myServices.sharedPreferences.setString('mgr_level', loginMgrLevel);
    } else {
      await myServices.sharedPreferences.setString('mgr_level', '');
    }

    // جلب أحدث بيانات التعريف والتأشيرات من السيرفر على الفور
    final defResult = await api.getDefinition(response.token);
    print('🔄 [SYNC] getDefinition isSuccess=${defResult.isSuccess} error=${defResult.error}');
    if (defResult.isSuccess && defResult.data != null) {
      final data = defResult.data!;
      await _buildDefinitionCache(data);
      await _syncDefinitionToSQLite(data);
    } else {
      final embeddedDefinition = result.data!['definition'];
      if (embeddedDefinition is Map<String, dynamic>) {
        print('🔄 [SYNC] fallback to embedded definition');
        await _buildDefinitionCache(embeddedDefinition);
        await _syncDefinitionToSQLite(embeddedDefinition);
      }
    }

    if (user.role == 3 && Get.find<ConnectionService>().isOnline) {
      _ensureCommanderInboxDateDefaults();
      unawaited(_runPostLoginSync());
    } else if (user.role == 3) {
      _ensureCommanderInboxDateDefaults();
    }

    _startFirmworkLogin();
    _navigateByRole(user.role);
  }

  /// دخول تمام الوحدة بحساب الخدمة الثابت، لأي مستخدم يدخل الأرشيف.
  void _startFirmworkLogin() {
    unawaited(
      FirmworkApi.instance.ensureServiceLogin().catchError((Object error) {
        debugPrint('[FIRMWORK] service login: $error');
      }),
    );
  }

  /// مزامنة ما بعد اللوجين: جلب الوارد/الصادر ثم رفع المعلق — بدون تداخل.
  Future<void> _runPostLoginSync() async {
    await RememberMeSession.runPostLoginSyncIfNeeded(3);
  }

  // ── بناء الـ cache من بيانات API (بدون لمس SQLite) ──────────
  Future<void> _buildDefinitionCache(Map<String, dynamic> data) async {
    try {
      await _persistUnitCodeFromDefinition(data);

      final userInfo = _firstDefinitionMap(data['USERINFO']);
      final branchCode = userInfo?['BRANCH_NO']?.toString();
      final commanderNid = userInfo?['NID']?.toString() ?? '';

      // تحويل الضباط من صيغة API إلى صيغة SQLite-compatible
      final rawOfficers = data['OFFICERS'] as List<dynamic>? ?? [];
      final officers = <Map<String, dynamic>>[];
      for (final o in rawOfficers) {
        final om = Map<String, dynamic>.from(o as Map);
        if (om['NID']?.toString() == commanderNid) continue;
        final rankName = await OfficerRankResolver.resolve(_db, om);
        officers.add({
          'officer_nid': om['NID']?.toString() ?? '',
          'officer_name': om['OFF_NAME']?.toString() ?? '',
          'rank_name': rankName,
          'rank_id': om['RANK_NO']?.toString() ?? '',
          'branch_code': om['BRANCH_NO']?.toString() ?? '',
          'branch_name': om['BRANCH_NAME']?.toString() ?? '',
          'is_comm': om['IS_COMM']?.toString() == 'true' ? 1 : 0,
          'is_sub': RealApiMapper.parseIsSubFlag(om['IS_SUB'] ?? om['is_sub']),
        });
      }

      // تحويل الأفرع
      final rawBranches = data['BRANCHES'] as List<dynamic>? ?? [];
      final branches = rawBranches.map((b) {
        final bm = Map<String, dynamic>.from(b as Map);
        return <String, dynamic>{
          'branch_code': bm['BRANCH_NO']?.toString() ?? '',
          'branch_name': bm['BRANCH_NAME']?.toString() ?? '',
          'branch_head_nid': bm['CIV_ID_CARD_NO']?.toString() ?? '',
          'is_main_branch': _normalizeBranchFlag(bm['IS_MAIN_BRANCH']),
          'is_sub': RealApiMapper.parseIsSubFlag(bm['IS_SUB'] ?? bm['is_sub']),
        };
      }).toList();

      // تحويل التاشيرات
      final rawTasherat = data['TASHERAT'] as List<dynamic>? ?? [];
      final tasherat = rawTasherat
          .whereType<Map>()
          .map((t) {
            final tm = Map<String, dynamic>.from(t);
            final code = (tm['DCSN_STMT_CODE'] ??
                    tm['tasherat_code'] ??
                    tm['code'])
                ?.toString()
                .trim() ??
                '';
            final name = (tm['DCSN_STMT_NAME'] ??
                    tm['tasherat_name'] ??
                    tm['name'])
                ?.toString()
                .trim() ??
                '';
            return <String, dynamic>{
              'tasherat_code': code,
              'tasherat_name': name,
            };
          })
          .where((t) => (t['tasherat_name'] as String).isNotEmpty)
          .toList();

      DefinitionCache.instance.store(
        branchCode: branchCode,
        officers: officers,
        branches: branches,
        tasherat: tasherat,
      );
    } catch (e, st) {
      print('📦 [DefinitionCache] ❌ خطأ في بناء الـ cache: $e\n$st');
    }
  }

  // ── مزامنة بيانات التعريف من API إلى SQLite (real mode فقط) ──
  Future<void> _syncDefinitionToSQLite(Map<String, dynamic> data) async {
    print('🔄 [SYNC] بدء مزامنة بيانات التعريف إلى SQLite...');
    try {
      await DefinitionLocalBackup.saveSnapshotIfPossible();

      // 1. تحديث branch_code و mgr_level للقائد فقط (نتجنب تعديل nid لأنه Primary Key)
      final userInfo = _firstDefinitionMap(data['USERINFO']);
      print('🔄 [SYNC] USERINFO=${userInfo?['NID']}  BRANCH_NO=${userInfo?['BRANCH_NO']}  MGR_LEVEL=${userInfo?['MGR_LEVEL']}');
      if (userInfo != null) {
        final userNid = userInfo['NID']?.toString().trim() ?? '';
        final escNid = userNid.replaceAll("'", "''");
        final whereClause = escNid.isNotEmpty ? "nid = '$escNid'" : "role = 3";
        await _db.updateData(
          "UPDATE users SET "
          "branch_code = '${userInfo['BRANCH_NO'] ?? ''}', "
          "mgr_level = '${userInfo['MGR_LEVEL'] ?? ''}' "
          "WHERE $whereClause",
        );
        final check = await _db.readData("SELECT branch_code, mgr_level FROM users WHERE $whereClause");
        print('🔄 [SYNC] users بعد التحديث: $check');
        final syncedLevel =
            RealApiMapper.normalizeNumericId(userInfo['MGR_LEVEL']);
        if (syncedLevel == '1' || syncedLevel == '2') {
          await myServices.sharedPreferences.setString('mgr_level', syncedLevel);
        } else {
          await myServices.sharedPreferences.setString('mgr_level', '');
        }
      }

      // 2. مسح وإعادة إدراج الضباط
      final officers = data['OFFICERS'] as List<dynamic>? ?? [];
      print('🔄 [SYNC] OFFICERS count=${officers.length}');
      if (officers.isNotEmpty) {
        final commanderNid = userInfo?['NID']?.toString() ?? '';
        final officerSql = <String>[];
        for (final officer in officers) {
          final o = Map<String, dynamic>.from(officer);
          if (o['NID']?.toString() == commanderNid) continue;
          final rankName = await OfficerRankResolver.resolve(_db, o);
          final isComm = o['IS_COMM']?.toString() == 'true' ? 1 : 0;
          final isSub =
              RealApiMapper.parseIsSubFlag(o['IS_SUB'] ?? o['is_sub']);
          officerSql.add(
            "INSERT INTO officers "
            "(branch_code, branch_name, rank_name, officer_name, officer_nid, is_comm, is_sub) "
            "VALUES ("
            "'${o['BRANCH_NO']}', "
            "'${(o['BRANCH_NAME'] ?? '').toString().replaceAll("'", "''")}', "
            "'${rankName.toString().replaceAll("'", "''")}', "
            "'${(o['OFF_NAME'] ?? '').toString().replaceAll("'", "''")}', "
            "'${o['NID']}', "
            "'$isComm', "
            "$isSub)",
          );
        }
        await _db.runTransaction((txn) async {
          await txn.delete('officers');
          for (final sql in officerSql) {
            await txn.rawInsert(sql);
          }
        });
        final allOfficers =
            await _db.readData("SELECT officer_name, branch_code FROM officers");
        print(
          '🔄 [SYNC] ✅ ضباط تم إدراجهم: ${officerSql.length} → في DB: $allOfficers',
        );
      }

      // 3. مسح وإعادة إدراج الأفرع
      final branches = data['BRANCHES'] as List<dynamic>? ?? [];
      print('🔄 [SYNC] BRANCHES count=${branches.length}');
      if (branches.isNotEmpty) {
        final branchSql = <String>[];
        for (final branch in branches) {
          final b = Map<String, dynamic>.from(branch);
          if (b['BRANCH_NO'] == null || b['BRANCH_NAME'] == null) continue;
          final isSub =
              RealApiMapper.parseIsSubFlag(b['IS_SUB'] ?? b['is_sub']);
          branchSql.add(
            "INSERT INTO branches "
            "(branch_code, branch_head_nid, branch_name, is_main_branch, is_sub) "
            "VALUES ("
            "'${b['BRANCH_NO']}', "
            "'${b['CIV_ID_CARD_NO'] ?? ''}', "
            "'${(b['BRANCH_NAME'] ?? '').toString().replaceAll("'", "''")}', "
            "'${b['IS_MAIN_BRANCH'] ?? 0}', "
            "$isSub)",
          );
        }
        await _db.runTransaction((txn) async {
          await txn.delete('branches');
          for (final sql in branchSql) {
            await txn.rawInsert(sql);
          }
        });
        final allBranches =
            await _db.readData("SELECT branch_code, branch_name FROM branches");
        print(
          '🔄 [SYNC] ✅ أفرع تم إدراجها: ${branchSql.length} → في DB: $allBranches',
        );
      }

      // 4. مسح وإعادة إدراج التاشيرات (مع الإبقاء على المحلي 000000)
      final tasherat = data['TASHERAT'] as List<dynamic>? ?? [];
      print('🔄 [SYNC] TASHERAT count=${tasherat.length}');
      await TasheratDefinitionSync.replaceFromApiDefinition(_db, data);
      final allTasherat = await _db.readData(
        "SELECT tasherat_code, tasherat_name FROM tasherat",
      );
      print(
        '🔄 [SYNC] ✅ تاشيرات بعد المزامنة → في DB: $allTasherat',
      );

      // 5. مسح وإعادة إدراج المستويات العليا
      final topLevels = data['TOPLEVELS'] as List<dynamic>? ?? [];
      print('🔄 [SYNC] TOPLEVELS count=${topLevels.length}');
      debugPrint('═══════════════════════════════════════════════════════');
      debugPrint(
        '👑 [TOP-LEVELS][LOGIN] المستخدم: ${userInfo?['OFF_NAME'] ?? ''} (NID=${userInfo?['NID'] ?? ''})',
      );
      debugPrint(
        '👑 [TOP-LEVELS][API] العدد الراجع من السيرفر: ${topLevels.length}',
      );
      for (var i = 0; i < topLevels.length; i++) {
        final t = Map<String, dynamic>.from(topLevels[i] as Map);
        debugPrint(
          '   ${i + 1}. ${t['OFF_NAME'] ?? ''} (CIV_ID_CARD_NO=${t['CIV_ID_CARD_NO'] ?? ''})',
        );
      }
      if (topLevels.isNotEmpty && userInfo != null) {
        final topLevelSql = <String>[];
        for (final tl in topLevels) {
          final t = Map<String, dynamic>.from(tl);
          topLevelSql.add(
            "INSERT OR REPLACE INTO top_levels (user_id, civ_id_card_no, off_name) "
            "VALUES ("
            "'${userInfo['NID']}', "
            "'${t['CIV_ID_CARD_NO'] ?? ''}', "
            "'${(t['OFF_NAME'] ?? '').toString().replaceAll("'", "''")}'"
            ")",
          );
        }
        await _db.runTransaction((txn) async {
          await txn.delete('top_levels');
          for (final sql in topLevelSql) {
            await txn.rawInsert(sql);
          }
        });
      }
      final savedTopLevels = await _db.readData('SELECT * FROM top_levels');
      debugPrint(
        '👑 [TOP-LEVELS][DB] المحفوظ في SQLite (${savedTopLevels.length}) — سيظهر في الصادر عند الحفظ:',
      );
      for (var i = 0; i < savedTopLevels.length; i++) {
        final row = savedTopLevels[i];
        debugPrint(
          '   ${i + 1}. ${row['off_name'] ?? ''} (civ_id_card_no=${row['civ_id_card_no'] ?? ''}, user_id=${row['user_id'] ?? ''})',
        );
      }
      debugPrint('═══════════════════════════════════════════════════════');
      print('🔄 [SYNC] ✅ اكتملت المزامنة بنجاح');
    } catch (e, st) {
      print('🔄 [SYNC] ❌ خطأ في المزامنة: $e\n$st');
    }
  }

  void _navigateByRole(int role) {
    if (Get.isRegistered<CommitmentReminderService>()) {
      unawaited(Get.find<CommitmentReminderService>().onSessionReady());
    }
    if (Get.isRegistered<NoteReminderService>()) {
      unawaited(Get.find<NoteReminderService>().onSessionReady());
    }
    if (role == 3) {
      Get.offAllNamed(AppRoute.welcomepage);
    } else if (role == 1 || role == 2) {
      Get.offAllNamed(AppRoute.mainpage);
    } else {
      error.value = 'دور المستخدم غير صالح';
    }
  }

  int _normalizeBranchFlag(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString()) ?? 0;
  }

  Future<void> _persistUnitCodeFromDefinition(Map<String, dynamic> data) async {
    final unitInfo = _firstDefinitionMap(data['UNITINFO']);
    if (unitInfo == null) return;

    final calcTnz = RealApiMapper.normalizeNumericId(
      unitInfo['CALC_TNZ_UNIT_CODE'],
    );
    final hiaUnit = RealApiMapper.normalizeNumericId(
      unitInfo['HIA_UNIT_CODE'] ?? unitInfo['BRANCH_NO'],
    );
    final saderUnit = calcTnz.isNotEmpty ? calcTnz : hiaUnit;
    if (saderUnit.isEmpty) return;

    final loginUserJson = myServices.sharedPreferences.getString('login_user');
    if (loginUserJson == null || loginUserJson.isEmpty) return;

    final loginUser =
        Map<String, dynamic>.from(jsonDecode(loginUserJson) as Map);
    loginUser['calc_tnz_unit_code'] = calcTnz;
    loginUser['hia_unit_code'] = hiaUnit;
    loginUser['sader_unit_code'] = saderUnit;
    await myServices.sharedPreferences.setString(
      'login_user',
      jsonEncode(loginUser),
    );
    await UnitTamamStore.rememberUser(
      usernameController.text,
      calc: calcTnz,
      hia: hiaUnit,
    );
    print('📦 [Login] sader_unit_code=$saderUnit (CALC_TNZ=$calcTnz HIA=$hiaUnit)');
  }

  Map<String, dynamic>? _firstDefinitionMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    if (value is List && value.isNotEmpty && value.first is Map) {
      return Map<String, dynamic>.from(value.first as Map);
    }
    return null;
  }
}
