// db_initializer.dart
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';

class DbInitializer {
  static Future<Database> initializeDatabase() async {
    String databasePath = await getDatabasesPath();
    String path = join(databasePath, 'archive.db');

    return await openDatabase(
      path,
      version: 23,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onOpen: (db) async {
        await _createWaredSecondaryDocumentsTable(
          db,
          'documents_direction_branch',
        );
        await _createWaredIsolatedChildTables(db, 'DirectionBranch');
        await _addDocAndTawze3DateColumns(db, 'documents');
        await _addDocAndTawze3DateColumns(db, 'documents_no_briefing');
        await _addDocAndTawze3DateColumns(db, 'documents_no_briefing_amana');
        await _addDocAndTawze3DateColumns(db, 'documents_archive');
        await _addDocAndTawze3DateColumns(db, 'documents_direction_branch');
        try {
          await db.execute(
            'ALTER TABLE "officers" ADD COLUMN is_sub INTEGER NOT NULL DEFAULT 0',
          );
        } catch (_) {}
        try {
          await db.execute(
            'ALTER TABLE "branches" ADD COLUMN is_sub INTEGER NOT NULL DEFAULT 0',
          );
        } catch (_) {}
      },
    );
  }

  static Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE "signatures"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        "name" TEXT NOT NULL,
        "signature_path" TEXT NOT NULL,
        "color" TEXT NOT NULL,
        "last_used" TEXT,
        "origin" TEXT NOT NULL DEFAULT 'local',
        "with_date" INTEGER NOT NULL DEFAULT 0,
        "date_stroke_width" REAL
      )
    ''');
    await db.execute('''
      CREATE TABLE "users"(
        "nid" TEXT NOT NULL PRIMARY KEY,
        "display_name" TEXT NOT NULL,
        "username" TEXT NOT NULL,
        "password" TEXT NOT NULL,
        "rank_id" TEXT NOT NULL,
        "photo_path" TEXT NOT NULL,
        "job_name" TEXT NOT NULL,
        "role" INTEGER NOT NULL,
        "biometric_login" INTEGER NOT NULL DEFAULT 0,
        "unit_name" TEXT NOT NULL,
        "unit_logo_path" TEXT NOT NULL,
        "last_login" TEXT NOT NULL,
        "branch_code" TEXT,
        "mgr_level" TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE "officers"(
        "id" INTEGER NOT NULL PRIMARY KEY,
        "branch_code" TEXT,
        "branch_name" TEXT,
        "rank_name" TEXT NOT NULL,
        "officer_name" TEXT NOT NULL,
        "officer_nid" TEXT NOT NULL,
        "is_comm" INTEGER NOT NULL DEFAULT 0,
        "is_sub" INTEGER NOT NULL DEFAULT 0

      )
    ''');
    await db.execute('''
      CREATE TABLE "branches"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        "branch_code" TEXT NOT NULL UNIQUE,
        "branch_head_nid" TEXT NOT NULL UNIQUE,
        "is_main_branch" INTEGER NOT NULL DEFAULT 0,
        "branch_name" TEXT NOT NULL,
        "is_sub" INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE "ranks"(
        "id" INTEGER NOT NULL PRIMARY KEY,
        "rank_code" TEXT NOT NULL UNIQUE,
        "rank_name" TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE "units"(
        "id" INTEGER NOT NULL PRIMARY KEY,
        "unit_code" TEXT NOT NULL UNIQUE,
        "unit_name" TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE "documents"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        "document_id" TEXT NOT NULL UNIQUE,
        "document_number" TEXT ,
        "document_title" TEXT NOT NULL,
        "document_subject" TEXT ,
        "document_date" TEXT NOT NULL,
        "document_time" TEXT NOT NULL,
        "from_dep_code" TEXT NOT NULL,
        "to_dep_code" TEXT NOT NULL,
        "from_dist_dep_code" TEXT NOT NULL,
        "security_code" TEXT NOT NULL,
        "priority_code" TEXT NOT NULL,
        "manager_notes" TEXT NOT NULL,
        "deputy_notes" TEXT NOT NULL,
        "manager_flag" TEXT NOT NULL,
        "deputy_flag" TEXT NOT NULL,
        "from_manager_flag" TEXT NOT NULL,
        "from_deputy_flag" TEXT NOT NULL DEFAULT '0',
        "is_changed" INTEGER NOT NULL DEFAULT 0,
        "exported_date" TEXT,
        "server_synced_at" TEXT,
        "imported_date" TEXT,
        "last_modified" TEXT,
        "doc_in_no" TEXT,
        "is_distributed" INTEGER NOT NULL DEFAULT 0,
        "follow_up_flag" INTEGER NOT NULL DEFAULT 0,
        "follow_up_date" TEXT,
        "source_from_dep_code" TEXT,
        "bool_handwrite" INTEGER NOT NULL DEFAULT 0,
        "doc_status" TEXT,
        "doc_date" TEXT,
        "doc_time" TEXT,
        "tawze3_date" TEXT,
        "tawze3_time" TEXT
      )
    ''');
    await _createWaredSecondaryDocumentsTable(db, 'documents_no_briefing');
    await _createWaredSecondaryDocumentsTable(db, 'documents_no_briefing_amana');
    await _createWaredSecondaryDocumentsTable(db, 'documents_archive');
    await _createWaredSecondaryDocumentsTable(db, 'documents_direction_branch');
    await _createWaredIsolatedChildTables(db, 'NoBriefing');
    await _createWaredIsolatedChildTables(db, 'NoBriefingAmana');
    await _createWaredIsolatedChildTables(db, 'Archive');
    await _createWaredIsolatedChildTables(db, 'DirectionBranch');
    await db.execute('''
      CREATE TABLE "relatedDocuments"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        "document_id" TEXT NOT NULL,
        "document_number" TEXT NOT NULL,
        "document_title" TEXT NOT NULL,
        "parent_document_id" TEXT NOT NULL,
        "parent_document_number" TEXT NOT NULL,
        "document_date" TEXT NOT NULL,
        UNIQUE("document_id", "parent_document_id")
      )
    ''');

    await db.execute('''
      CREATE TABLE "documentFiles"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        "document_id" TEXT NOT NULL,
        "file_path" TEXT NOT NULL UNIQUE,
        "file_type" TEXT NOT NULL,
        "file_extention" TEXT NOT NULL,
        "file_name" TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE "fromDepartments"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        "from_dep_code" TEXT NOT NULL UNIQUE,
        "from_dep_name" TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE "fromDistributors"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        "from_dist_dep_code" TEXT NOT NULL UNIQUE,
        "from_dist_dep_name" TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE "subjects"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        "subject_code" TEXT NOT NULL UNIQUE,
        "subject_name" TEXT NOT NULL
        )
    ''');
    await db.execute('''
      CREATE TABLE "distributions"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        "document_id" TEXT NOT NULL ,
        "person_nid" TEXT ,
        "branch_code" TEXT ,
        "distribution_note" TEXT ,
        "distribution_type" INTEGER DEFAULT -1,
        "is_from_manager" TEXT NOT NULL DEFAULT 0,
        "is_from_deputy" TEXT NOT NULL DEFAULT 0,
        "assignment_end_date" TEXT,
        "is_main" INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE "security"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        "security_code" TEXT NOT NULL UNIQUE,
        "security_name" TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE "priority"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        "priority_code" TEXT NOT NULL UNIQUE,
        "priority_name" TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE "importLogs"(
      "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT ,
      "import_date" TEXT NOT NULL,
      "imported_data_count" INTEGER NOT NULL,
      "imported_from" TEXT DEFAULT 0,
      "imported_to" TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE "exportLogs"(
      "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT ,
      "export_date" TEXT NOT NULL,
      "exported_data_count" INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE "documentsSader"(
      "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT ,
      "document_id" TEXT NOT NULL UNIQUE,
      "document_number" TEXT NOT NULL,
      "document_title" TEXT NOT NULL,
      "document_subject" TEXT NOT NULL,
      "document_date" TEXT NOT NULL,
      "document_time" TEXT NOT NULL,
      "from_dep_code" TEXT NOT NULL,
      "sender" TEXT NOT NULL,
      "sender_rank" TEXT NOT NULL DEFAULT '',
      "last_sender" TEXT NOT NULL,
      "last_sender_rank" TEXT NOT NULL DEFAULT '',
      "to_dep_code" TEXT ,
      "security_code" TEXT NOT NULL,
      "priority_code" TEXT NOT NULL,
      "is_changed" INTEGER NOT NULL DEFAULT 0,
      "exported_date" TEXT,
      "server_synced_at" TEXT,
      "imported_date" TEXT,
      "last_modified" TEXT,
      "is_confirmed" INTEGER NOT NULL DEFAULT 0,
      "top_level" TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE "unitsSader"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        "unit_code" TEXT NOT NULL UNIQUE,
        "unit_name" TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE "documentFilesSader"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        "document_id" TEXT NOT NULL,
        "file_path" TEXT NOT NULL UNIQUE,
        "file_extention" TEXT NOT NULL,
        "file_name" TEXT NOT NULL,
        "file_type" TEXT NOT NULL,
        "editDate" TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE "importLogsSader"(
      "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT ,
      "import_date" TEXT NOT NULL,
      "imported_data_count" INTEGER NOT NULL,
      "imported_from" TEXT DEFAULT 0,
      "imported_to" TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE "exportLogsSader"(
      "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT ,
      "export_date" TEXT NOT NULL,
      "exported_data_count" INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE "timeLineSader"(
      "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT ,
      "document_id" TEXT NOT NULL,
      "sender" TEXT ,
      "sender_date" TEXT ,
      "sender_time" TEXT ,
      "receiver" TEXT ,
      "receiver_date" TEXT ,
      "receiver_time" TEXT
      )
    ''');

    await db.execute('''
      CREATE TABLE "relatedDocumentsSader"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        "document_id" TEXT NOT NULL,
        "document_number" TEXT NOT NULL,
        "document_title" TEXT NOT NULL,
        "parent_document_id" TEXT NOT NULL,
        "parent_document_number" TEXT NOT NULL,
        "document_date" TEXT NOT NULL,
        UNIQUE("document_id", "parent_document_id")
      )
    ''');
    await _createSaderIsolatedTables(db, 'Archive');
    await db.execute('''
      CREATE TABLE "top_levels"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        "user_id" TEXT NOT NULL,
        "civ_id_card_no" TEXT NOT NULL,
        "off_name" TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE "tasherat"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        "tasherat_code" TEXT NOT NULL,
        "tasherat_name" TEXT NOT NULL
      )
    ''');
    await _createAppSettingsTable(db);
    await _createUserNotesTable(db);
  }

  static Future<void> _createAppSettingsTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS "app_settings"(
        "key" TEXT NOT NULL PRIMARY KEY,
        "value" TEXT NOT NULL
      )
    ''');
  }

  static Future<void> _onUpgrade(
      Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // Add assignment_end_date column to distributions table
      try {
        await db.execute(
            'ALTER TABLE distributions ADD COLUMN assignment_end_date TEXT');
      } catch (e) {}
    }
    if (oldVersion < 4) {
      try {
        await db.execute(
            "ALTER TABLE documentsSader ADD COLUMN sender_rank TEXT NOT NULL DEFAULT ''");
      } catch (e) {}
      try {
        await db.execute(
            "ALTER TABLE documentsSader ADD COLUMN last_sender_rank TEXT NOT NULL DEFAULT ''");
      } catch (e) {}
    }
    if (oldVersion < 6) {
      try {
        await db.execute(
            'ALTER TABLE documents ADD COLUMN server_synced_at TEXT');
      } catch (e) {}
      try {
        await db.execute(
            'ALTER TABLE documentsSader ADD COLUMN server_synced_at TEXT');
      } catch (e) {}
    }
    if (oldVersion < 7) {
      // المكاتبات الموزّعة/المعتمدة من السيرفر بدون تعديل محلي — ليست معلّقة للرفع.
      final ts = DateTime.now().toLocal().add(const Duration(hours: 3)).toString();
      final escTs = ts.replaceAll("'", "''");
      try {
        await db.execute(
          "UPDATE documents SET server_synced_at = '$escTs' "
          "WHERE is_distributed = 1 "
          "AND (is_changed IS NULL OR is_changed = 0) "
          "AND (server_synced_at IS NULL OR server_synced_at = '')",
        );
      } catch (e) {}
      try {
        await db.execute(
          "UPDATE documentsSader SET server_synced_at = '$escTs' "
          "WHERE is_confirmed IN (1, 2) "
          "AND (is_changed IS NULL OR is_changed = 0) "
          "AND (server_synced_at IS NULL OR server_synced_at = '')",
        );
      } catch (e) {}
    }
    if (oldVersion < 8) {
      await _migrateRelatedDocumentsTable(db, 'relatedDocuments');
      await _migrateRelatedDocumentsTable(db, 'relatedDocumentsSader');
    }
    if (oldVersion < 9) {
      await _createWaredSecondaryDocumentsTable(db, 'documents_no_briefing');
      await _createWaredSecondaryDocumentsTable(db, 'documents_archive');
    }
    if (oldVersion < 10) {
      await _createWaredIsolatedChildTables(db, 'NoBriefing');
      await _createWaredIsolatedChildTables(db, 'Archive');
    }
    if (oldVersion < 11) {
      await _addFollowUpColumns(db, 'documents');
      await _addFollowUpColumns(db, 'documents_no_briefing');
      await _addFollowUpColumns(db, 'documents_archive');
    }
    if (oldVersion < 12) {
      try {
        await db.execute(
          "ALTER TABLE signatures ADD COLUMN origin TEXT NOT NULL DEFAULT 'local'",
        );
      } catch (_) {}
    }
    if (oldVersion < 13) {
      await _createAppSettingsTable(db);
    }
    if (oldVersion < 14) {
      try {
        await db.execute(
          'ALTER TABLE signatures ADD COLUMN with_date INTEGER NOT NULL DEFAULT 0',
        );
      } catch (_) {}
      try {
        await db.execute(
          'ALTER TABLE signatures ADD COLUMN date_stroke_width REAL',
        );
      } catch (_) {}
    }
    if (oldVersion < 15) {
      await _createSaderIsolatedTables(db, 'Archive');
    }
    if (oldVersion < 16) {
      await _addSourceDepCodeColumn(db, 'documents');
      await _addSourceDepCodeColumn(db, 'documents_no_briefing');
      await _addSourceDepCodeColumn(db, 'documents_archive');
    }
    if (oldVersion < 17) {
      await _addBoolHandwriteColumn(db, 'documents');
      await _addBoolHandwriteColumn(db, 'documents_no_briefing');
      await _addBoolHandwriteColumn(db, 'documents_archive');
    }
    if (oldVersion < 18) {
      await _addDocStatusColumn(db, 'documents');
      await _addDocStatusColumn(db, 'documents_no_briefing');
      await _addDocStatusColumn(db, 'documents_archive');
    }
    if (oldVersion < 19) {
      await _createWaredSecondaryDocumentsTable(db, 'documents_no_briefing_amana');
      await _createWaredIsolatedChildTables(db, 'NoBriefingAmana');
    }
    if (oldVersion < 20) {
      await _addDocAndTawze3DateColumns(db, 'documents');
      await _addDocAndTawze3DateColumns(db, 'documents_no_briefing');
      await _addDocAndTawze3DateColumns(db, 'documents_no_briefing_amana');
      await _addDocAndTawze3DateColumns(db, 'documents_archive');
      try {
        await db.execute('UPDATE documents SET doc_date = document_date WHERE doc_date IS NULL OR doc_date = ""');
        await db.execute('UPDATE documents SET doc_time = document_time WHERE doc_time IS NULL OR doc_time = ""');
      } catch (_) {}
    }
    if (oldVersion < 21) {
      await _createWaredSecondaryDocumentsTable(
        db,
        'documents_direction_branch',
      );
      await _createWaredIsolatedChildTables(db, 'DirectionBranch');
    }
    if (oldVersion < 22) {
      await _createUserNotesTable(db);
    }
    if (oldVersion < 23) {
      // منبّه الملاحظات. لو الجدول اتعمل لتوّه (من < 22) العمود موجود أصلاً.
      try {
        await db.execute(
          'ALTER TABLE "user_notes" '
          'ADD COLUMN "reminder_json" TEXT NOT NULL DEFAULT \'\'',
        );
      } catch (_) {}
    }
  }

  /// ملاحظات المستخدم الخاصة (تاب «ملاحظاتي») — محلية بالكامل ومربوطة بـ owner_id.
  static Future<void> _createUserNotesTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS "user_notes"(
        "id" TEXT NOT NULL PRIMARY KEY,
        "owner_id" TEXT NOT NULL,
        "title" TEXT NOT NULL DEFAULT '',
        "body_json" TEXT NOT NULL DEFAULT '',
        "plain_text" TEXT NOT NULL DEFAULT '',
        "drawing_json" TEXT NOT NULL DEFAULT '',
        "color" INTEGER NOT NULL DEFAULT 0,
        "pinned" INTEGER NOT NULL DEFAULT 0,
        "reminder_json" TEXT NOT NULL DEFAULT '',
        "created_at" INTEGER NOT NULL,
        "updated_at" INTEGER NOT NULL
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS "idx_user_notes_owner" '
      'ON "user_notes" ("owner_id", "updated_at")',
    );
  }

  static Future<void> _addDocAndTawze3DateColumns(
    Database db,
    String tableName,
  ) async {
    try {
      await db.execute('ALTER TABLE "$tableName" ADD COLUMN doc_date TEXT');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE "$tableName" ADD COLUMN doc_time TEXT');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE "$tableName" ADD COLUMN tawze3_date TEXT');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE "$tableName" ADD COLUMN tawze3_time TEXT');
    } catch (_) {}
  }

  /// 0/1 — استُخدم القلم على المكاتبة قبل الحرق. يُرسل في Insertwaredafteredit.
  /// حالة المكاتبة كما وردت من السيرفر (`DOC_STATUS`) — تُعاد في Sendtomgr.
  static Future<void> _addDocStatusColumn(
    Database db,
    String tableName,
  ) async {
    try {
      await db.execute(
        'ALTER TABLE "$tableName" ADD COLUMN doc_status TEXT',
      );
    } catch (_) {}
  }

  static Future<void> _addBoolHandwriteColumn(
    Database db,
    String tableName,
  ) async {
    try {
      await db.execute(
        'ALTER TABLE "$tableName" ADD COLUMN bool_handwrite INTEGER NOT NULL DEFAULT 0',
      );
    } catch (_) {}
  }

  /// كود الجهة المرسِلة كما ورد من السيرفر — عمود `from_dep_code` يخزّن الاسم،
  /// والاستنتاج العكسي بالاسم غير موثوق (أسماء مكررة لأكواد مختلفة).
  static Future<void> _addSourceDepCodeColumn(
    Database db,
    String tableName,
  ) async {
    try {
      await db.execute(
        'ALTER TABLE "$tableName" ADD COLUMN source_from_dep_code TEXT',
      );
    } catch (_) {}
  }

  /// جداول صادر معزولة (أرشيف الصادر) — نفس أعمدة الصادر حديثاً.
  static Future<void> _createSaderIsolatedTables(
    Database db,
    String suffix,
  ) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS "documentsSader$suffix"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT ,
        "document_id" TEXT NOT NULL UNIQUE,
        "document_number" TEXT NOT NULL,
        "document_title" TEXT NOT NULL,
        "document_subject" TEXT NOT NULL,
        "document_date" TEXT NOT NULL,
        "document_time" TEXT NOT NULL,
        "from_dep_code" TEXT NOT NULL,
        "sender" TEXT NOT NULL,
        "sender_rank" TEXT NOT NULL DEFAULT '',
        "last_sender" TEXT NOT NULL,
        "last_sender_rank" TEXT NOT NULL DEFAULT '',
        "to_dep_code" TEXT ,
        "security_code" TEXT NOT NULL,
        "priority_code" TEXT NOT NULL,
        "is_changed" INTEGER NOT NULL DEFAULT 0,
        "exported_date" TEXT,
        "server_synced_at" TEXT,
        "imported_date" TEXT,
        "last_modified" TEXT,
        "is_confirmed" INTEGER NOT NULL DEFAULT 0,
        "top_level" TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS "documentFilesSader$suffix"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        "document_id" TEXT NOT NULL,
        "file_path" TEXT NOT NULL UNIQUE,
        "file_extention" TEXT NOT NULL,
        "file_name" TEXT NOT NULL,
        "file_type" TEXT NOT NULL,
        "editDate" TEXT
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS "relatedDocumentsSader$suffix"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        "document_id" TEXT NOT NULL,
        "document_number" TEXT NOT NULL,
        "document_title" TEXT NOT NULL,
        "parent_document_id" TEXT NOT NULL,
        "parent_document_number" TEXT NOT NULL,
        "document_date" TEXT NOT NULL,
        UNIQUE("document_id", "parent_document_id")
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS "timeLineSader$suffix"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT ,
        "document_id" TEXT NOT NULL,
        "sender" TEXT ,
        "sender_date" TEXT ,
        "sender_time" TEXT ,
        "receiver" TEXT ,
        "receiver_date" TEXT ,
        "receiver_time" TEXT
      )
    ''');
  }

  static Future<void> _addFollowUpColumns(Database db, String tableName) async {
    try {
      await db.execute(
        'ALTER TABLE "$tableName" ADD COLUMN follow_up_flag INTEGER NOT NULL DEFAULT 0',
      );
    } catch (_) {}
    try {
      await db.execute(
        'ALTER TABLE "$tableName" ADD COLUMN follow_up_date TEXT',
      );
    } catch (_) {}
  }

  static Future<void> _createWaredIsolatedChildTables(
    Database db,
    String suffix,
  ) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS "relatedDocuments$suffix"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        "document_id" TEXT NOT NULL,
        "document_number" TEXT NOT NULL,
        "document_title" TEXT NOT NULL,
        "parent_document_id" TEXT NOT NULL,
        "parent_document_number" TEXT NOT NULL,
        "document_date" TEXT NOT NULL,
        UNIQUE("document_id", "parent_document_id")
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS "documentFiles$suffix"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        "document_id" TEXT NOT NULL,
        "file_path" TEXT NOT NULL UNIQUE,
        "file_type" TEXT NOT NULL,
        "file_extention" TEXT NOT NULL,
        "file_name" TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS "distributions$suffix"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        "document_id" TEXT NOT NULL ,
        "person_nid" TEXT ,
        "branch_code" TEXT ,
        "distribution_note" TEXT ,
        "distribution_type" INTEGER DEFAULT -1,
        "is_from_manager" TEXT NOT NULL DEFAULT 0,
        "is_from_deputy" TEXT NOT NULL DEFAULT 0,
        "assignment_end_date" TEXT,
        "is_main" INTEGER NOT NULL DEFAULT 0
      )
    ''');
  }

  static Future<void> _createWaredSecondaryDocumentsTable(
    Database db,
    String tableName,
  ) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS "$tableName"(
        "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        "document_id" TEXT NOT NULL UNIQUE,
        "document_number" TEXT ,
        "document_title" TEXT NOT NULL,
        "document_subject" TEXT ,
        "document_date" TEXT NOT NULL,
        "document_time" TEXT NOT NULL,
        "from_dep_code" TEXT NOT NULL,
        "to_dep_code" TEXT NOT NULL,
        "from_dist_dep_code" TEXT NOT NULL,
        "security_code" TEXT NOT NULL,
        "priority_code" TEXT NOT NULL,
        "manager_notes" TEXT NOT NULL,
        "deputy_notes" TEXT NOT NULL,
        "manager_flag" TEXT NOT NULL,
        "deputy_flag" TEXT NOT NULL,
        "from_manager_flag" TEXT NOT NULL,
        "from_deputy_flag" TEXT NOT NULL DEFAULT '0',
        "is_changed" INTEGER NOT NULL DEFAULT 0,
        "exported_date" TEXT,
        "server_synced_at" TEXT,
        "imported_date" TEXT,
        "last_modified" TEXT,
        "doc_in_no" TEXT,
        "is_distributed" INTEGER NOT NULL DEFAULT 0,
        "follow_up_flag" INTEGER NOT NULL DEFAULT 0,
        "follow_up_date" TEXT,
        "source_from_dep_code" TEXT,
        "bool_handwrite" INTEGER NOT NULL DEFAULT 0,
        "doc_status" TEXT,
        "doc_date" TEXT,
        "doc_time" TEXT,
        "tawze3_date" TEXT,
        "tawze3_time" TEXT
      )
    ''');
  }

  /// Same إيماء (DOC_ID) may link to multiple parent letters — unique per pair.
  static Future<void> _migrateRelatedDocumentsTable(
    Database db,
    String tableName,
  ) async {
    final newTable = '${tableName}_v8';
    try {
      await db.execute('''
        CREATE TABLE "$newTable"(
          "id" INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
          "document_id" TEXT NOT NULL,
          "document_number" TEXT NOT NULL,
          "document_title" TEXT NOT NULL,
          "parent_document_id" TEXT NOT NULL,
          "parent_document_number" TEXT NOT NULL,
          "document_date" TEXT NOT NULL,
          UNIQUE("document_id", "parent_document_id")
        )
      ''');
      await db.execute('''
        INSERT OR IGNORE INTO "$newTable"
          (id, document_id, document_number, document_title, parent_document_id,
           parent_document_number, document_date)
        SELECT id, document_id, document_number, document_title, parent_document_id,
               parent_document_number, document_date
        FROM "$tableName"
      ''');
      await db.execute('DROP TABLE "$tableName"');
      await db.execute('ALTER TABLE "$newTable" RENAME TO "$tableName"');
    } catch (e) {}
  }

  static Future<void> deleteDatabaseFile() async {
    String databasePath = await getDatabasesPath();
    String path = join(databasePath, 'archive.db');
    await deleteDatabase(path);
  }
}
