import 'dart:io';
import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/api/app_mode.dart';
import 'package:newmsdcarcheive/core/api/i_api_service.dart';
import 'package:newmsdcarcheive/core/database/db_handler.dart';
import 'package:newmsdcarcheive/core/database/sader_inbox_scope.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/core/services/connection_service.dart';
import 'package:newmsdcarcheive/core/services/document_file_service.dart';
import 'package:newmsdcarcheive/core/sync/document_download_queue.dart';
import 'package:newmsdcarcheive/core/sync/document_sync_orchestrator.dart';
import 'package:newmsdcarcheive/core/sync/file_download_status.dart';
import 'package:newmsdcarcheive/core/sync/sync_response_logger.dart';
import 'package:newmsdcarcheive/core/sync/sync_sader_after_edit.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/model/document_model._sader.dart';
import 'package:path/path.dart' as p;

class DocumentDetailsControllerSader extends GetxController {
  DocumentDetailsControllerSader();
  final MyServices _myServices = Get.find<MyServices>();
  final SqlDb _db = SqlDb();
  SaderInboxScope _scope = SaderInboxScope.recent;

  bool get isReadOnly => _scope.isReadOnly;
  String get filesTable => _scope.filesTable;
  String get _relatedTable => _scope.relatedTable;
  String get timelineTable => _scope.timelineTable;
  String get _storagePrefKey => _scope.storagePrefKey;
  DocumentInboxKind get _inboxKind => _scope.inboxKind;
  SaderInboxSource get inboxSource => _scope.source;
  String get inboxScopeLabel => _scope.syncContextLabel;

  void setInboxScope(SaderInboxScope scope) {
    _scope = scope;
  }

  final RxList<DocumentModelSader> documents = <DocumentModelSader>[].obs;
  final RxList distributed = [].obs;
  final RxBool isLoading = false.obs;
  final RxBool isPdfLoading = false.obs;
  RxList mainDocument = [].obs;
  RxList relatedDocuments = [].obs;
  RxList relatedAttachments = [].obs;
  final RxList moaydatFiles = [].obs;
  final RxInt moaydatCount = 0.obs;
  final RxInt relatedCount = 0.obs;
  final RxBool isMoaydatLoading = false.obs;
  final RxString searchQuery = ''.obs;
  File pdffi = File('');
  final RxList<Map<String, dynamic>> relatedDocument =
      <Map<String, dynamic>>[].obs;

  final RxInt currentDocumentIndex = 0.obs;

  void setDocumentList(
      List<DocumentModelSader> docs, DocumentModelSader currentDoc) {
    documents.value = docs;
    int index = docs.indexWhere((d) => d.id == currentDoc.id);
    currentDocumentIndex.value = index;
  }

  // Method to update document confirmation status and trigger UI rebuild
  void updateDocumentConfirmationStatus(
      int documentIndex, int confirmationStatus,
      {String? topLevel}) {
    if (documentIndex >= 0 && documentIndex < documents.length) {
      final currentDoc = documents[documentIndex];
      final updatedDoc = DocumentModelSader(
        id: currentDoc.id,
        documentId: currentDoc.documentId,
        documentNumber: currentDoc.documentNumber,
        documentTitle: currentDoc.documentTitle,
        documentSubject: currentDoc.documentSubject,
        documentDate: currentDoc.documentDate,
        documentTime: currentDoc.documentTime,
        fromDep: currentDoc.fromDep,
        toDep: currentDoc.toDep,
        security: currentDoc.security,
        priority: currentDoc.priority,
        isChanged: currentDoc.isChanged,
        exportedDate: currentDoc.exportedDate,
        importedDate: currentDoc.importedDate,
        lastModified: currentDoc.lastModified,
        isConfirmed: confirmationStatus,
        sender: currentDoc.sender,
        senderRank: currentDoc.senderRank,
        topLevel: topLevel ?? currentDoc.topLevel,
        lastSender: currentDoc.lastSender,
        lastSenderRank: currentDoc.lastSenderRank,
      );

      // Update the document in the list and trigger rebuild
      documents[documentIndex] = updatedDoc;
      documents.refresh(); // Force refresh of the observable list
    }
  }

  DocumentModelSader? goToNextDocument({required int currentId}) {
    final index = documents.indexWhere((doc) => doc.id == currentId);
    if (index != -1 && index < documents.length - 1) {
      return documents[index + 1];
    }
    return null;
  }

