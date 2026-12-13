// This file contains SQLite models and CRUD services for the 'documents' table only.

import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/database/db_handler.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/model/document_model.dart';
import 'package:newmsdcarcheive/model/exported_logs_model.dart';
import 'package:newmsdcarcheive/model/imported_logs_model.dart';
import 'package:newmsdcarcheive/core/utils/sader_timeline_utils.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:archive/archive.dart';
import 'package:archive/archive_io.dart';

class ImportExportControllerSader extends GetxController {
  final SqlDb _db = SqlDb();
  final RxBool isLoading = false.obs;
  final RxBool isSuccess = false.obs;
  final RxString statusMessage = ''.obs;
  final RxBool isImported = false.obs;
  final RxBool isExported = false.obs;
  final RxList<DocumentModel> importedData = <DocumentModel>[].obs;
  final RxList<DocumentModel> exportedData = <DocumentModel>[].obs;
  final RxList<ImportedLogsModel> importedLogs = <ImportedLogsModel>[].obs;
  final RxList<ExportedLogsModel> exportedLogs = <ExportedLogsModel>[].obs;
  final RxDouble fileSize = 0.0.obs; // Total size in KB
  final RxDouble downloadProgress = 0.0.obs; // Progress from 0.0 to 1.0
  final RxInt extractedFilesCount = 0.obs; // Number of files extracted
  final RxInt totalFilesCount = 0.obs; // Total number of files to extract
  MyServices myServices = Get.find<MyServices>();

  Future<void> printData() async {
    var docsFiles = await _db.readData("SELECT * FROM documentFiles");
    var docs = await _db.readData("SELECT * FROM documents");
    for (var doc in docs) {
      var files = docsFiles
          .where((file) => file['document_id'] == doc['document_id'])
          .toList();
      for (var file in files) {
        }
    }
  }

