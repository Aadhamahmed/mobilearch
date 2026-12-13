import 'dart:convert';

import 'package:get/get.dart';

import '../database/db_handler.dart';
import '../services/services.dart';
import 'real_api_mapper.dart';

/// Cache للبيانات التعريفية (ضباط، أفرع، تاشيرات) المجلوبة من الـ API
/// تُستخدم فقط في وضعي mock و online — في وضع offline يُرجع hasData=false
/// لا تُكتب أي بيانات mock هنا إلى SQLite حتى لا تُلوِّث الداتا المحلية
class DefinitionCache {
  DefinitionCache._();
  static final DefinitionCache instance = DefinitionCache._();

  String? _branchCode;
  List<Map<String, dynamic>> _officers = [];
  List<Map<String, dynamic>> _branches = [];
  List<Map<String, dynamic>> _tasherat = [];
  bool _hasData = false;

  /// هل يوجد بيانات محمّلة من الـ API؟
  bool get hasData => _hasData;

  /// كود الفرع الخاص بالقائد المسجّل دخوله (مثل 'B001')
  String? get branchCode => _branchCode;

  /// الضباط بصيغة SQLite-compatible (مفاتيح: officer_nid, officer_name, rank_name, branch_code, …)
  List<Map<String, dynamic>> get officers => List.unmodifiable(_officers);

  /// الأفرع بصيغة SQLite-compatible (مفاتيح: branch_code, branch_name, branch_head_nid, is_main_branch)
  List<Map<String, dynamic>> get branches => List.unmodifiable(_branches);

  /// التاشيرات بصيغة SQLite-compatible (مفاتيح: tasherat_code, tasherat_name)
  List<Map<String, dynamic>> get tasherat => List.unmodifiable(_tasherat);

  void store({
    required String? branchCode,
    required List<Map<String, dynamic>> officers,
    required List<Map<String, dynamic>> branches,
    required List<Map<String, dynamic>> tasherat,
  }) {
    _branchCode = branchCode;
    _officers = List.from(officers);
    _branches = List.from(branches);
    _tasherat = List.from(tasherat);
    _hasData = true;
    print(
      '📦 [DefinitionCache] تخزين: branchCode=$_branchCode  '
      'ضباط=${_officers.length}  أفرع=${_branches.length}  '
      'تاشيرات=${_tasherat.length}',
    );
  }

  void addTasherat(Map<String, dynamic> item) {
    final name = (item['tasherat_name'] ?? item['tasherat_content'] ?? '')
        .toString()
        .trim()
        .toLowerCase();
    if (name.isEmpty) return;
    final exists = _tasherat.any(
      (t) =>
          (t['tasherat_name'] ?? t['tasherat_content'] ?? '')
              .toString()
              .trim()
              .toLowerCase() ==
          name,
    );
    if (!exists) {
      _tasherat.add(Map<String, dynamic>.from(item));
    }
    _hasData = true;
  }

  void removeTasherat({String? code, int? id}) {
    _tasherat.removeWhere((t) {
      if (id != null && t['id'] == id) return true;
      if (code != null &&
          code.isNotEmpty &&
          RealApiMapper.normalizeNumericId(t['tasherat_code']) ==
              RealApiMapper.normalizeNumericId(code)) {
        return true;
      }
      return false;
    });
  }

  void clear() {
    _branchCode = null;
    _officers = [];
    _branches = [];
    _tasherat = [];
    _hasData = false;
    print('📦 [DefinitionCache] مسح — سيستخدم SQLite المحلي');
  }

  /// بعد Remember Me: إعادة بناء الـ cache من SQLite المحلي
  /// (مسار الدخول السريع لا يمر على Login API).
  Future<bool> hydrateFromSqlite() async {
    try {
      final db = SqlDb();
      var branchCode = '';

      final userRows = await db.readData(
        'SELECT branch_code FROM users WHERE role = 3 LIMIT 1',
      );
      if (userRows.isNotEmpty) {
        branchCode =
            RealApiMapper.normalizeNumericId(userRows.first['branch_code']);
      }
      if (branchCode.isEmpty) {
        branchCode = _branchCodeFromPrefs();
      }

      final officersRaw = await db.readData('SELECT * FROM officers');
      final branchesRaw = await db.readData('SELECT * FROM branches');
      final tasheratRaw = await db.readData('SELECT * FROM tasherat');

      final officers = officersRaw
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final branches = branchesRaw
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      final tasherat = tasheratRaw
          .map((e) => Map<String, dynamic>.from(e))
          .toList();

      if (officers.isEmpty && branches.isEmpty && tasherat.isEmpty) {
        print('📦 [DefinitionCache] hydrateFromSqlite — لا بيانات محلية');
        return false;
      }

      store(
        branchCode: branchCode.isEmpty ? null : branchCode,
        officers: officers,
        branches: branches,
        tasherat: tasherat,
      );
      print('📦 [DefinitionCache] hydrateFromSqlite — تم من SQLite');
      return true;
    } catch (e, st) {
      print('📦 [DefinitionCache] hydrateFromSqlite فشل: $e\n$st');
      return false;
    }
  }

  String _branchCodeFromPrefs() {
    try {
      if (!Get.isRegistered<MyServices>()) return '';
      final prefs = Get.find<MyServices>().sharedPreferences;
      final loginUserJson = prefs.getString('login_user');
      if (loginUserJson != null && loginUserJson.isNotEmpty) {
        final loginUser =
            Map<String, dynamic>.from(jsonDecode(loginUserJson) as Map);
        final fromLogin =
            RealApiMapper.normalizeNumericId(loginUser['branch_code']);
        if (fromLogin.isNotEmpty) return fromLogin;
      }
      final userDataRaw = prefs.getString('user_data');
      if (userDataRaw != null && userDataRaw.isNotEmpty) {
        final userData =
            Map<String, dynamic>.from(jsonDecode(userDataRaw) as Map);
        return RealApiMapper.normalizeNumericId(userData['branch_code']);
      }
    } catch (_) {}
    return '';
  }
}