  DocumentModelSader? goToPreviousDocument({required int currentId}) {
    final index = documents.indexWhere((doc) => doc.id == currentId);

    if (index > 0) {
      return documents[index - 1];
    }
    return null;
  }

  /// بعد التصديق / عودة للمختص — شيل من قائمة تصفح الجلسة.
  void removeFromCurrentNavigationList(String documentId) {
    if (documentId.isEmpty || documents.isEmpty) return;
    final removedIndex =
        documents.indexWhere((d) => d.documentId == documentId);
    if (removedIndex < 0) return;
    documents.removeAt(removedIndex);
    if (documents.isEmpty) {
      currentDocumentIndex.value = 0;
      return;
    }
    if (currentDocumentIndex.value >= documents.length) {
      currentDocumentIndex.value = documents.length - 1;
    } else if (currentDocumentIndex.value > removedIndex) {
      currentDocumentIndex.value = currentDocumentIndex.value - 1;
    }
  }

  bool get nextIsDisabled {
    return currentDocumentIndex.value >= documents.length - 1;
  }

  bool get backIsDisabled {
    return currentDocumentIndex.value <= 0;
  }

  Future<void> loadAttachments() async {
    try {
      isPdfLoading.value = true;
      final docId = documents[currentDocumentIndex.value].documentId;
      final filesTable = this.filesTable;
      final files = DocumentFileService.instance;

      await files.purgeInvalidMainFiles(
        docId: docId,
        filesTable: filesTable,
      );

      final queue = Get.find<DocumentDownloadQueue>();
      var ok = await queue.downloadNow(_inboxKind, docId);

      if (!await files.hasLocalFile(docId: docId, filesTable: filesTable)) {
        await files.purgeInvalidMainFiles(
          docId: docId,
          filesTable: filesTable,
        );
        ok = await queue.downloadNow(_inboxKind, docId);
      }

      await _bindMainDocumentFromDb(docId);

      if (!ok || mainDocument.isEmpty) {
        showStatusSnackbar(
          'تحميل المكاتبة',
          'تعذّر فتح الملف — تحقق من الاتصال أو أعد التحميل من القائمة',
          isSuccess: false,
        );
      }

      await _db
          .readData(
        "SELECT * FROM $filesTable WHERE document_id = '$docId' AND file_type = '1'",
      )
          .then((value) {
        if (value.isNotEmpty) {
          relatedAttachments.value = value;
        } else {
          relatedAttachments = [].obs;
        }
      });
    } catch (e) {
      showStatusSnackbar(
        "خطأ",
        "حدث خطأ أثناء تحميل المرفقات",
        isSuccess: false,
      );
    } finally {
      isPdfLoading.value = false;
    }
  }

  /// مؤيدات الصادر من GETMO2YDAT.
  /// العدد يظهر من الملفات المحفوظة فورًا، وتحديث السيرفر ما يمسحّوش.
  Future<void> loadMoaydat() async {
    if (documents.isEmpty) return;
    final docId = documents[currentDocumentIndex.value].documentId.trim();
    if (docId.isEmpty) return;

    final files = DocumentFileService.instance;
    final cached = await files.listCachedMoaydatFiles(
      docId: docId,
      storagePrefKey: _storagePrefKey,
    );
    if (cached.isNotEmpty) {
      moaydatFiles.assignAll(cached);
      moaydatCount.value = cached.length;
    }

    final offline = Get.isRegistered<ConnectionService>() &&
        Get.find<ConnectionService>().currentMode.value == AppMode.offline;
    if (offline || !Get.isRegistered<IApiService>()) return;

    final hadCache = cached.isNotEmpty;
    if (!hadCache) isMoaydatLoading.value = true;
    try {
      final token = _myServices.sharedPreferences.getString('token') ?? '';
      final result =
          await Get.find<IApiService>().getMoaydatFiles(token, docId);
      if (!result.isSuccess || result.data == null) {
        debugPrint('[MOAYDAT] $docId — ${result.error}');
        if (!hadCache) {
          moaydatFiles.clear();
          moaydatCount.value = 0;
        }
        return;
      }
      final incoming = result.data!;
      moaydatCount.value = incoming
          .where((file) =>
              file.bytes.length >= DocumentFileService.minValidFileBytes)
          .length;
      final rows = await files.cacheMoaydatFiles(
        docId: docId,
        storagePrefKey: _storagePrefKey,
        files: incoming,
      );
      moaydatFiles.assignAll(rows);
      moaydatCount.value = rows.length;
    } catch (e) {
      debugPrint('[MOAYDAT] $docId — $e');
      if (!hadCache) {
        moaydatFiles.clear();
        moaydatCount.value = 0;
      }
    } finally {
      isMoaydatLoading.value = false;
    }
  }