  Future<void> exportData() async {
    try {
      isLoading.value = true;
      statusMessage.value = 'جاري تجهيز التصدير...';

      // Step 1: Export JSON data first and get the actual file path
      String? jsonFilePath = await exportJsonData();

      // Check if JSON export failed
      if (jsonFilePath == null) {
        statusMessage.value = 'فشل في تصدير بيانات JSON';
        showStatusSnackbar('خطأ', 'فشل في تصدير بيانات JSON', isSuccess: false);
        isLoading.value = false;
        return;
      }

      statusMessage.value = 'جاري جمع ملفات PDF...';
      var unconfirmedFiles = [];
      var pdfFiles = await _db.readData(
          "SELECT * FROM documentFilesSader WHERE file_type = '2' AND file_extention = 'pdf'");
      var docsFiles = await _db
          .readData("SELECT * FROM documentsSader WHERE is_confirmed = 1");
      for (var doc in docsFiles) {
        var files = await _db.readData(
            "SELECT * FROM documentFilesSader WHERE document_id = '${doc['document_id']}' AND file_type = '0'");
        for (var file in files) {
          // Only add original file if there's NO edited PDF for this document
          if (!pdfFiles
              .any((pdf) => pdf['document_id'] == file['document_id'])) {
            unconfirmedFiles.add(file);
          }
        }
      }
      if (pdfFiles.isEmpty) {
        statusMessage.value = 'لا توجد ملفات PDF للتصدير';
        showStatusSnackbar('تنبيه', 'لا توجد ملفات PDF للتصدير',
            isSuccess: false);
        isLoading.value = false;
        return;
      }

      // Step 3: Create archive using archive package
      statusMessage.value = 'جاري إنشاء الأرشيف...';

      // Create a new archive
      final archive = Archive();

      // Add JSON file to archive using the actual path from exportJsonData
      if (await File(jsonFilePath).exists()) {
        final jsonFile = await File(jsonFilePath).readAsBytes();
        final jsonArchiveFile = ArchiveFile(
          'updated_documents_sader.json',
          jsonFile.length,
          jsonFile,
        );
        archive.addFile(jsonArchiveFile);
        } else {
        // Try to find the JSON file using the same logic as exportJsonData
        String? foundJsonPath = await _findJsonFile();
        if (foundJsonPath != null && await File(foundJsonPath).exists()) {
          final jsonFile = await File(foundJsonPath).readAsBytes();
          final jsonArchiveFile = ArchiveFile(
            'updated_documents_sader.json',
            jsonFile.length,
            jsonFile,
          );
          archive.addFile(jsonArchiveFile);
          } else {
          }
      }

      // Add PDF files to archive
      int addedFiles = 0;
      for (var pdfFile in pdfFiles) {
        try {
          final filePath = pdfFile['file_path'] as String;
          final fileName = pdfFile['file_name'] as String;

          final file = File(filePath);
          if (await file.exists()) {
            final fileBytes = await file.readAsBytes();
            final archiveFile = ArchiveFile(
              'pdfs/$fileName',
              fileBytes.length,
              fileBytes,
            );
            archive.addFile(archiveFile);
            addedFiles++;
            } else {
            }
        } catch (e) {
          }
      }
      for (var pdfFile in unconfirmedFiles) {
        try {
          final filePath = pdfFile['file_path'] as String;
          final fileName = pdfFile['file_name'] as String;

          final file = File(filePath);
          if (await file.exists()) {
            final fileBytes = await file.readAsBytes();
            final archiveFile = ArchiveFile(
              'pdfs/$fileName',
              fileBytes.length,
              fileBytes,
            );
            archive.addFile(archiveFile);
            addedFiles++;
            } else {
            }
        } catch (e) {
          }
      }

      if (addedFiles == 0) {
        statusMessage.value = 'لا يمكن العثور على ملفات PDF';
        showStatusSnackbar('خطأ', 'لا يمكن العثور على ملفات PDF للتصدير',
            isSuccess: false);
        isLoading.value = false;
        return;
      }

      // Step 4: Save archive to downloads directory
      statusMessage.value = 'جاري حفظ الأرشيف...';

      final downloadsDirectory = await _getDownloadsDirectory();
      if (downloadsDirectory == null) {
        throw Exception('Could not access Downloads directory');
      }

      // Create timestamp for unique filename
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final archiveFileName = 'updated_documents_sader_$timestamp.zip';
      final archivePath = p.join(downloadsDirectory.path, archiveFileName);

      // Encode and save the archive
      final zipData = ZipEncoder().encode(archive);

      final archiveFile = File(archivePath);
      await archiveFile.writeAsBytes(zipData);

      // Step 5: Update status and show success message
      statusMessage.value = 'تم التصدير بنجاح';
      isLoading.value = false;

      final successMessage = '''
                            تم تصدير البيانات بنجاح!
                            الملفات المصدّرة:
                            • ملف JSON: updated_documents_sader.json
                            • ملفات PDF: $addedFiles ملف
                            تم حفظ الأرشيف في:
                            $archivePath
                            ''';
      var docs = await _db.readData(
          "SELECT id FROM documentsSader WHERE is_confirmed = 2 OR is_confirmed = 1");
      int count = docs.length;

      await _db.insertData('''
    INSERT INTO exportLogsSader(
      export_date,
      exported_data_count
    ) VALUES (
      datetime('now'),
      $count
    )
  ''');
      showStatusSnackbar('تم التصدير بنجاح', successMessage, isSuccess: true);
    } catch (e) {
      isLoading.value = false;
      showStatusSnackbar('خطأ', 'حدث خطأ أثناء التصدير: $e', isSuccess: false);
    }
  }

