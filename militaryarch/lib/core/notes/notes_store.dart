import 'dart:convert';

import 'package:get/get.dart';
import 'package:sqflite/sqflite.dart';

import '../api/real_api_mapper.dart';
import '../database/db_handler.dart';
import '../services/services.dart';
import 'user_note.dart';

/// تخزين «ملاحظاتي» محلياً في SQLite. كل ملاحظة مربوطة بـ owner_id للمستخدم،
/// فلا يشوفها غيره حتى لو دخل مستخدم تاني على نفس الجهاز، وتشتغل أوفلاين.
class NotesStore {
  NotesStore._();

  static const _table = 'user_notes';
  static final SqlDb _db = SqlDb();

  /// يُستدعى بعد أي حفظ/حذف (تستخدمه خدمة منبّهات الملاحظات لإعادة الجدولة).
  static void Function()? onChanged;

  /// معرّف المستخدم الحالي: الرقم القومي، وإلا اسم المستخدم.
  static String currentOwnerId() {
    final prefs = Get.find<MyServices>().sharedPreferences;
    for (final key in ['login_user', 'user_data']) {
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) continue;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! Map) continue;
        final nid = RealApiMapper.normalizeNumericId(decoded['nid']);
        if (nid.isNotEmpty) return nid;
        final username = decoded['username']?.toString().trim() ?? '';
        if (username.isNotEmpty) return username;
      } catch (_) {}
    }
    return '';
  }

  static Future<List<UserNote>> list(String ownerId) async {
    if (ownerId.isEmpty) return const [];
    final rows = await _db.runTransaction((txn) {
      return txn.query(
        _table,
        where: 'owner_id = ?',
        whereArgs: [ownerId],
        orderBy: 'updated_at DESC',
      );
    });
    return rows.map(UserNote.fromRow).toList();
  }

  static Future<void> upsert(UserNote note) async {
    if (note.ownerId.isEmpty) return;
    await _db.runTransaction((txn) {
      return txn.insert(
        _table,
        note.toRow(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
    onChanged?.call();
  }

  static Future<void> delete(UserNote note) async {
    await _db.runTransaction((txn) {
      return txn.delete(
        _table,
        where: 'id = ? AND owner_id = ?',
        whereArgs: [note.id, note.ownerId],
      );
    });
    onChanged?.call();
  }
}
