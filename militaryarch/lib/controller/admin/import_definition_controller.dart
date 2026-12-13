import 'dart:convert';
import 'dart:io';
import 'package:get/get.dart';
import 'package:file_picker/file_picker.dart';
import 'package:newmsdcarcheive/core/api/real_api_mapper.dart';
import 'package:newmsdcarcheive/core/database/db_seeder.dart';
import '../../../../core/database/db_handler.dart';
import '../../../../core/database/officer_rank_resolver.dart';

class ImportDefinitionController extends GetxController {
  final SqlDb _db = SqlDb();
  final RxBool isLoading = false.obs;
  final RxString currentOperation = ''.obs;
  final RxString statusMessage = ''.obs;
  final RxBool isSuccess = false.obs;
  final RxList<String> completedOperations = <String>[].obs;

  Future<void> pickAndProcessJsonFile() async {
    try {
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json'],
      );

      if (result != null) {
        isLoading.value = true;
        isSuccess.value = false;
        completedOperations.clear(); // Read and parse JSON file
        File file = File(result.files.single.path!);
        String jsonString = await file.readAsString();
        Map<String, dynamic> jsonData = json.decode(jsonString);

        // Update user data
        if (jsonData['USERINFO'] != null) {
          currentOperation.value = 'جارى تحديث بيانات القائد...';
          await _updateUserData(jsonData['USERINFO'] as Map<String, dynamic>);
          await Future.delayed(const Duration(milliseconds: 1000));
        } else {
          completedOperations.add('تم تخطي بيانات القائد - غير موجودة');
        }

        // Update unit data
        if (jsonData['UNITINFO'] != null) {
          currentOperation.value = 'جارى تحديث بيانات الوحدة...';
          await _updateUnitData(jsonData['UNITINFO'] as Map<String, dynamic>);
          await Future.delayed(const Duration(milliseconds: 1000));
        } else {
          completedOperations.add('تم تخطي بيانات الوحدة - غير موجودة');
        }

        // Update officers data
        if (jsonData['OFFICERS'] != null) {
          currentOperation.value = 'جارى تحديث بيانات الضباط...';
          await _updateOfficersData(
              jsonData['OFFICERS'] as List<dynamic>, jsonData['USERINFO']);
          await Future.delayed(const Duration(milliseconds: 1000));
        } else {
          completedOperations.add('تم تخطي بيانات الضباط - غير موجودة');
        }

        // Update branches data
        if (jsonData['BRANCHES'] != null) {
          currentOperation.value = 'جارى تحديث بيانات الأفرع...';
          await _updateBranchesData(jsonData['BRANCHES'] as List<dynamic>);
          await Future.delayed(const Duration(milliseconds: 1000));
        } else {
          completedOperations.add('تم تخطي بيانات الأفرع - غير موجودة');
        }
        if (jsonData['TOPLEVELS'] != null) {
          currentOperation.value = 'جارى تحديث بيانات المستوى الأعلى...';
          await _updateTopLevelsData(
              jsonData['TOPLEVELS'], jsonData['USERINFO']);
          await Future.delayed(const Duration(milliseconds: 1000));
        } else {
          completedOperations.add('تم تخطي بيانات الأفرع - غير موجودة');
        }

        isSuccess.value = true;
        statusMessage.value = 'تم استيراد البيانات بنجاح';
        currentOperation.value = '';
      }
      final seeder = DbSeeder();
      await seeder.printAll();
    } catch (e) {
      isSuccess.value = false;
      statusMessage.value = 'حدث خطأ أثناء استيراد البيانات: $e';
      currentOperation.value = '';
      } finally {
      isLoading.value = false;
    }
  }

  Future<void> _updateUserData(Map<String, dynamic> userInfo) async {
    try {
      if (userInfo['NID'] != null) {
        await _db.updateData(
            "UPDATE users SET nid = '${userInfo['NID']}' , branch_code = '${userInfo['BRANCH_NO']}', mgr_level = '${userInfo['MGR_LEVEL']}'  WHERE role = 3");
        completedOperations.add('تم تحديث بيانات القائد');
        statusMessage.value = 'تم تحديث بيانات القائد بنجاح';
      } else {
        completedOperations
            .add('تم تخطي بيانات القائد - الرقم القومي غير موجود');
      }
    } catch (e) {
      throw Exception('فشل تحديث بيانات القائد: $e');
    }
  }

  Future<void> _updateOfficersData(
      List<dynamic> officers, Map<String, dynamic> userInfo) async {
    try {
      if (officers.isEmpty) {
        completedOperations.add('تم تخطي بيانات الضباط - القائمة فارغة');
        return;
      }

      // First clear existing officers
      await _db.deleteData("DELETE FROM officers");

      int insertedCount = 0;
      // Insert new officers
      for (var officer in officers) {
        if (officer != null) {
          final officerMap = Map<String, dynamic>.from(officer);
          final rankName =
              await OfficerRankResolver.resolve(_db, officerMap);
          if (officer['NID'] != userInfo['NID']) {
            final safeRank =
                rankName.replaceAll("'", "''");
            final safeBranchName =
                (officer['BRANCH_NAME'] ?? '').toString().replaceAll("'", "''");
            final safeOffName =
                (officer['OFF_NAME'] ?? '').toString().replaceAll("'", "''");
            final isSub = RealApiMapper.parseIsSubFlag(
                officer['IS_SUB'] ?? officer['is_sub']);
            await _db.insertData(
                "INSERT INTO officers (branch_code,branch_name,rank_name,officer_name, officer_nid, is_comm, is_sub) "
                "VALUES (${officer['BRANCH_NO']}, '$safeBranchName','$safeRank','$safeOffName','${officer['NID']}','${officer['IS_COMM'] == 'false' ? 0 : 1}', $isSub )");
            insertedCount++;
          }
        }
      }
      completedOperations.add('تم تحديث بيانات الضباط ($insertedCount ضابط)');
      statusMessage.value = 'تم تحديث بيانات الضباط بنجاح';
    } catch (e) {
      throw Exception('فشل تحديث بيانات الضباط: $e');
    }
  }

  Future<void> _updateBranchesData(List<dynamic> branches) async {
    try {
      if (branches.isEmpty) {
        completedOperations.add('تم تخطي بيانات الأفرع - القائمة فارغة');
        return;
      }

      // First clear existing branches
      await _db.deleteData("DELETE FROM branches");

      int insertedCount = 0;
      // Insert new branches
      for (var branch in branches) {
        if (branch != null &&
            branch['BRANCH_NO'] != null &&
            branch['BRANCH_NAME'] != null &&
            branch["CIV_ID_CARD_NO"] != null &&
            branch["IS_MAIN_BRANCH"] != null) {
          final isSub =
              RealApiMapper.parseIsSubFlag(branch['IS_SUB'] ?? branch['is_sub']);
          await _db.insertData(
              "INSERT INTO branches (branch_code, branch_head_nid, branch_name, is_main_branch, is_sub) "
              "VALUES ('${branch['BRANCH_NO']}', '${branch['CIV_ID_CARD_NO']}', '${branch['BRANCH_NAME']}', '${branch['IS_MAIN_BRANCH']}', $isSub)");
          insertedCount++;
        }
      }
      completedOperations.add('تم تحديث بيانات الأفرع ($insertedCount فرع)');
      statusMessage.value = 'تم تحديث بيانات الأفرع بنجاح';
    } catch (e) {
      throw Exception('فشل تحديث بيانات الأفرع: $e');
    }
  }

  Future<void> _updateUnitData(Map<String, dynamic> jsonData) async {
    try {
      if (jsonData['HIA_UNIT_CODE'] != null &&
          jsonData['BRANCH_NAME'] != null) {
        await _db.insertData(
            "INSERT OR REPLACE INTO units (unit_code, unit_name) "
            "VALUES ('${jsonData['HIA_UNIT_CODE']}','${jsonData['BRANCH_NAME']}')");
        completedOperations.add('تم تحديث بيانات الوحدة');
        statusMessage.value = 'تم تحديث بيانات الوحدة بنجاح';
      } else {
        completedOperations.add('تم تخطي بيانات الوحدة - بيانات ناقصة');
      }
    } catch (e) {
      throw Exception('فشل تحديث بيانات الوحدة: $e');
    }
  }

  Future<void> _updateTopLevelsData(
      List<dynamic> topLevels, Map<String, dynamic> userInfo) async {
    try {
      await _db.deleteData("DELETE FROM top_levels");

      if (topLevels.isNotEmpty) {
        for (var topLevel in topLevels) {
          await _db.insertData(
              "INSERT OR REPLACE INTO top_levels (user_id,civ_id_card_no, off_name) "
              "VALUES ('${userInfo['NID']}','${topLevel['CIV_ID_CARD_NO']}','${topLevel['OFF_NAME']}')");
        }
        var topLevelsData = await _db.readData("SELECT * FROM top_levels");
        completedOperations.add('تم تحديث بيانات المستوى الأعلى');
        statusMessage.value = 'تم تحديث بيانات المستوى الأعلى بنجاح';
      } else {
        completedOperations.add('تم تخطي بيانات المستوى الأعلى - بيانات ناقصة');
      }
    } catch (e) {
      throw Exception('فشل تحديث بيانات المستوى الأعلى: $e');
    }
  }
}
