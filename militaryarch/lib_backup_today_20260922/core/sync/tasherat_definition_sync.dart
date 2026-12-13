import 'package:flutter/foundation.dart';

import '../database/db_handler.dart';

/// مزامنة تعريف التأشيرات من الـ API إلى SQLite مع الحفاظ على المحلي.
class TasheratDefinitionSync {
  TasheratDefinitionSync._();

  /// كود التأشيرات المضافة أوفلاين من التابلت فقط.
  static const String localCode = '000000';

  /// يستبدل صفوف السيرفر ويُبقي `000000` في آخر الجدول (مناسب لـ ORDER BY id ASC).
  static Future<void> replaceFromApiDefinition(
    SqlDb db,
    Map<String, dynamic> data,
  ) async {
    final raw = data['TASHERAT'] as List<dynamic>? ?? [];
    final rows = <Map<String, String>>[];
    for (final t in raw) {
      if (t is! Map) continue;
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
      if (code.isEmpty || name.isEmpty) continue;
      if (code == localCode) continue;
      rows.add({'tasherat_code': code, 'tasherat_name': name});
    }
    await replaceFromApiRows(db, rows);
  }

  static Future<void> replaceFromApiRows(
    SqlDb db,
    List<Map<String, String>> apiRows,
  ) async {
    final locals = await db.readData(
      "SELECT tasherat_name FROM tasherat WHERE tasherat_code = '$localCode'",
    );

    final seenNames = <String>{};

    await db.runTransaction((txn) async {
      await txn.delete('tasherat');
      for (final t in apiRows) {
        final code = (t['tasherat_code'] ?? '').replaceAll("'", "''");
        final name = (t['tasherat_name'] ?? '').replaceAll("'", "''");
        if (code.isEmpty || name.isEmpty) continue;
        final normName = name.trim().toLowerCase();
        if (seenNames.contains(normName)) continue;
        seenNames.add(normName);
        await txn.rawInsert(
          "INSERT INTO tasherat (tasherat_code, tasherat_name) "
          "VALUES ('$code', '$name')",
        );
      }
      for (final local in locals) {
        final name =
            (local['tasherat_name']?.toString() ?? '').replaceAll("'", "''");
        if (name.isEmpty) continue;
        final normName = name.trim().toLowerCase();
        if (seenNames.contains(normName)) continue;
        seenNames.add(normName);
        await txn.rawInsert(
          "INSERT INTO tasherat (tasherat_code, tasherat_name) "
          "VALUES ('$localCode', '$name')",
        );
      }
    });

    debugPrint(
      '[TasheratDefinitionSync] uniqueInserted=${seenNames.length} '
      'api=${apiRows.length} localRaw=${locals.length}',
    );
  }
}
