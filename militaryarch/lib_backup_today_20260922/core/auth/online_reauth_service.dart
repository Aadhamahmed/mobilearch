import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../api/app_mode.dart';
import '../api/i_api_service.dart';
import '../api/real_api_mapper.dart';
import '../api/real_api_service.dart';
import '../database/db_handler.dart';
import '../services/connection_service.dart';
import '../services/services.dart';
import '../../model/login_response_model.dart';
import 'local_credentials_sync.dart';

/// خدمة التحقق من رمز الجلسة (Token) وتجديده تلقائياً في الخلفية
/// عند عودة الإنترنت أو عند انتهاء صلاحية الجلسة (401).
class OnlineReauthService {
  OnlineReauthService._();

  static bool _isReauthing = false;

  /// يضمن وجود رمز جلسة صالح.
  /// إذا كان التوكن مفقوداً أو [force] = true، يُنفّذ تسجيل دخول صامت في الخلفية.
  static Future<bool> ensureValidOnlineToken({bool force = false}) async {
    void log(String msg) => debugPrint('🔐 [OnlineReauth] $msg');

    if (!Get.isRegistered<ConnectionService>() ||
        Get.find<ConnectionService>().currentMode.value != AppMode.online) {
      log('تخطي — الجهاز غير متصل بالإنترنت');
      return false;
    }

    if (!Get.isRegistered<MyServices>()) return false;
    final prefs = Get.find<MyServices>().sharedPreferences;

    final currentToken = prefs.getString('token') ?? '';
    if (!force && currentToken.isNotEmpty) {
      // توكن موجود بالفعل
      return true;
    }

    if (_isReauthing) {
      log('عملية تجديد التوكن جارية بالفعل في الخلفية...');
      var checks = 0;
      while (_isReauthing && checks < 15) {
        await Future<void>.delayed(const Duration(milliseconds: 300));
        checks++;
      }
      return (prefs.getString('token') ?? '').isNotEmpty;
    }

    _isReauthing = true;
    try {
      final creds = await _resolveUserCredentials(prefs);
      final username = creds['username']?.trim() ?? '';
      final password = creds['password']?.trim() ?? '';

      if (username.isEmpty || password.isEmpty) {
        log('تعذر العثور على بيانات اعتماد محفوظة لتسجيل الدخول الصامت');
        return false;
      }

      log('بدء تسجيل الدخول الصامت للمستخدم: $username');
      final api = Get.isRegistered<IApiService>()
          ? Get.find<IApiService>()
          : RealApiService();

      final result = await api.login(username, password);
      if (!result.isSuccess || result.data == null) {
        log('فشل تسجيل الدخول الصامت: ${result.error}');
        return false;
      }

      final response = LoginResponseModel.fromJson(result.data!);
      final user = response.user;
      final newToken = response.token.trim();

      if (newToken.isEmpty || user.nid.isEmpty) {
        log('بيانات الاستجابة غير مكتملة (token أو nid فارغ)');
        return false;
      }

      // 1. حفظ التوكن الجديد فوراً
      await prefs.setString('token', newToken);

      // 2. تحديث كائن login_user
      await prefs.setString('login_user', jsonEncode(user.toJson()));

      // 3. تحديث مستوى الإدارة
      final loginMgrLevel =
          RealApiMapper.normalizeNumericId(user.mgrLevel ?? '');
      if (loginMgrLevel == '1' || loginMgrLevel == '2') {
        await prefs.setString('mgr_level', loginMgrLevel);
      }

      // 4. مزامنة بيانات الاعتماد المحلية في SQLite
      await syncOfflineCredentialsFromOnlineLogin(
        loginUsername: username,
        loginPassword: password,
        apiUser: user,
        sharedPreferences: prefs,
      );

      log('✓ نجح تسجيل الدخول الصامت وتجديد الـ Token بنجاح!');
      return true;
    } catch (e, st) {
      log('استثناء أثناء تسجيل الدخول الصامت: $e\n$st');
      return false;
    } finally {
      _isReauthing = false;
    }
  }

  /// استرجاع بيانات الاعتماد (اسم المستخدم وكلمة المرور) من التخزين المحلي أو SQLite
  static Future<Map<String, String>> _resolveUserCredentials(
    SharedPreferences prefs,
  ) async {
    // 1. من SharedPreferences (RememberMe أو MyServices)
    var u = prefs.getString('username')?.trim() ?? '';
    var p = prefs.getString('password')?.trim() ?? '';
    if (u.isNotEmpty && p.isNotEmpty) {
      return {'username': u, 'password': p};
    }

    // 2. من جدول users المحلي (للقائد أولاً role=3، أو أي مستخدم مسجل محلياً)
    try {
      final db = SqlDb();
      final rows = await db.readData(
        "SELECT username, password FROM users "
        "WHERE username IS NOT NULL AND username != '' "
        "AND password IS NOT NULL AND password != '' "
        "ORDER BY CASE WHEN role = 3 THEN 0 ELSE 1 END LIMIT 1",
      );
      if (rows.isNotEmpty) {
        final rowU = rows.first['username']?.toString().trim() ?? '';
        final rowP = rows.first['password']?.toString().trim() ?? '';
        if (rowU.isNotEmpty && rowP.isNotEmpty) {
          return {'username': rowU, 'password': rowP};
        }
      }
    } catch (_) {}

    return {'username': u, 'password': p};
  }
}