  /// بعد الحفظ المحلي — من غير GETFILES عشان المعدّل ما يتسرقش قبل الرفع.
  Future<void> reloadLocalMainDocument() async {
    if (documents.isEmpty) return;
    final docId = documents[currentDocumentIndex.value].documentId;
    await _bindMainDocumentFromDb(docId);
  }

  Future<void> _bindMainDocumentFromDb(String docId) async {
    final filesTable = this.filesTable;
    final files = DocumentFileService.instance;
    final value = await _db.readData(
        "SELECT * FROM $filesTable WHERE document_id = '$docId' AND file_type = '2'");

    if (value.isNotEmpty) {
      mainDocument.value = value;
    } else {
      final original = await _db.readData(
          "SELECT * FROM $filesTable WHERE document_id = '$docId' AND file_type = '0'");
      mainDocument.value = original;
    }

    if (mainDocument.isNotEmpty) {
      final path = mainDocument.first["file_path"]?.toString();
      if (files.isValidCachedPath(path)) {
        pdffi = File(path!);
      } else {
        mainDocument.value = [];
        pdffi = File('');
      }
    } else {
      pdffi = File('');
    }
  }

  /// تحديث عدد مكاتبات الإيماء مباشرة وبسرعة من SQLite
  Future<void> updateRelatedCount(String docId) async {
    final sanitizedId = docId.trim().replaceAll("'", "''");
    if (sanitizedId.isEmpty) {
      relatedCount.value = 0;
      return;
    }
    try {
      final rows = await _db.readData(
        "SELECT COUNT(*) as c FROM $_relatedTable WHERE parent_document_id = '$sanitizedId'",
      );
      final c = rows.firstOrNull?['c'];
      final count =
          c is num ? c.toInt() : int.tryParse(c?.toString() ?? '') ?? 0;
      relatedCount.value = count;
    } catch (_) {
      relatedCount.value = 0;
    }
  }

  Future<void> loadRelatedDocuments() async {
    final parentDocId =
        documents[currentDocumentIndex.value].documentId;
    final result = await _db.readData(
        "SELECT * FROM $_relatedTable WHERE parent_document_id = '$parentDocId'");

    // Convert keys to String
    relatedDocument.value = result
        .map<Map<String, dynamic>>(
            (e) => e.map((key, value) => MapEntry(key.toString(), value)))
        .toList();

    relatedCount.value = relatedDocument.length;

    SyncResponseLogger.logRelatedForDocument(
      inbox: 'SADER-OPEN',
      parentDocId: parentDocId,
      relatedRows: relatedDocument.toList(),
    );

    if (relatedDocument.isEmpty) {
      relatedDocuments.value = [];
      relatedCount.value = 0;
      debugPrint(
        '[SADER-OPEN] لا يوجد إيماء في SQLite للمكاتبة $parentDocId',
      );
      return;
    }

    // Loop through all related documents and collect their files
    List<Map<String, dynamic>> allRelatedFiles = [];

    for (var doc in relatedDocument) {
      final relatedDocId = doc['document_id']?.toString() ?? '';
      if (relatedDocId.isNotEmpty) {
        final downloaded = await DocumentFileService.instance.ensureDocumentFile(
          docId: relatedDocId,
          filesTable: filesTable,
          storagePrefKey: _storagePrefKey,
        );
        debugPrint(
          '[SADER-OPEN] GETFILES للإيماء $relatedDocId → ${downloaded ? "نجح" : "فشل"}',
        );
      }

      final relatedFiles = await _db.readData(
          "SELECT * FROM $filesTable WHERE document_id = '$relatedDocId' AND file_type = '0'");

      if (relatedFiles.isNotEmpty) {
        // Convert the database result to the correct type
        final convertedFiles = relatedFiles
            .map<Map<String, dynamic>>(
                (e) => e.map((key, value) => MapEntry(key.toString(), value)))
            .toList();
        allRelatedFiles.addAll(convertedFiles);
      } else {
        debugPrint(
          '[SADER-OPEN] لا ملف file_type=0 للإيماء $relatedDocId بعد التحميل',
        );
      }
    }

    if (allRelatedFiles.isNotEmpty) {
      relatedDocuments.value = allRelatedFiles;
      debugPrint(
        '[SADER-OPEN] عرض ${allRelatedFiles.length} ملف إيماء للمكاتبة $parentDocId',
      );
    } else {
      relatedDocuments.value = [];
      debugPrint(
        '[SADER-OPEN] إيماء موجود في SQLite لكن لا ملفات للعرض — $parentDocId',
      );
    }
    relatedCount.value = relatedDocument.length;
  }

