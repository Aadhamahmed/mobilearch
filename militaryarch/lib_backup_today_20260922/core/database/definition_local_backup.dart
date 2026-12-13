import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'db_handler.dart';

/// نسخ احتياطي لجداول التعريف قبل مزامنة الـ API الحقيقي، واستعادة تلقائية
/// عند العودة لوضع offline إذا كانت القاعدة ما زالت ملوثة ببيانات mock من إصدارات قديمة.
class DefinitionLocalBackup {
  DefinitionLocalBackup._();

  static const _fileName = 'definition_local_backup.json';
  static const _version = 1;

  static Future<File> _backupFile() async {
    final dir = await getApplicationDocumentsDirectory();
    return File('${dir.path}/$_fileName');
  }

  /// يُستدعى قبل `_syncDefinitionToSQLite` (وضع online حقيقي فقط)
  static Future<void> saveSnapshotIfPossible() async {
    try {
      final db = SqlDb();
      final officers = await db.readData('SELECT * FROM officers');
      final branches = await db.readData('SELECT * FROM branches');
      final tasherat = await db.readData('SELECT * FROM tasherat');
      final topLevels = await db.readData('SELECT * FROM top_levels');
      final u = await db.readData(
          'SELECT branch_code, mgr_level FROM users WHERE role = 3');
      final payload = {
        'version': _version,
        'commander': u.isNotEmpty
            ? {
                'branch_code': u.first['branch_code'],
                'mgr_level': u.first['mgr_level'],
              }
            : null,
        'officers': officers,
        'branches': branches,
        'tasherat': tasherat,
        'top_levels': topLevels,
      };
      final f = await _backupFile();
      await f.writeAsString(jsonEncode(payload));
      print('💾 [DefinitionBackup] حُفظت نسخة قبل المزامنة: ضباط=${officers.length} أفرع=${branches.length} تاشيرات=${tasherat.length}');
    } catch (e) {
      print('💾 [DefinitionBackup] تعذر حفظ النسخة: $e');
    }
  }

  /// يُستدعى عند الانتقال إلى offline: استعادة من ملف، أو إزالة بقايا الـ mock إن أمكن.
  static Future<void> tryRecoverIfPolluted() async {
    try {
      final db = SqlDb();
      if (!await _looksLikeMockPollution(db)) {
        return;
      }
      print('🧹 [DefinitionBackup] اكتشاف بقايا بيانات تجريبية في SQLite');

      final f = await _backupFile();
      if (f.existsSync()) {
        final raw = await f.readAsString();
        final data = jsonDecode(raw) as Map<String, dynamic>;
        if (data['version'] == _version) {
          final ok = await _restoreFromJson(db, data);
          if (ok) {
            print('🧹 [DefinitionBackup] ✅ استُرجِعت النسخة الاحتياطية المحلية');
            return;
          }
        }
      }

      await _stripMockRowsAndFixCommanderBranch(db);
      print('🧹 [DefinitionBackup] ⚠ تُم تنظيف بقايا الـ mock + تصحيح فرع القائد من المستندات. أعد استيراد الضباط/الأفرع/التاشيرات من الإدارة إن لزم');
    } catch (e, st) {
      print('🧹 [DefinitionBackup] خطأ: $e\n$st');
    }
  }

  static Future<bool> _looksLikeMockPollution(SqlDb db) async {
    final u = await db.readData('SELECT branch_code FROM users WHERE role = 3');
    if (u.isEmpty) return false;
    final bc = u.first['branch_code']?.toString() ?? '';
    if (bc != 'B001') {
      // غالباً ليس وضع الـ mock القديم
      return false;
    }
    final t = await db.readData(
        "SELECT COUNT(*) as c FROM tasherat WHERE tasherat_code = 'T01'");
    final tCount = t.first['c'] is int
        ? t.first['c'] as int
        : int.parse(t.first['c'].toString());
    if (tCount == 0) return false;
    return true;
  }

  static Future<bool> _restoreFromJson(
      SqlDb dbHandler, Map<String, dynamic> data) async {
    final commander = data['commander'] as Map<String, dynamic>?;
    final officers = (data['officers'] as List<dynamic>?) ?? [];
    final branches = (data['branches'] as List<dynamic>?) ?? [];
    final tasherat = (data['tasherat'] as List<dynamic>?) ?? [];
    final topLevels = (data['top_levels'] as List<dynamic>?) ?? [];

    if (officers.isEmpty && branches.isEmpty && tasherat.isEmpty) {
      return false;
    }

    await dbHandler.runTransaction((txn) async {
      await txn.delete('officers');
      await txn.delete('branches');
      await txn.delete('tasherat');
      await txn.delete('top_levels');

      for (final o in officers) {
        final m = _normalizeMap(o as Map<dynamic, dynamic>);
        if (m.isNotEmpty) await txn.insert('officers', m);
      }
      for (final b in branches) {
        final m = _normalizeMap(b as Map<dynamic, dynamic>);
        if (m.isNotEmpty) await txn.insert('branches', m);
      }
      for (final t in tasherat) {
        final m = _normalizeMap(t as Map<dynamic, dynamic>);
        if (m.isNotEmpty) await txn.insert('tasherat', m);
      }
      for (final tl in topLevels) {
        final m = _normalizeMap(tl as Map<dynamic, dynamic>);
        if (m.isNotEmpty) await txn.insert('top_levels', m);
      }
    });

    if (commander != null) {
      final b = commander['branch_code']?.toString();
      final m = commander['mgr_level']?.toString();
      final partB = (b == null || b.isEmpty)
          ? 'branch_code = NULL'
          : "branch_code = '${b.replaceAll("'", "''")}'";
      final partM = (m == null || m.isEmpty)
          ? 'mgr_level = NULL'
          : "mgr_level = '${m.replaceAll("'", "''")}'";
      await dbHandler.updateData('UPDATE users SET $partB, $partM WHERE role = 3');
    }
    return true;
  }

  static Map<String, Object?> _normalizeMap(Map<dynamic, dynamic> raw) {
    final o = <String, Object?>{};
    for (final e in raw.entries) {
      o[e.key.toString()] = e.value;
    }
    return o;
  }

  /// بدون نسخة احتياطية: حذف صفوف الـ mock المعروفة + محاولة تعيين فرع القائد من المستندات
  static Future<void> _stripMockRowsAndFixCommanderBranch(
      SqlDb db) async {
    final suggested = await _suggestCommanderBranchFromDocuments(db);
    if (suggested != null && suggested.isNotEmpty) {
      await db.updateData(
        "UPDATE users SET branch_code = '${suggested.replaceAll("'", "''")}' "
        "WHERE role = 3",
      );
      print('🧹 [DefinitionBackup] → branch_code للقائد = $suggested (من to_dep_code في المستندات)');
    } else {
      // لا نلغي mgr_level — قد تكون قيمة صالحة
      await db.updateData('UPDATE users SET branch_code = NULL WHERE role = 3');
    }

    await db.deleteData("DELETE FROM officers WHERE officer_nid IN ('11111111111111', '22222222222222')");
    await db.deleteData("DELETE FROM branches WHERE branch_code IN ('B001', 'B002')");
    await db
        .deleteData("DELETE FROM tasherat WHERE tasherat_code IN ('T01', 'T02', 'T03')");
  }

  static Future<String?> _suggestCommanderBranchFromDocuments(SqlDb db) async {
    final r = await db.readData(
        'SELECT to_dep_code FROM documents WHERE to_dep_code IS NOT NULL AND to_dep_code != \'\' LIMIT 1');
    if (r.isEmpty) return null;
    return r.first['to_dep_code']?.toString();
  }
}
