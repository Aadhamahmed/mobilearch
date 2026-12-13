import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/app_mode.dart';
import '../api/firmwork_api.dart';
import '../api/definition_cache.dart';
import '../api/i_api_service.dart';
import '../api/real_api_mapper.dart';
import '../constant/routes.dart';
import '../services/connection_service.dart';
import '../services/services.dart';
import '../functions/check_internet.dart';
import '../sync/document_sync_orchestrator.dart';
import '../sync/inbox_poll_service.dart';
import '../commitments/commitment_reminder_service.dart';
import '../notes/note_reminder_service.dart';
import '../sync/new_document_notifier.dart';
import '../sync/pending_server_sync_service.dart';
import '../sync/tasherat_definition_sync.dart';
import '../sync/wared_synced_away.dart';
import '../database/db_handler.dart';
import '../../controller/inbox_controller_sader.dart';
import '../../controller/inbox_controller_sader_archive.dart';
import '../../controller/inbox_controller_wared.dart';
import '../../controller/inbox_controller_wared_secondary.dart';

/// تذكر كلمة المرور / الجلسة — يتخطى شاشة الدخول لشاشة الترحيب.
class RememberMeSession {
  RememberMeSession._();

  static const key = 'remember_me';

  static bool isEnabled(SharedPreferences prefs) => prefs.getBool(key) == true;

  static Future<void> setEnabled(
    SharedPreferences prefs,
    bool enabled,
  ) async {
    await prefs.setBool(key, enabled);
  }

  /// هل توجد جلسة صالحة لفتح الترحيب مباشرة؟
  static bool canAutoOpen(SharedPreferences prefs) {
    if (!isEnabled(prefs)) return false;
    final userData = prefs.getString('user_data');
    return userData != null && userData.isNotEmpty;
  }