  void unzipDocument(DocumentModelSader document) async {
    try {
      String? docsFilePath =
          _myServices.sharedPreferences.getString(_storagePrefKey);
      // Debug: List all shared preferences keys
      final allKeys = _myServices.sharedPreferences.getKeys();
      for (var key in allKeys) {
        if (key.contains('path') || key.contains('sader')) {
          }
      }

      if (docsFilePath != null) {
        String actualFilePath =
            p.join(docsFilePath, "${document.documentId}.zip");
        String destinationPath = p.join(docsFilePath, document.documentId);
        final destinationDir = Directory(destinationPath);

        // Debug: Check if the specific file mentioned exists
        String expectedPdfPath =
            "C:/Users/MK/Desktop/New folder/sader/docsfile/1M20251504010420/1M20251504010420.pdf";
        // Debug: List contents of the destination directory if it exists
        if (destinationDir.existsSync()) {
          try {
            destinationDir.listSync().forEach((entity) {
              });
          } catch (e) {
            }
        }

        // Check if document is already extracted
        if (destinationDir.existsSync()) {
          // Check if files are already in the database
          final existingFiles = await _db.readData(
              "SELECT COUNT(*) as count FROM $filesTable WHERE document_id = '${document.documentId}'");

          int fileCount =
              (existingFiles.isNotEmpty) ? existingFiles[0]['count'] ?? 0 : 0;
          if (fileCount > 0) {
            // Reload attachments to ensure UI is updated
            await loadAttachments();
            await loadRelatedDocuments();
            return;
          }

          // Files exist on disk but not in database, so process them
          await processAllDocumentFolders(document);
          await loadAttachments();
          await loadRelatedDocuments();

          return;
        }

        // Document not extracted yet, check if ZIP file exists
        if (File(actualFilePath).existsSync()) {
          // Ensure destination directory exists
          destinationDir.createSync(recursive: true);

          final zipFile = File(actualFilePath);

          // Process the ZIP archive entries
          final archive = ZipDecoder().decodeBytes(zipFile.readAsBytesSync());
          // Check if archive contains a single directory as root
          bool hasSingleRootDir = false;
          String rootDirName = '';

          if (archive.isNotEmpty) {
            // Count top-level directories
            final topLevelDirs = <String>{};

            for (final file in archive) {
              final pathParts = file.name.split('/');
              if (pathParts.isNotEmpty && pathParts[0].isNotEmpty) {
                topLevelDirs.add(pathParts[0]);
              }
            }

            // If there's exactly one top-level directory, we'll extract directly from it
            if (topLevelDirs.length == 1) {
              hasSingleRootDir = true;
              rootDirName = topLevelDirs.first;
              }
          }

          // Extract files, skipping the root directory if needed
          for (final file in archive) {
            String filePath;

            if (hasSingleRootDir) {
              // Skip the root directory by removing it from the path
              final relativePath = file.name.startsWith('$rootDirName/')
                  ? file.name.substring(rootDirName.length + 1)
                  : file.name;

              // Skip the root directory itself
              // if (relativePath.isEmpty || relativePath == rootDirName) {
              //   //   continue;
              // }

              // Normalize the relative path to handle backslashes
              String normalizedRelativePath =
                  relativePath.replaceAll('\\', '/');
              filePath = p.join(destinationDir.path, normalizedRelativePath);
            } else {
              // Normalize the file name to handle backslashes in ZIP file names
              String normalizedFileName = file.name.replaceAll('\\', '/');
              filePath = p.join(destinationDir.path, normalizedFileName);
            }

            if (file.isFile) {
              // Create parent directories if needed
              final parentDir = Directory(p.dirname(filePath));
              if (!parentDir.existsSync()) {
                parentDir.createSync(recursive: true);
                }

              // Write file content
              final fileData = file.content as List<int>;
              File(filePath).writeAsBytesSync(fileData);
              } else if (filePath.isNotEmpty) {
              // Create directory if it doesn't exist
              Directory(filePath).createSync(recursive: true);
              }
          }

          // Process files and add to database
          await processAllDocumentFolders(document);
          await loadAttachments();
          await loadRelatedDocuments();

          final result = await _db.readData(
              "SELECT COUNT(*) as count FROM $filesTable WHERE document_id = '${document.documentId}'");
          int processedCount =
              (result.isNotEmpty) ? result[0]['count'] ?? 0 : 0;

          } else {
          showStatusSnackbar(
            "الملف غير موجود",
            "ملف الضغط غير موجود: ${document.documentId}",
            isSuccess: false,
          );
        }
      } else {
        }
    } catch (e) {
      }
  }

