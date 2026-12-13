import 'dart:async';

import 'package:sqflite/sqflite.dart';

import 'db_init.dart';

/// Singleton SQLite access — all operations are serialized on one connection
/// to avoid "database has been locked" contention under concurrent sync/UI.
class SqlDb {
  static Database? _db;
  static Future<void> _opChain = Future.value();

  static Future<T> _serialized<T>(Future<T> Function() action) {
    final result = _opChain.then((_) => action());
    _opChain = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<Database> get database async {
    return _serialized(() async {
      _db ??= await DbInitializer.initializeDatabase();
      return _db!;
    });
  }

  Future<Database?> get db async => database;

  Future<T> runTransaction<T>(Future<T> Function(Transaction txn) action) {
    return _serialized(() async {
      final conn = _db ??= await DbInitializer.initializeDatabase();
      return conn.transaction(action);
    });
  }

  /// يرسل مجموعة أوامر في نداء واحد ثم commit واحد.
  /// جوه الـ callback استخدم batch فقط، من غير [insertData] أو [readData].
  Future<void> runBatch(void Function(Batch batch) build) {
    return _serialized(() async {
      final conn = _db ??= await DbInitializer.initializeDatabase();
      final batch = conn.batch();
      build(batch);
      await batch.commit(noResult: true);
    });
  }

  Future<List<Map>> readData(String sql) {
    return _serialized(() async {
      final conn = _db ??= await DbInitializer.initializeDatabase();
      return conn.rawQuery(sql);
    });
  }

  Future<int> insertData(String sql) {
    return _serialized(() async {
      final conn = _db ??= await DbInitializer.initializeDatabase();
      return conn.rawInsert(sql);
    });
  }

  Future<int> updateData(String sql) {
    return _serialized(() async {
      final conn = _db ??= await DbInitializer.initializeDatabase();
      return conn.rawUpdate(sql);
    });
  }

  Future<int> deleteData(String sql) {
    return _serialized(() async {
      final conn = _db ??= await DbInitializer.initializeDatabase();
      return conn.rawDelete(sql);
    });
  }

  Future<void> deleteDatabase() {
    return _serialized(() async {
      await DbInitializer.deleteDatabaseFile();
      _db = null;
    });
  }
}