  Future<String?> exportJsonData() async {
    try {
      isLoading.value = true;
      statusMessage.value = 'جاري تصدير البيانات...';

      var userInfo = await _db.readData("SELECT * FROM users WHERE role = 3");

      // Check if userInfo is empty
      if (userInfo.isEmpty) {
        // Try to get any user from the database as fallback
        var allUsers =
            await _db.readData("SELECT nid, username, role FROM users");
        if (allUsers.isNotEmpty) {
          userInfo = [allUsers.first];
        } else {
          statusMessage.value = 'لم يتم العثور على بيانات المستخدم';
          isSuccess.value = false;
          isExported.value = false;
          return null;
        }
      }

      var docsConfirmed = await _db.readData(
          "SELECT * FROM documentsSader WHERE is_confirmed = 2 OR is_confirmed = 1");

      if (docsConfirmed.isEmpty) {
        statusMessage.value = 'لا توجد بيانات لتصديرها';
        isSuccess.value = false;
        isExported.value = false;
        return null;
      }

      // Get all the required data for the export format
      List<Map<String, dynamic>> docsWithConfirmed = [];

      for (var doc in docsConfirmed) {
        docsWithConfirmed.add({
          'DOC_ID': doc['document_id'],
          'DATE': DateTime.now().toString(),
          'TIME': DateTime.now().toString(),
          'IS_CONFIRMED': doc['is_confirmed'],
          'TOP_LEVEL': doc['top_level'],
        });
      }

      // Create the complete export data structure
      var data = <String, dynamic>{
        'USER_NID': userInfo[0]["nid"] ?? userInfo[0]["username"] ?? "unknown",
        'DOCS': docsWithConfirmed,
      };

      var jsonString = json.encode(data);

      // Try to save to public Downloads directory first
      Directory? directory;
      String filePath;

      try {
        // For Android, use the public Downloads directory
        if (Platform.isAndroid) {
          directory = Directory('/storage/emulated/0/Download');
          if (!directory.existsSync()) {
            // Fallback to external storage if Downloads doesn't exist
            directory = await getExternalStorageDirectory();
            directory = Directory('${directory!.path}/Download');
            if (!directory.existsSync()) {
              directory.createSync(recursive: true);
            }
          }
        } else {
          // For other platforms, use the standard downloads directory
          directory = await getDownloadsDirectory();
          directory ??= await getExternalStorageDirectory();
        }

        filePath = '${directory!.path}/updated_documents_sader.json';
      } catch (e) {
        // Final fallback to external storage directory
        directory = await getExternalStorageDirectory();
        filePath = '${directory!.path}/updated_documents_sader.json';
      }

      var file = File(filePath);
      await file.writeAsString(jsonString);
      var time = DateTime.now().toLocal().add(const Duration(hours: 3));

      await _db.insertData('''
        UPDATE documentsSader SET exported_date = '$time'
        WHERE is_confirmed = 2 OR is_confirmed = 1
      ''');

      // Refresh badge counts after successful export
      try {
        final mainPageController = Get.find<MainPageController>();
        await mainPageController.refreshBadgeCounts();
        } catch (e) {
        }

      isSuccess.value = true;
      isExported.value = true;
      statusMessage.value =
          'تم تصدير البيانات بنجاح في مجلد التحميلات: ${file.path}';

      return filePath; // Return the actual file path
    } catch (e) {
      isSuccess.value = false;
      statusMessage.value = 'حدث خطأ أثناء تصدير البيانات: $e';
      return null;
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> loadImportedAndExportedData() async {
    try {
      isLoading.value = true;
      var importedlogs = await _db.readData("SELECT * FROM importLogsSader");
      importedLogs.clear();
      importedLogs.addAll(importedlogs
          .map((e) => ImportedLogsModel.fromMap(Map<String, dynamic>.from(e))));
      var exportedlogs = await _db.readData("SELECT * FROM exportLogsSader");
      exportedLogs.clear();
      exportedLogs.addAll(exportedlogs
          .map((e) => ExportedLogsModel.fromMap(Map<String, dynamic>.from(e))));
      isSuccess.value = true;
      } catch (e) {
      isSuccess.value = false;
      } finally {
      isLoading.value = false;
    }
  }

  Future<void> processAllDocumentFolders() async {
    try {
      String? parentFolderPath = await FilePicker.platform.getDirectoryPath(
        initialDirectory: Directory.current.path,
      );

      if (parentFolderPath == null) {
        return;
      }

      final parentDir = Directory(parentFolderPath);
      if (!parentDir.existsSync()) {
        return;
      }

      final subFolders = parentDir.listSync().whereType<Directory>();

      for (var folder in subFolders) {
        final documentId = p.basename(folder.path);
        int fileCount = 0;

        // ➤ 1. Process files directly in the document folder
        final filesInRoot = folder.listSync().whereType<File>();
        for (var file in filesInRoot) {
          final ext =
              p.extension(file.path).replaceFirst('.', '').toLowerCase();
          await _db.insertData('''
          INSERT OR IGNORE INTO documentFilesSader (
            document_id, file_path, file_type, file_extention, file_name
          ) VALUES (
            '$documentId', '${file.path}', '0', '$ext', '${p.basename(file.path)}'
          )
        ''');
          fileCount++;
        }

        // ➤ 2. If there's an 'attachment' subfolder, process its files too
        final attachmentFolder = Directory('${folder.path}/attachment');
        if (attachmentFolder.existsSync()) {
          final attachmentFiles = attachmentFolder.listSync().whereType<File>();
          for (var file in attachmentFiles) {
            final ext =
                p.extension(file.path).replaceFirst('.', '').toLowerCase();
            await _db.insertData('''
            INSERT OR IGNORE INTO documentFilesSader (
              document_id, file_path, file_type, file_extention, file_name
            ) VALUES (
              '$documentId', '${file.path}', '1', '$ext', '${p.basename(file.path)}'
            )
          ''');
            fileCount++;
          }
        }

        }

      } catch (e) {
      }
  }

  Future<void> pickAndExtractZipFile() async {
    try {
      isLoading.value = true;
      statusMessage.value = 'جاري اختيار ملف الضغط...';
      downloadProgress.value = 0.0;
      extractedFilesCount.value = 0;
      totalFilesCount.value = 0;

      // Add initial delay to show the first status - use microtask to avoid blocking UI
      await Future.microtask(
          () => Future.delayed(const Duration(milliseconds: 500)));

      // Pick a ZIP file
      FilePickerResult? result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['zip'],
        dialogTitle: 'اختر ملف ZIP للاستخراج',
      );

      if (result == null || result.files.single.path == null) {
        statusMessage.value = 'لم يتم اختيار أي ملف';
        isLoading.value = false;
        return;
      }

      File zipFile = File(result.files.single.path!);
      if (!zipFile.existsSync()) {
        statusMessage.value = 'الملف المحدد غير موجود';
        isLoading.value = false;
        return;
      }

      // Get file size in KB
      // int fileSizeBytes = await zipFile.length();
      int fileSizeBytes = 10000000000000;
      fileSize.value = fileSizeBytes / 1024; // Convert to KB

      statusMessage.value = 'جاري تحديد مجلد الاستخراج...';
      downloadProgress.value = 0.1; // Show 10% progress for file selection
      await Future.microtask(
          () => Future.delayed(const Duration(milliseconds: 300)));

      // Get accessible directory (Downloads or External Storage)
      Directory? targetDir;
      String extractPath;

      try {
        if (Platform.isAndroid) {
          // Try to use the public Downloads directory first
          targetDir = Directory('/storage/emulated/0/Documents');
          if (!targetDir.existsSync()) {
            // Fallback to external storage Downloads
            Directory? extStorage = await getExternalStorageDirectory();
            if (extStorage != null) {
              targetDir = Directory('${extStorage.path}/Download');
              if (!targetDir.existsSync()) {
                targetDir.createSync(recursive: true);
              }
            }
          }
        } else if (Platform.isIOS) {
          // For iOS, use Documents directory as it's accessible through Files app
          targetDir = await getApplicationDocumentsDirectory();
        } else {
          // For desktop platforms, use Documents directory
          targetDir = await getApplicationDocumentsDirectory();
        }

        extractPath = p.join(targetDir.path);
      } catch (e) {
        // Final fallback to external storage directory
        targetDir = await getExternalStorageDirectory();
        extractPath = p.join(targetDir?.path ?? '/tmp');
      }

      Directory extractDir = Directory(extractPath);
      if (!extractDir.existsSync()) {
        extractDir.createSync(recursive: true);
      }
      statusMessage.value = 'جاري استخراج ملف الضغط...';
      downloadProgress.value = 0.2; // Show 20% progress for directory setup
      await Future.microtask(
          () => Future.delayed(const Duration(milliseconds: 300)));

      // Read and decode the ZIP file
      List<int> zipBytes = await zipFile.readAsBytes();
      Archive archive = ZipDecoder().decodeBytes(zipBytes);

      int extractedCount = 0;
      int totalFiles = archive.files.where((file) => file.isFile).length;
      totalFilesCount.value = totalFiles;

      // First, extract all files
      for (ArchiveFile file in archive.files) {
        if (file.isFile) {
          // Normalize the file name to handle backslashes in ZIP file names
          String normalizedFileName = file.name.replaceAll('\\', '/');
          String filePath = p.join(extractDir.path, normalizedFileName);

          // Ensure the directory exists
          Directory fileDir = Directory(p.dirname(filePath));
          if (!fileDir.existsSync()) {
            fileDir.createSync(recursive: true);
          }

          // Write the file
          File extractedFile = File(filePath);
          await extractedFile.writeAsBytes(file.content as List<int>);

          extractedCount++;
          extractedFilesCount.value = extractedCount;

          // Update progress based on the number of files extracted
          downloadProgress.value = extractedCount / totalFiles;

          // Update progress message
          statusMessage.value =
              'جاري الاستخراج... ($extractedCount/$totalFiles)';

          // Add a small delay to make progress visible to user
          await Future.delayed(const Duration(milliseconds: 100));

          // Check if the extracted file is also a ZIP file and extract it
          if (p.extension(filePath).toLowerCase() == '.zip') {
            try {
              statusMessage.value =
                  'استخراج ملف ZIP متداخل: ${p.basename(filePath)}';
              await _extractNestedZip(extractedFile, p.dirname(filePath));
            } catch (e) {
              }
          }
        }
      }

      // Then, process JSON files after all files are extracted
      bool jsonProcessedSuccessfully = false;
      for (ArchiveFile file in archive.files) {
        if (file.isFile && file.name.endsWith('.json')) {
          try {
            statusMessage.value = 'جاري معالجة ملف البيانات...';
            // Normalize the file name to handle backslashes in ZIP file names
            String normalizedFileName = file.name.replaceAll('\\', '/');
            jsonProcessedSuccessfully = await _pickAndProcessJsonFile(
                p.join(extractDir.path, normalizedFileName));
            statusMessage.value = 'تم معالجة ملف البيانات بنجاح';
            await Future.delayed(
                const Duration(milliseconds: 500)); // Show success message
          } catch (e) {
            statusMessage.value = 'خطأ في معالجة ملف البيانات';
            showStatusSnackbar('خطأ', 'فشل في معالجة ملف JSON: $e',
                isSuccess: false);
          }
        }
      }

      // Count how many nested ZIP files were found
      int nestedZipCount = archive.files
          .where((file) =>
              file.isFile && p.extension(file.name).toLowerCase() == '.zip')
          .length;

      isSuccess.value = true;
      String successMessage =
          'تم استخراج $extractedCount ملف بنجاح إلى: $extractPath';
      if (nestedZipCount > 0) {
        successMessage += '\nوتم استخراج $nestedZipCount ملف ZIP إضافي';
      }
      statusMessage.value = successMessage;

      // Show detailed information about file location
      String accessInfo = "";
      if (Platform.isAndroid) {
        if (extractPath.contains('/storage/emulated/0/Download')) {
          accessInfo = "يمكنك العثور على الملفات في مجلد التحميلات على جهازك";
        } else {
          accessInfo =
              "يمكنك العثور على الملفات في مدير الملفات تحت مجلد التطبيق";
        }
      } else {
        accessInfo = "يمكنك العثور على الملفات في مجلد المستندات";
      }
      if (jsonProcessedSuccessfully) {
        showStatusSnackbar(
          'نجح الاستخراج',
          nestedZipCount > 0
              ? 'تم استخراج $extractedCount ملف بنجاح و $nestedZipCount ملف ZIP إضافي\n$accessInfo'
              : 'تم استخراج $extractedCount ملف بنجاح\n$accessInfo',
          isSuccess: true,
        );
      }

      // Set progress to 100% when completed successfully
      downloadProgress.value = 1.0;

      // Set success flag to trigger dialog closure
      isSuccess.value = true;
    } catch (e) {
      isSuccess.value = false;
      statusMessage.value = 'حدث خطأ أثناء استخراج ملف الضغط: $e';
      showStatusSnackbar(
        'خطأ في الاستخراج',
        'حدث خطأ أثناء استخراج ملف الضغط',
        isSuccess: false,
      );
    } finally {
      // We don't reset isLoading here to keep the progress visible
      // The dialog will close if isSuccess is true
    }
  }

  Future<void> _extractNestedZip(File zipFile, String parentDir) async {
    try {
      // Create a subfolder for the nested ZIP with the same name (without extension)
      String nestedExtractPath = p.join(parentDir);

      // Fix the path separator issue by using proper path joining
      String zipPathWithoutExtension = zipFile.path.replaceAll('.zip', '');
      String normalizedPath = p.join(p.dirname(zipPathWithoutExtension),
          p.basename(zipPathWithoutExtension));
      myServices.sharedPreferences
          .setString('extracted_zip_path_sader', "$normalizedPath/");

      Directory nestedExtractDir = Directory(nestedExtractPath);
      if (!nestedExtractDir.existsSync()) {
        nestedExtractDir.createSync(recursive: true);
      }

      // Read and decode the nested ZIP file
      List<int> zipBytes = await zipFile.readAsBytes();
      Archive nestedArchive = ZipDecoder().decodeBytes(zipBytes);

      // Update total files count to include nested files
      int nestedFileCount =
          nestedArchive.files.where((file) => file.isFile).length;
      totalFilesCount.value = nestedFileCount; // Extract nested files

      for (ArchiveFile file in nestedArchive.files) {
        if (file.isFile) {
          // Normalize the file name to handle backslashes in ZIP file names
          String normalizedFileName = file.name.replaceAll('\\', '/');
          String nestedFilePath =
              p.join(nestedExtractDir.path, normalizedFileName);

          // Ensure directory exists
          Directory nestedFileDir = Directory(p.dirname(nestedFilePath));
          if (!nestedFileDir.existsSync()) {
            nestedFileDir.createSync(recursive: true);
          }

          // Write the nested file
          File nestedExtractedFile = File(nestedFilePath);
          await nestedExtractedFile.writeAsBytes(file.content as List<int>);

          extractedFilesCount.value++;

          // Update progress
          downloadProgress.value =
              extractedFilesCount.value / totalFilesCount.value;
          statusMessage.value =
              'جاري استخراج الملف المتداخل... (${extractedFilesCount.value}/${totalFilesCount.value})';

          // Add a small delay to make progress visible to user
          await Future.delayed(const Duration(milliseconds: 100));
        }
      }

      // Optionally remove the original ZIP file after extraction
      zipFile.deleteSync();

      } catch (e) {
      }
  }

  Future<bool> _pickAndProcessJsonFile(String parentDir) async {
    try {
      // Don't interfere with the main extraction process state
      // isLoading and isSuccess are managed by the main extraction method

      File file = File(parentDir);
      String jsonString = await file.readAsString();

      // Validate JSON structure before processing
      Map<String, dynamic> jsonData;
      try {
        jsonData = json.decode(jsonString);
      } catch (e) {
        statusMessage.value = 'خطأ في قراءة ملف JSON';
        isSuccess.value = false;
        isLoading.value = false;
        showStatusSnackbar('خطأ', 'ملف JSON غير صالح أو تالف',
            isSuccess: false);
        return false;
      }

      if (jsonData.isEmpty ||
          jsonData['DOCS'] == null ||
          jsonData['UNITS'] == null ||
          jsonData['timeline'] == null) {
        statusMessage.value = 'الملف فارغ أو غير صالح';
        isSuccess.value = false;
        isLoading.value = false;
        showStatusSnackbar(
            'خطأ', 'ملف JSON غير صالح أو لا يحتوي على البيانات المطلوبة',
            isSuccess: false);
        return false;
      }

      // If all validations pass, proceed with processing
      else {
        statusMessage.value = 'جاري استيراد البيانات...';
        var documentCount =
            await _db.readData("SELECT COUNT(*) as count FROM documentsSader");
        var dateNow = DateTime.now();
        if (documentCount.first['count'] == 0) {
          await _db.insertData(
              "INSERT INTO importLogsSader (import_date, imported_data_count,imported_from, imported_to) VALUES ('$dateNow', ${jsonData['DOCS'].length}, 1, ${jsonData['DOCS'].length})");
        } else {
          var lastImportedTo = await _db.readData(
              "SELECT imported_to FROM importLogsSader ORDER BY imported_to DESC LIMIT 1");
          int lastImportedToValue =
              int.parse(lastImportedTo.first['imported_to']);
          await _db.insertData(
              "INSERT INTO importLogsSader (import_date, imported_data_count, imported_from, imported_to) VALUES ('$dateNow', ${jsonData['DOCS'].length}, ${lastImportedToValue + 1}, ${lastImportedToValue + 1 + jsonData['DOCS'].length})");
        }

        if (jsonData["SUBS"] != null) {
          for (var doc in jsonData['SUBS']) {
            await _db.insertData(
                "INSERT OR IGNORE INTO subjects (subject_code, subject_name) VALUES ('${doc['ARC_FILE_CODE'].floor()}', '${doc['ARC_FILE_NAME']}')");
          }
        }

        for (var dep in jsonData['UNITS']) {
          await _db.insertData(
              "INSERT OR IGNORE INTO unitsSader (unit_code, unit_name) VALUES ('${dep['BRANCH_NO']}','${dep['BRANCH_NAME']}')");
        }

        for (var doc in jsonData['RELATEDDOCS']) {
          await _db.insertData(
              "INSERT OR IGNORE INTO relatedDocumentsSader (document_id, document_number, document_title, parent_document_id, parent_document_number, document_date) VALUES ('${doc['DOC_ID']}', '${doc['DOCNUM']}', '${doc['DOC_TITLE']}', '${doc['PARENT_DOC_ID']}', '${doc['PARENTDOCNUM']}', '${doc['DOC_DATE']}')");
        }
        for (var doc in SaderTimelineUtils.activeEntries(jsonData['timeline'])) {
          final docId = doc['DOC_ID']?.toString() ?? '';
          if (docId.isEmpty) continue;

          var existingTimeline = await _db.readData(
              "SELECT * FROM timeLineSader WHERE document_id = '$docId' "
              "AND sender = '${doc['SENDER']}' AND receiver = '${doc['RECEIVER']}' "
              "AND sender_date = '${doc['SEND_DATE']}'");

          if (existingTimeline.isEmpty) {
            await _db.insertData(
                "INSERT INTO timeLineSader (document_id, sender, sender_date, sender_time, receiver, receiver_date, receiver_time) VALUES ('$docId', '${doc['SENDER']}', '${doc['SEND_DATE']}', '${doc['SEND_TIME']}', '${doc['RECEIVER']}', '${doc['RECIEVE_DATE']}', '${doc['RECIEVE_TIME']}')");
          }
        }

        for (var doc in jsonData['DOCS']) {
          var toDepNames = "";

          // Get the subject name from the subjects table
          var subject = await _db.readData(
              "SELECT subject_name FROM subjects WHERE subject_code = '${doc['ARC_FILE_CODE'].floor()}'");
          var subjectName =
              subject.isNotEmpty ? subject.first['subject_name'] : "بدون";

          // Get the from department name from the fromDepartments table
          var fromDep = await _db.readData(
              "SELECT branch_name FROM branches WHERE branch_code = '${doc['FROM_DEP_CODE']}'");
          var fromDepName =
              fromDep.isNotEmpty ? fromDep.first['branch_name'] : "بدون";

          // Get the to department name from the units table
          if (doc['TO_DEP_CODE'].contains(',')) {
            var toDepCodes = doc['TO_DEP_CODE'].split(',');
            for (var toDepCode in toDepCodes) {
              var toDep = await _db.readData(
                  "SELECT unit_name FROM unitsSader WHERE unit_code = '${toDepCode.trim()}'");

              toDepNames += toDep.isNotEmpty
                  ? toDep.first['unit_name'] + ","
                  : "غير مسجل,";
            }
          } else {
            var toDep = await _db.readData(
                "SELECT unit_name FROM unitsSader WHERE unit_code = '${doc['TO_DEP_CODE']}'");
            toDepNames +=
                toDep.isNotEmpty ? toDep.first['unit_name'] : "غير مسجل,";
          }

          // Get the security name from the security table
          var security = await _db.readData(
              "SELECT security_name FROM security WHERE security_code = '${doc['SEC_CODE'].floor()}'");
          var securityName = security.isNotEmpty
              ? security.first['security_name']
              : "غير مسجل";

          // Get the priority name from the priority table
          var priority = await _db.readData(
              "SELECT priority_name FROM priority WHERE priority_code = '${doc['PRIORITY_CODE'].floor()}'");
          var priorityName = priority.isNotEmpty
              ? priority.first['priority_name']
              : "غير مسجل";
          var sender = await _db.readData(
              "SELECT officer_name, rank_name FROM officers WHERE officer_nid = '${doc['SENDERS'].split(',')[0]}'");
          var senderName =
              sender.isNotEmpty ? sender.first['officer_name'] : "غير مسجل";
          var senderRankName =
              sender.isNotEmpty ? (sender.first['rank_name'] ?? '') : '';
          var lastSender = await _db.readData(
              "SELECT officer_name, rank_name FROM officers WHERE officer_nid = '${doc['SENDERS'].split(',').last}'");
          var lastSenderName = lastSender.isNotEmpty
              ? lastSender.first['officer_name']
              : "غير مسجل";
          var lastSenderRankName = lastSender.isNotEmpty
              ? (lastSender.first['rank_name'] ?? '')
              : '';

          var importDate = DateTime.now();
          await _db.insertData("""
              INSERT OR IGNORE INTO documentsSader (
                document_id, document_number, document_title,
                document_subject, document_date, document_time, from_dep_code,
                to_dep_code, security_code, priority_code , imported_date,
                sender, sender_rank, last_sender, last_sender_rank
              ) VALUES (
                '${doc['DOC_ID']}', '${doc['DOC_NUMBER'] ?? "غير مسجل"}', '${doc['DOC_TITLE']}',
                '$subjectName', '${doc['DOC_DATE']}', '${doc['DOC_TIME']}', '${doc['FROM_DEP_CODE']}',
                '$toDepNames',
                '$securityName', '$priorityName', '''$importDate',
                '$senderName', '$senderRankName', '$lastSenderName', '$lastSenderRankName'
              )
              """);
        }

        // Don't interfere with the main extraction process state
        // isLoading and isSuccess are managed by the main extraction method
        isImported.value = true;
        // Print the documents table for debugging
      }
      return true;
    } catch (e) {
      // Don't interfere with the main extraction process state
      return false;
    } finally {
      await loadImportedAndExportedData();
      // Don't reset isLoading here as it's managed by the main extraction method
    }
  }

  // Helper method to format file size into a human-readable format
  String getFormattedFileSize() {
    if (fileSize.value < 1024) {
      return '${fileSize.value.toStringAsFixed(2)} KB';
    } else if (fileSize.value < 1024 * 1024) {
      return '${(fileSize.value / 1024).toStringAsFixed(2)} MB';
    } else {
      return '${(fileSize.value / (1024 * 1024)).toStringAsFixed(2)} GB';
    }
  }

  // Helper method to get a concise status message for the progress bar
  String getConciseStatusMessage() {
    final fullMessage = statusMessage.value;

    // If extracting nested ZIP files, show a shorter message
    if (fullMessage.contains('استخراج ملف ZIP متداخل')) {
      return 'استخراج ZIP متداخل...';
    }

    // If extracting, show a shorter message
    if (fullMessage.contains('جاري الاستخراج')) {
      return 'جاري الاستخراج...';
    }

    // For other messages, limit length
    if (fullMessage.length > 30) {
      return '${fullMessage.substring(0, 27)}...';
    }

    return fullMessage;
  }

  // Helper method to get the JSON file path
  Future<String> _getJsonFilePath() async {
    final downloadsDirectory = await _getDownloadsDirectory();
    if (downloadsDirectory == null) {
      throw Exception('Could not access Downloads directory');
    }
    return p.join(downloadsDirectory.path, 'updated_documents_sader.json');
  }

  // Helper method to get downloads directory
  Future<Directory?> _getDownloadsDirectory() async {
    try {
      if (Platform.isAndroid) {
        final directory = Directory('/storage/emulated/0/Download');
        if (await directory.exists()) {
          return directory;
        }
        return await getExternalStorageDirectory();
      } else {
        return await getDownloadsDirectory();
      }
    } catch (e) {
      return await getExternalStorageDirectory();
    }
  }

  // Helper method to find JSON file using the same logic as exportJsonData
  Future<String?> _findJsonFile() async {
    try {
      Directory? directory;
      String filePath;

      // For Android, use the public Downloads directory
      if (Platform.isAndroid) {
        directory = Directory('/storage/emulated/0/Download');
        if (!directory.existsSync()) {
          // Fallback to external storage if Downloads doesn't exist
          directory = await getExternalStorageDirectory();
          directory = Directory('${directory!.path}/Download');
          if (!directory.existsSync()) {
            directory.createSync(recursive: true);
          }
        }
      } else {
        // For other platforms, use the standard downloads directory
        directory = await getDownloadsDirectory();
        directory ??= await getExternalStorageDirectory();
      }

      filePath = '${directory!.path}/updated_documents_sader.json';

      if (await File(filePath).exists()) {
        return filePath;
      }

      // Try alternative locations
      final alternativePaths = [
        '${directory.path}/updated_documents_sader.json',
        '${(await getExternalStorageDirectory())?.path}/updated_documents_sader.json',
      ];

      for (String path in alternativePaths) {
        if (await File(path).exists()) {
          return path;
        }
      }

      return null;
    } catch (e) {
      return null;
    }
  }
}