  Future<void> processAllDocumentFolders(DocumentModelSader document) async {
    try {
      String? currentPath =
          _myServices.sharedPreferences.getString(_storagePrefKey);
      if (currentPath == null) {
        return;
      }
      String documentId = document.documentId;
      String parentFolderPath = p.join(currentPath, documentId);
      final parentDir = Directory(parentFolderPath);
      if (!parentDir.existsSync()) {
        return;
      }

      // Clear existing files for this document to avoid duplicates
      await _db.deleteData(
          "DELETE FROM $filesTable WHERE document_id = '$documentId'");

      int mainFileCount = 0;
      int attachmentFileCount = 0;

      // Function to recursively find files in a directory
      List<FileSystemEntity> listFilesRecursively(Directory dir) {
        List<FileSystemEntity> result = [];
        try {
          final entities = dir.listSync();
          for (var entity in entities) {
            if (entity is File) {
              result.add(entity);
              } else if (entity is Directory) {
              if (p.basename(entity.path).toLowerCase() == 'attachment') {
                // If this is an attachment folder, handle separately
                final attachmentFiles = entity.listSync().whereType<File>();
                result.addAll(attachmentFiles);
              } else {
                // Otherwise recursively search for files
                result.addAll(listFilesRecursively(entity));
              }
            }
          }
        } catch (e) {
          }
        return result;
      }

      // Process all files in the document folder
      final allFiles = listFilesRecursively(parentDir);

      for (var file in allFiles) {
        }

      // Separate main files and attachment files
      for (var file in allFiles) {
        final filePath = file.path;
        final ext = p.extension(filePath).replaceFirst('.', '').toLowerCase();

        // Check if file is in an attachment directory
        if (filePath.contains('${p.separator}attachment${p.separator}') ||
            filePath.endsWith('${p.separator}attachment')) {
          await _db.insertData('''
            INSERT OR IGNORE INTO $filesTable (
              document_id, file_path, file_type, file_extention, file_name
            ) VALUES (
              '$documentId', '$filePath', '1', '$ext', '${p.basename(filePath)}'
            )
          ''');
          attachmentFileCount++;
        } else {
          await _db.insertData('''
            INSERT OR IGNORE INTO $filesTable (
              document_id, file_path, file_type, file_extention, file_name
            ) VALUES (
              '$documentId', '$filePath', '0', '$ext', '${p.basename(filePath)}'
            )
          ''');
          var tableContent = await _db.readData("SELECT * FROM $filesTable");
          for (var row in tableContent) {
            }
          mainFileCount++;
        }
      }
      final relatedResult = await _db.readData(
          "SELECT * FROM $_relatedTable WHERE parent_document_id = '${documents[currentDocumentIndex.value].documentId}'");

      // Convert keys to String
      relatedDocument.value = relatedResult
          .map<Map<String, dynamic>>(
              (e) => e.map((key, value) => MapEntry(key.toString(), value)))
          .toList();

      if (relatedDocument.isEmpty) {
        relatedDocuments = [].obs;
        } else {
        // Process each related document
        for (var relDoc in relatedDocument) {
          final relatedDocId = relDoc['document_id'];
          // Check if related document files already exist in the database
          final existingFiles = await _db.readData(
              "SELECT COUNT(*) as count FROM $filesTable WHERE document_id = '$relatedDocId'");

          int fileCount =
              (existingFiles.isNotEmpty) ? existingFiles[0]['count'] ?? 0 : 0;

          if (fileCount > 0) {
            } else {
            // Check if ZIP file exists for the related document
            String? docsFilePath =
                _myServices.sharedPreferences.getString(_storagePrefKey);
            if (docsFilePath != null) {
              String relatedZipPath = p.join(docsFilePath, "$relatedDocId.zip");

              if (File(relatedZipPath).existsSync()) {
                // Extract the related document
                String relatedDestPath = p.join(docsFilePath, relatedDocId);
                final relatedDestDir = Directory(relatedDestPath);

                // Create destination directory if it doesn't exist
                if (!relatedDestDir.existsSync()) {
                  relatedDestDir.createSync(recursive: true);
                }

                // Extract the related document
                try {
                  final zipFile = File(relatedZipPath);
                  final archive =
                      ZipDecoder().decodeBytes(zipFile.readAsBytesSync());

                  // Check if archive contains a single directory as root
                  bool hasSingleRootDir = false;
                  String rootDirName = '';

                  if (archive.isNotEmpty) {
                    // Count top-level directories
                    final topLevelDirs = <String>{};

                    for (final file in archive) {
                      final pathParts = file.name.split('/');
                      if (pathParts.isNotEmpty && pathParts[0].isNotEmpty) {
                        topLevelDirs.add(pathParts[0]);
                      }
                    }

                    // If there's exactly one top-level directory, we'll extract directly from it
                    if (topLevelDirs.length == 1) {
                      hasSingleRootDir = true;
                      rootDirName = topLevelDirs.first;
                      }
                  }

                  // Extract files, skipping the root directory if needed
                  for (final file in archive) {
                    String filePath;

                    if (hasSingleRootDir) {
                      // Skip the root directory by removing it from the path
                      final relativePath = file.name.startsWith('$rootDirName/')
                          ? file.name.substring(rootDirName.length + 1)
                          : file.name;

                      // Skip the root directory itself
                      if (relativePath.isEmpty || relativePath == rootDirName) {
                        continue;
                      }

                      // Normalize the relative path to handle backslashes
                      String normalizedRelativePath =
                          relativePath.replaceAll('\\', '/');
                      filePath =
                          p.join(relatedDestDir.path, normalizedRelativePath);
                    } else {
                      // Normalize the file name to handle backslashes in ZIP file names
                      String normalizedFileName =
                          file.name.replaceAll('\\', '/');
                      filePath =
                          p.join(relatedDestDir.path, normalizedFileName);
                    }

                    if (file.isFile) {
                      // Create parent directories if needed
                      final parentDir = Directory(p.dirname(filePath));
                      if (!parentDir.existsSync()) {
                        parentDir.createSync(recursive: true);
                      }

                      // Write file content
                      final fileData = file.content as List<int>;
                      File(filePath).writeAsBytesSync(fileData);
                    } else if (filePath.isNotEmpty) {
                      // Create directory if it doesn't exist
                      Directory(filePath).createSync(recursive: true);
                    }
                  }

                  // Process related document files
                  int relatedMainCount = 0;
                  int relatedAttachCount = 0;

                  // Function to recursively find files in a directory
                  List<FileSystemEntity> listFilesRecursively(Directory dir) {
                    List<FileSystemEntity> result = [];
                    try {
                      dir.listSync().forEach((entity) {
                        if (entity is File) {
                          result.add(entity);
                        } else if (entity is Directory) {
                          if (p.basename(entity.path).toLowerCase() ==
                              'attachment') {
                            // If this is an attachment folder, handle separately
                            result.addAll(entity.listSync().whereType<File>());
                          } else {
                            // Otherwise recursively search for files
                            result.addAll(listFilesRecursively(entity));
                          }
                        }
                      });
                    } catch (e) {
                      }
                    return result;
                  }

                  // Process all files in the main folder (excluding attachment subdirectories)
                  final allFiles = listFilesRecursively(relatedDestDir);

                  // Separate main files and attachment files
                  for (var file in allFiles) {
                    final filePath = file.path;
                    final ext = p
                        .extension(filePath)
                        .replaceFirst('.', '')
                        .toLowerCase();

                    // Check if file is in an attachment directory
                    if (filePath.contains(
                            '${p.separator}attachment${p.separator}') ||
                        filePath.endsWith('${p.separator}attachment')) {
                      await _db.insertData('''
                        INSERT OR IGNORE INTO $filesTable (
                          document_id, file_path, file_type, file_extention, file_name
                        ) VALUES (
                          '$relatedDocId', '$filePath', '1', '$ext', '${p.basename(filePath)}'
                        )
                      ''');
                      relatedAttachCount++;
                    } else {
                      await _db.insertData('''
                        INSERT OR IGNORE INTO $filesTable (
                          document_id, file_path, file_type, file_extention, file_name
                        ) VALUES (
                          '$relatedDocId', '$filePath', '0', '$ext', '${p.basename(filePath)}'
                        )
                      ''');
                      relatedMainCount++;
                    }
                  }

                  } catch (e) {
                  }
              } else {
                }
            }
          }
        }

        // After processing all related documents, load them into the relatedDocuments list
        await _db
            .readData(
                "SELECT * FROM $filesTable WHERE document_id = '${relatedDocument.first['document_id']}'")
            .then((value) {
          if (value.isNotEmpty) {
            relatedDocuments.value = value;
            } else {
            relatedDocuments = [].obs;
            }
        });
      }

      } catch (e) {
      showStatusSnackbar(
        "خطأ في معالجة الملفات",
        "حدث خطأ أثناء معالجة ملفات المستند",
        isSuccess: false,
      );
    }
  }

