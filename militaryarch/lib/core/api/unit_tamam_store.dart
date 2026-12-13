import 'dart:convert';

import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/model/unit_tamam.dart';

/// آخر تمام ناجح لكل وحدة. المفتاح لا يُمسح عند تسجيل الخروج.
class UnitTamamStore {
  UnitTamamStore._();

  static const _prefsKey = 'unit_tamam_cache_v1';
  static const _ownersKey = '__owners';

  static Future<UnitTamam?> load(String firmCode) async {
    final code = firmCode.trim();
    if (code.isEmpty || !Get.isRegistered<MyServices>()) return null;
    final raw = Get.find<MyServices>().sharedPreferences.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final bucket = decoded[code];
      if (bucket is! Map) return null;
      final tamam = bucket['tamam'];
      if (tamam is! Map) return null;
      return UnitTamam.fromJson(Map<String, dynamic>.from(tamam));
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(String firmCode, UnitTamam tamam) async {
    final code = firmCode.trim();
    if (code.isEmpty || !Get.isRegistered<MyServices>()) return;
    final all = await _readAll();
    all[code] = {
      'savedAt': DateTime.now().toIso8601String(),
      'tamam': tamam.toJson(),
    };
    _attachOwner(all, calc: code);
    await _writeAll(all);
  }

  /// كود الوحدة يبقى بعد تسجيل الخروج، مربوط باسم المستخدم.
  static Future<void> rememberUser(
    String username, {
    String? calc,
    String? hia,
  }) async {
    final name = username.trim().toLowerCase();
    final calcCode = (calc ?? '').trim();
    final hiaCode = (hia ?? '').trim();
    if (name.isEmpty || (calcCode.isEmpty && hiaCode.isEmpty)) return;
    if (!Get.isRegistered<MyServices>()) return;
    final all = await _readAll();
    _attachOwner(all, username: name, calc: calcCode, hia: hiaCode);
    await _writeAll(all);
  }

  static Future<({String calc, String hia})?> codesForUsername(
    String username,
  ) async {
    final name = username.trim().toLowerCase();
    if (name.isEmpty) return null;
    final owners = await _owners();
    final entry = owners[name];
    if (entry is! Map) return null;
    final calc = entry['calc']?.toString().trim() ?? '';
    final hia = entry['hia']?.toString().trim() ?? '';
    if (calc.isEmpty && hia.isEmpty) return null;
    return (calc: calc, hia: hia);
  }

  /// لو التابلت فيه تمام واحد محفوظ، نرجّع كود وحدته.
  static Future<String?> soleFirmCode() async {
    final all = await _readAll();
    final codes = [
      for (final entry in all.entries)
        if (entry.key != _ownersKey &&
            entry.value is Map &&
            (entry.value as Map)['tamam'] is Map)
          entry.key,
    ];
    if (codes.length != 1) return null;
    return codes.first;
  }

  static Future<Map<String, dynamic>> _readAll() async {
    if (!Get.isRegistered<MyServices>()) return {};
    final raw = Get.find<MyServices>().sharedPreferences.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return {};
  }

  static Future<void> _writeAll(Map<String, dynamic> all) async {
    if (!Get.isRegistered<MyServices>()) return;
    await Get.find<MyServices>()
        .sharedPreferences
        .setString(_prefsKey, jsonEncode(all));
  }

  static Future<Map<String, dynamic>> _owners() async {
    final owners = (await _readAll())[_ownersKey];
    if (owners is Map) return Map<String, dynamic>.from(owners);
    return {};
  }

  static void _attachOwner(
    Map<String, dynamic> all, {
    String? username,
    String calc = '',
    String hia = '',
  }) {
    final name = (username ?? _sessionUsername() ?? '').trim().toLowerCase();
    final calcCode = calc.trim();
    final hiaCode = hia.trim();
    if (name.isEmpty || (calcCode.isEmpty && hiaCode.isEmpty)) return;
    final ownersRaw = all[_ownersKey];
    final owners = ownersRaw is Map
        ? Map<String, dynamic>.from(ownersRaw)
        : <String, dynamic>{};
    final previous = owners[name];
    final current = previous is Map
        ? Map<String, dynamic>.from(previous)
        : <String, dynamic>{};
    if (calcCode.isNotEmpty) current['calc'] = calcCode;
    if (hiaCode.isNotEmpty) current['hia'] = hiaCode;
    owners[name] = current;
    all[_ownersKey] = owners;
  }

  static String? _sessionUsername() {
    if (!Get.isRegistered<MyServices>()) return null;
    final prefs = Get.find<MyServices>().sharedPreferences;
    for (final key in ['user_data', 'login_user']) {
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) continue;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! Map) continue;
        final name = decoded['username']?.toString().trim() ?? '';
        if (name.isNotEmpty) return name;
      } catch (_) {}
    }
    final stored = prefs.getString('username')?.trim() ?? '';
    return stored.isEmpty ? null : stored;
  }
}
