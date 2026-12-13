import 'db_handler.dart';

class DbSeeder {
  final SqlDb _db = SqlDb();

  Future<void> seedRanks() async {
    final existing = await _db.readData("SELECT COUNT(*) as count FROM ranks");
    final count = existing.first["count"] as int;

    if (count == 0) {
      await _db.insertData(
          "INSERT INTO ranks (rank_code, rank_name) VALUES (-1, 'مساعد')");
      await _db.insertData(
          "INSERT INTO ranks (rank_code, rank_name) VALUES (1, 'ملازم')");
      await _db.insertData(
          "INSERT INTO ranks (rank_code, rank_name) VALUES (2, 'ملازم أول')");
      await _db.insertData(
          "INSERT INTO ranks (rank_code, rank_name) VALUES (3, 'نقيب')");
      await _db.insertData(
          "INSERT INTO ranks (rank_code, rank_name) VALUES (4, 'رائد')");
      await _db.insertData(
          "INSERT INTO ranks (rank_code, rank_name) VALUES (5, 'مقدم')");
      await _db.insertData(
          "INSERT INTO ranks (rank_code, rank_name) VALUES (6, 'عقيد')");
      await _db.insertData(
          "INSERT INTO ranks (rank_code, rank_name) VALUES (7, 'عميد')");
      await _db.insertData(
          "INSERT INTO ranks (rank_code, rank_name) VALUES (8, 'لواء')");
      } else {
      }
  }

  Future<void> seedSecurity() async {
    final existing =
        await _db.readData("SELECT COUNT(*) as count FROM security");
    final count = existing.first["count"] as int;

    if (count == 0) {
      await _db.insertData(
          "INSERT INTO security (security_code, security_name) VALUES ('1', 'سري')");

      } else {
      }
  }

  Future<void> seedPriority() async {
    final existing =
        await _db.readData("SELECT COUNT(*) as count FROM priority");
    final count = existing.first["count"] as int;

    if (count == 0) {
      await _db.insertData(
          "INSERT INTO priority (priority_code, priority_name) VALUES (1, 'عاجل')");
      } else {
      }
  }

  Future<void> printRanks() async {
    final data = await _db.readData("SELECT * FROM ranks");
    if (data.isEmpty) {
      } else {
      for (var row in data) {
        }
    }
  }

  Future<void> printOfficers() async {
    final data = await _db.readData("""
      SELECT * FROM officers
    """);

    if (data.isEmpty) {
      } else {
      for (var row in data) {
        }
      }
  }

  Future<void> printBranches() async {
    final data = await _db.readData("SELECT * FROM branches");
    if (data.isEmpty) {
      } else {
      for (var row in data) {
        }
      }
  }

  Future<void> printUsers() async {
    final data = await _db.readData("SELECT * FROM users");
    if (data.isEmpty) {
      } else {
      for (var row in data) {
        }
      }
  }

  Future<void> seedUsers() async {
    final existing = await _db.readData("SELECT COUNT(*) as count FROM users");
    final count = existing.first["count"] as int;

    if (count == 0) {
      await _db.insertData(
          "INSERT INTO users (nid, display_name, username, password, rank_id, photo_path, job_name, role, biometric_login, unit_name, unit_logo_path, last_login) VALUES ('12345678912345', '', 'com', '123', '8', 'commandor.png', '', 3, 0, '', 'unitlogo.png', '23/05/2025')");
      await _db.insertData(
          "INSERT INTO users (nid, display_name, username, password, rank_id, photo_path, job_name, role, biometric_login, unit_name, unit_logo_path, last_login) VALUES ('12345678912349', 'office_name', 'office', '123456', '-1', 'office.png', 'office', 2, 0, 'unit name', 'unitlogo.png', '23/05/2025')");
      await _db.insertData(
          "INSERT INTO users (nid, display_name, username, password, rank_id, photo_path, job_name, role, biometric_login, unit_name, unit_logo_path, last_login) VALUES ('12345678912346', 'admin_name', 'admin', '123456', '3', 'admin.png', 'admin', 1, 0, 'unit name', 'unitlogo.png', '23/05/2025')");
      } else {
      }
  }

  Future<void> seedSignatures() async {
    final existing =
        await _db.readData("SELECT COUNT(*) as count FROM signatures");
    final count = existing.first["count"] as int;

    if (count == 0) {
      // Add a default green signature for wared documents
      await _db.insertData(
          "INSERT INTO signatures (name, signature_path, color, last_used, origin) VALUES ('توقيع افتراضي للوارد', 'assets/images/signature.png', '#00FF00', NULL, 'local')");

      // Add a default black signature for sader documents
      await _db.insertData(
          "INSERT INTO signatures (name, signature_path, color, last_used, origin) VALUES ('توقيع افتراضي للصادر', 'assets/images/signature.png', '#000000', NULL, 'local')");

      } else {
      }
  }

  Future<void> printSignatures() async {
    final data = await _db.readData("SELECT * FROM signatures");
    if (data.isEmpty) {
      } else {
      for (var row in data) {
        }
      }
  }

  Future<void> seedAll() async {
    await seedRanks();
    await seedUsers();
    await seedSignatures();
    await seedSecurity();
    await seedPriority();
  }

  Future<void> printAll() async {
    await printRanks();
    await printBranches();
    await printOfficers();
    await printUsers();
    await printSignatures();
    await printTasherat();
  }

  Future<void> printTasherat() async {
    final data = await _db.readData("SELECT * FROM tasherat");
    if (data.isEmpty) {
      } else {
      for (var row in data) {
        }
      }
  }
}