  /// يُستدعى بعد الحفظ النهائي للصادر (عودة للمختص / تصديق) لمزامنة السيرفر.
  Future<void> syncAfterDocumentSave({String? syncContext}) async {
    if (documents.isEmpty) return;
    final documentId = documents[currentDocumentIndex.value].documentId;
    await syncDocumentById(documentId, syncContext: syncContext);
  }

  /// رفع في الخلفية بعد الحفظ المحلي — آمن بعد قفل الصفحة.
  void enqueueSyncAfterSave({String? syncContext, String? explicitDocumentId}) {
    if (documents.isEmpty && explicitDocumentId == null) return;
    final documentId = explicitDocumentId ?? documents[currentDocumentIndex.value].documentId;
    final contextLabel = syncContext;

    Future(() async {
      try {
        await syncDocumentById(documentId, syncContext: contextLabel);
      } catch (e) {
        debugPrint('📡 [enqueueSyncAfterSave/sader] خطأ: $e');
      }
    });
  }

  Future<bool> syncDocumentById(
    String documentId, {
    String? syncContext,
  }) async {
    final syncResult = await syncSaderAfterEdit(
      documentId,
      syncContext: syncContext,
    );
    print(
      '📡 [syncAfterDocumentSave/sader] success=${syncResult.success} '
      'status=${syncResult.statusCode} message=${syncResult.message}'
      '${syncContext != null ? " | سياق: $syncContext" : ""}',
    );

    if (!syncResult.success) {
      final detail = (syncResult.message ?? '').trim();
      final isOffline = detail == 'غير متصل' ||
          detail.contains('غير متصل') ||
          !Get.isRegistered<ConnectionService>() ||
          !Get.find<ConnectionService>().isOnline;

      if (isOffline) {
        showStatusSnackbar(
          'تم التعديل',
          '',
          isSuccess: true,
        );
        return false;
      }

      showStatusSnackbar(
        'فشلت المزامنة مع السيرفر',
        detail.isEmpty
            ? 'تعذر رفع المكاتبة — الحفظ المحلي ما زال موجودًا'
            : detail,
        isSuccess: false,
      );
      return false;
    }
    // ريفرش السيرفر في الخلفية — متستناش هنا عشان ما يتصادمش مع قفل الصفحة
    if (Get.isRegistered<DocumentSyncOrchestrator>()) {
      Future(() async {
        try {
          await Get.find<DocumentSyncOrchestrator>().refreshInboxesFromServer(
            honorSyncedAway: true,
          );
        } catch (e) {
          debugPrint('📡 [sader refreshInboxes background] $e');
        }
      });
    }
    return true;
  }
}