  static Map<String, dynamic>? readUserData(SharedPreferences prefs) {
    final raw = prefs.getString('user_data');
    if (raw == null || raw.isEmpty) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return null;
    }
  }

  static int? readRole(SharedPreferences prefs) {
    final data = readUserData(prefs);
    if (data == null) return null;
    final role = data['role'];
    if (role is int) return role;
    if (role is num) return role.toInt();
    return int.tryParse(role?.toString() ?? '');
  }

  /// بعد نجاح الدخول: حفظ حالة التذكر وبيانات الاعتماد عند التفعيل.
  static Future<void> persistAfterLogin({
    required SharedPreferences prefs,
    required bool remember,
    required String username,
    required String password,
  }) async {
    await setEnabled(prefs, remember);
    if (!remember) {
      await prefs.remove('password');
      return;
    }
    final u = username.trim();
    final p = password.trim();
    if (u.isNotEmpty) await prefs.setString('username', u);
    if (p.isNotEmpty) await prefs.setString('password', p);
  }

  static bool hasActiveSession([SharedPreferences? prefs]) {
    final p = prefs ??
        (Get.isRegistered<MyServices>()
            ? Get.find<MyServices>().sharedPreferences
            : null);
    if (p == null) return false;
    final token = p.getString('token') ?? '';
    final userData = p.getString('user_data') ?? '';
    return token.isNotEmpty && userData.isNotEmpty;
  }

  /// عند تسجيل الخروج: مسح الجلسة النشطة، مع الحفاظ على بيانات الاعتماد إذا كان خيار التذكر مفعّلاً.
  static Future<void> clearOnLogout(SharedPreferences prefs) async {
    if (Get.isRegistered<InboxPollService>()) {
      Get.find<InboxPollService>().stop();
    }
    if (Get.isRegistered<CommitmentReminderService>()) {
      await Get.find<CommitmentReminderService>().stopForLogout();
    }
    if (Get.isRegistered<NoteReminderService>()) {
      await Get.find<NoteReminderService>().stopForLogout();
    }
    NewDocumentNotifier.dismiss();
    dismissStatusSnackbar();
    WaredSyncedAway.clear();
    DefinitionCache.instance.clear();

    final remember = isEnabled(prefs);
    if (!remember) {
      await prefs.remove('password');
      await prefs.remove('username');
    }

    await prefs.remove('token');
    await prefs.remove('user_data');
    await prefs.remove('login_user');
  }

  static void ensureCommanderInboxDateDefaults() {
    if (Get.isRegistered<InboxControllerWared>()) {
      Get.find<InboxControllerWared>().ensureDefaultDatePeriod();
    }
    if (Get.isRegistered<InboxControllerWaredNoBriefing>()) {
      Get.find<InboxControllerWaredNoBriefing>().ensureDefaultDatePeriod();
    }
    if (Get.isRegistered<InboxControllerWaredArchive>()) {
      Get.find<InboxControllerWaredArchive>().ensureDefaultDatePeriod();
    }
    if (Get.isRegistered<InboxControllerWaredDirectionBranch>()) {
      Get.find<InboxControllerWaredDirectionBranch>().ensureDefaultDatePeriod();
    }
    if (Get.isRegistered<InboxControllerSader>()) {
      Get.find<InboxControllerSader>().ensureDefaultDatePeriod();
    }
    if (Get.isRegistered<InboxControllerSaderArchive>()) {
      Get.find<InboxControllerSaderArchive>().ensureDefaultDatePeriod();
    }
  }

  /// مسار التذكر لا يمر على Login API — لازم نملأ DefinitionCache (+ SQLite تاشيرات).
  static Future<void> ensureDefinitionCacheReady() async {
    final online = Get.isRegistered<ConnectionService>() &&
        Get.find<ConnectionService>().currentMode.value == AppMode.online;

    if (!online || !Get.isRegistered<IApiService>()) {
      if (!DefinitionCache.instance.hasData) {
        await DefinitionCache.instance.hydrateFromSqlite();
      }
      return;
    }

    final prefs = Get.find<MyServices>().sharedPreferences;
    final token = prefs.getString('token') ?? '';
    if (token.isEmpty) {
      if (!DefinitionCache.instance.hasData) {
        await DefinitionCache.instance.hydrateFromSqlite();
      }
      return;
    }

    try {
      final defResult = await Get.find<IApiService>().getDefinition(token);
      if (defResult.isSuccess && defResult.data != null) {
        await _storeDefinitionFromApi(defResult.data!);
        await TasheratDefinitionSync.replaceFromApiDefinition(
          SqlDb(),
          defResult.data!,
        );
        return;
      }
    } catch (_) {}

    if (!DefinitionCache.instance.hasData) {
      await DefinitionCache.instance.hydrateFromSqlite();
    }
  }

  static Future<void> _storeDefinitionFromApi(Map<String, dynamic> data) async {
    try {
      final userInfoList = data['USERINFO'];
      Map<String, dynamic>? userInfo;
      if (userInfoList is List && userInfoList.isNotEmpty) {
        userInfo = Map<String, dynamic>.from(userInfoList.first as Map);
      } else if (userInfoList is Map) {
        userInfo = Map<String, dynamic>.from(userInfoList);
      }
      final branchCode = userInfo?['BRANCH_NO']?.toString();
      final commanderNid = userInfo?['NID']?.toString() ?? '';

      final officers = <Map<String, dynamic>>[];
      for (final o in (data['OFFICERS'] as List<dynamic>? ?? [])) {
        if (o is! Map) continue;
        final om = Map<String, dynamic>.from(o);
        if (om['NID']?.toString() == commanderNid) continue;
        officers.add({
          'officer_nid': om['NID']?.toString() ?? '',
          'officer_name': om['OFF_NAME']?.toString() ?? '',
          'rank_name': om['RANK_NAME']?.toString() ?? '',
          'rank_id': om['RANK_NO']?.toString() ?? '',
          'branch_code': om['BRANCH_NO']?.toString() ?? '',
          'branch_name': om['BRANCH_NAME']?.toString() ?? '',
          'is_comm': om['IS_COMM']?.toString() == 'true' ? 1 : 0,
          'is_sub': RealApiMapper.parseIsSubFlag(om['IS_SUB'] ?? om['is_sub']),
        });
      }

      final branches = <Map<String, dynamic>>[];
      for (final b in (data['BRANCHES'] as List<dynamic>? ?? [])) {
        if (b is! Map) continue;
        final bm = Map<String, dynamic>.from(b);
        branches.add({
          'branch_code': bm['BRANCH_NO']?.toString() ?? '',
          'branch_name': bm['BRANCH_NAME']?.toString() ?? '',
          'branch_head_nid': bm['CIV_ID_CARD_NO']?.toString() ?? '',
          'is_main_branch': bm['IS_MAIN_BRANCH'] ?? 0,
          'is_sub': RealApiMapper.parseIsSubFlag(bm['IS_SUB'] ?? bm['is_sub']),
        });
      }

      final tasherat = <Map<String, dynamic>>[];
      for (final t in (data['TASHERAT'] as List<dynamic>? ?? [])) {
        if (t is! Map) continue;
        final tm = Map<String, dynamic>.from(t);
        final code = (tm['DCSN_STMT_CODE'] ?? tm['tasherat_code'] ?? tm['code'])
                ?.toString()
                .trim() ??
            '';
        final name = (tm['DCSN_STMT_NAME'] ?? tm['tasherat_name'] ?? tm['name'])
                ?.toString()
                .trim() ??
            '';
        if (name.isNotEmpty) {
          tasherat.add({
            'tasherat_code': code,
            'tasherat_name': name,
          });
        }
      }

      if (officers.isEmpty && branches.isEmpty && tasherat.isEmpty) return;
      DefinitionCache.instance.store(
        branchCode: branchCode,
        officers: officers,
        branches: branches,
        tasherat: tasherat,
      );
    } catch (_) {}
  }

  static Future<void> runPostLoginSyncIfNeeded(int role) async {
    if (role != 3) return;
    ensureCommanderInboxDateDefaults();
    await ensureDefinitionCacheReady();
    final online = Get.isRegistered<ConnectionService>() &&
        Get.find<ConnectionService>().currentMode.value == AppMode.online;
    if (!online) return;

    final orchestrator = Get.isRegistered<DocumentSyncOrchestrator>()
        ? Get.find<DocumentSyncOrchestrator>()
        : null;
    orchestrator?.beginInitialLoginSync();
    try {
      if (orchestrator != null) {
        await orchestrator.syncAllOnLogin();
      }
      if (Get.isRegistered<PendingServerSyncService>()) {
        await Get.find<PendingServerSyncService>().syncIfOnline(
          pollInboxes: false,
        );
      }
    } catch (_) {
    } finally {
      orchestrator?.endInitialLoginSync();
      if (Get.isRegistered<InboxPollService>()) {
        Get.find<InboxPollService>().start();
      }
    }
  }

  /// من الـ Splash: فتح الترحيب (أو الرئيسية حسب الدور) لو التذكر مفعّل.
  static Future<bool> tryAutoOpen() async {
    if (!Get.isRegistered<MyServices>()) return false;
    final prefs = Get.find<MyServices>().sharedPreferences;
    if (!canAutoOpen(prefs)) return false;

    final role = readRole(prefs);
    if (role == null) return false;

    unawaited(
      FirmworkApi.instance.ensureServiceLogin().catchError((Object error) {
        debugPrint('[FIRMWORK] service login: $error');
      }),
    );

    // مهم قبل أي فتح لمكاتبة — بدون cache الديالوج يتكسر.
    await ensureDefinitionCacheReady();

    if (role == 3) {
      unawaited(runPostLoginSyncIfNeeded(role));
      Get.offAllNamed(AppRoute.welcomepage);
      return true;
    }
    if (role == 1 || role == 2) {
      Get.offAllNamed(AppRoute.mainpage);
      return true;
    }
    return false;
  }
}
