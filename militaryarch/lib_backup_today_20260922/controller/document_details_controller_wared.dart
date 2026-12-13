import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:archive/archive.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/api/definition_cache.dart';
import 'package:newmsdcarcheive/core/api/i_api_service.dart';
import 'package:newmsdcarcheive/core/api/real_api_mapper.dart';
import 'package:newmsdcarcheive/core/database/db_handler.dart';
import 'package:newmsdcarcheive/core/database/wared_inbox_scope.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/core/services/connection_service.dart';
import 'package:newmsdcarcheive/core/services/document_file_service.dart';
import 'package:newmsdcarcheive/core/sync/document_download_queue.dart';
import 'package:newmsdcarcheive/core/sync/document_sync_orchestrator.dart';
import 'package:newmsdcarcheive/core/sync/file_download_status.dart';
import 'package:newmsdcarcheive/core/sync/sync_response_logger.dart';
import 'package:newmsdcarcheive/core/sync/sync_after_edit.dart';
import 'package:newmsdcarcheive/core/sync/tasherat_definition_sync.dart';
import 'package:newmsdcarcheive/core/sync/wared_synced_away.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_wared.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_wared_secondary.dart';
import 'package:newmsdcarcheive/model/branch_model.dart';
import 'package:newmsdcarcheive/model/document_model.dart';
import 'package:newmsdcarcheive/model/officer_model.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/comment_dialog.dart';
import 'package:path/path.dart' as p;

class DocumentDetailsControllerWared extends GetxController {
  /// يميّز سطر توزيع الفرع عن سطر الضابط في SQLite.
  static const String _branchDistMarker = '__BRANCH__';

  DocumentDetailsControllerWared();
  final MyServices _myServices = Get.find<MyServices>();
  final SqlDb _db = SqlDb();
  WaredInboxScope _scope = WaredInboxScope.recent;

  bool get isReadOnly => _scope.isReadOnly;
  String get filesTable => _scope.filesTable;
  String get distributionsTable => _scope.distributionsTable;
  String get inboxScopeLabel => _scope.syncContextLabel;
  String get _documentsTable => _scope.documentsTable;
  String get _filesTable => _scope.filesTable;
  String get _relatedTable => _scope.relatedTable;
  String get _distributionsTable => _scope.distributionsTable;
  DocumentInboxKind get _inboxKind => _scope.inboxKind;

  void setInboxScope(WaredInboxScope scope) {
    _scope = scope;
  }

  WaredInboxSource get inboxSource => _scope.source;

  String get documentsTable => _documentsTable;

  /// تحديث قائمة صندوق الوارد الحالي + إعادة حساب العدادات (بدون لمس وارد حديثاً).
  Future<void> refreshSourceInbox() async {
    await _calculateDocumentCounts();
    switch (_scope.source) {
      case WaredInboxSource.recent:
        if (Get.isRegistered<InboxControllerWared>()) {
          await Get.find<InboxControllerWared>().applyAllFilters();
        }
        break;
      case WaredInboxSource.noBriefing:
        if (Get.isRegistered<InboxControllerWaredNoBriefing>()) {
          await Get.find<InboxControllerWaredNoBriefing>().loadDocuments();
        }
        break;
      case WaredInboxSource.archive:
        if (Get.isRegistered<InboxControllerWaredArchive>()) {
          await Get.find<InboxControllerWaredArchive>().loadDocuments();
        }
        break;
    }
  }

  /// قائمة المكاتبات الحالية من صندوق المصدر (إن وُجد).
  List<DocumentModel>? _documentsFromSourceInbox() {
    switch (_scope.source) {
      case WaredInboxSource.recent:
        if (Get.isRegistered<InboxControllerWared>()) {
          return Get.find<InboxControllerWared>().documents.toList();
        }
        break;
      case WaredInboxSource.noBriefing:
        if (Get.isRegistered<InboxControllerWaredNoBriefing>()) {
          return Get.find<InboxControllerWaredNoBriefing>().documents.toList();
        }
        break;
      case WaredInboxSource.archive:
        if (Get.isRegistered<InboxControllerWaredArchive>()) {
          return Get.find<InboxControllerWaredArchive>().documents.toList();
        }
        break;
    }
    return null;
  }

  void _clampDocumentIndex() {
    if (documents.isEmpty) {
      currentDocumentIndex.value = 0;
      return;
    }
    if (currentDocumentIndex.value >= documents.length) {
      currentDocumentIndex.value = documents.length - 1;
    }
    if (currentDocumentIndex.value < 0) {
      currentDocumentIndex.value = 0;
    }
  }

  /// إزالة من قائمة التنقل الحالية فقط (بعد حفظ محلي والانتقال للتالية).
  /// لا تُسجَّل في [WaredSyncedAway] حتى تبقى قابلة للفتح من صندوق الوارد.
  void removeFromCurrentNavigationList(String documentId) {
    if (documentId.isEmpty || documents.isEmpty) return;
    final removedIndex =
        documents.indexWhere((d) => d.documentId == documentId);
    if (removedIndex < 0) return;

    documents.removeAt(removedIndex);
    if (currentDocumentIndex.value > removedIndex) {
      currentDocumentIndex.value--;
    }
    _clampDocumentIndex();
    documents.refresh();
  }

  /// إزالة مكاتبة من قائمة التنقل بعد نجاح الرفع للسيرفر فقط.
  void removeDocumentFromNavigationList(String documentId) {
    if (documentId.isEmpty) return;
    WaredSyncedAway.remember(documentId);
    removeFromCurrentNavigationList(documentId);
  }

  /// مزامنة قائمة التنقل مع صندوق الوارد قبل السابق/التالي.
  Future<List<DocumentModel>> prepareNavigationList({
    String? preferDocumentId,
  }) async {
    try {
      await refreshSourceInbox();
    } catch (_) {}

    final fresh = _documentsFromSourceInbox();
    if (fresh != null) {
      documents.assignAll(
        fresh.where((d) => !WaredSyncedAway.contains(d.documentId)),
      );
    } else {
      documents.removeWhere(
        (d) => WaredSyncedAway.contains(d.documentId),
      );
    }

    final preferId = preferDocumentId ??
        (documents.isNotEmpty &&
                currentDocumentIndex.value >= 0 &&
                currentDocumentIndex.value < documents.length
            ? documents[currentDocumentIndex.value].documentId
            : null);

    if (preferId != null) {
      final idx = documents.indexWhere((d) => d.documentId == preferId);
      currentDocumentIndex.value = idx >= 0 ? idx : 0;
    } else {
      _clampDocumentIndex();
    }

    return documents.toList();
  }

  final RxList<DocumentModel> documents = <DocumentModel>[].obs;
  final RxList distributed = [].obs;
  final RxBool isLoading = false.obs;
  final RxBool isPdfLoading = false.obs;
  RxList mainDocument = [].obs;
  final RxList<OfficerModel> officers = <OfficerModel>[].obs;
  final RxList<BranchModel> branches = <BranchModel>[].obs;
  final RxList<BranchModel> selectedBranches = <BranchModel>[].obs;
  final RxList<BranchModel> primarySelectedBranches = <BranchModel>[].obs;
  String? _primarySnapshotDocumentId;
  final Set<String> _primaryOfficerNids = <String>{};
  /// فرع المستخدم الحالي (مجموعة المدير/النائب) — يُستثنى من مقارنة DEBUTYFLAG.
  String _ownBranchCodeNorm = '';
  final RxList<OfficerModel> selectedOfficers = <OfficerModel>[].obs;
  RxList relatedDocuments = [].obs;
  RxList relatedAttachments = [].obs;
  final RxString searchQuery = ''.obs;

  // Tasherat related variables
  final RxList<Map<String, dynamic>> tasheratList =
      <Map<String, dynamic>>[].obs;
  final RxList<Map<String, dynamic>> selectedTasherat =
      <Map<String, dynamic>>[].obs;
  final RxString tasheratSearchQuery = ''.obs;
  File pdffi = File('');
  final RxList<Map<String, dynamic>> relatedDocument =
      <Map<String, dynamic>>[].obs;

  final RxInt currentDocumentIndex = 0.obs;
  final RxString managerLevel = ''.obs;
  final RxString tasheratName = ''.obs;

  // Document count tracking
  final RxInt totalDocuments = 0.obs;
  final RxInt processedDocuments = 0.obs;
  final RxInt remainingDocuments = 0.obs;

  /// نائب فقط عند "2" — أي قيمة أخرى (بما فيها الفارغ) تُعامل كمدير للألوان.
  bool get isDeputyLevel => managerLevel.value == '2';

  /// مدير أو مستوى غير معروف.
  bool get isManagerLevelOrUnknown => !isDeputyLevel;

  static String normalizeMgrLevel(dynamic raw) {
    if (raw == null) return '';
    final text = RealApiMapper.normalizeNumericId(raw).trim();
    if (text == '1' || text == '2') return text;
    final asInt = int.tryParse(text);
    if (asInt == 1) return '1';
    if (asInt == 2) return '2';
    return '';
  }

  Future<void> getManagerLevel() async {
    try {
      String? loginNid;
      String? loginMgrLevel;

      final loginUserJson =
          _myServices.sharedPreferences.getString('login_user');
      if (loginUserJson != null && loginUserJson.isNotEmpty) {
        final loginUser =
            Map<String, dynamic>.from(jsonDecode(loginUserJson) as Map);
        loginNid = RealApiMapper.normalizeNumericId(
          loginUser['nid'] ?? loginUser['NID'],
        );
        loginMgrLevel = normalizeMgrLevel(
          loginUser['mgr_level'] ?? loginUser['MGR_LEVEL'],
        );
      }

      List<Map> rows = [];
      if (loginNid != null && loginNid.isNotEmpty) {
        final esc = loginNid.replaceAll("'", "''");
        rows = await _db.readData(
          "SELECT mgr_level FROM users WHERE nid = '$esc' LIMIT 1",
        );
      }
      if (rows.isEmpty) {
        rows = await _db.readData(
          "SELECT mgr_level FROM users WHERE role = 3 LIMIT 1",
        );
      }

      var level = '';
      if (rows.isNotEmpty) {
        level = normalizeMgrLevel(rows.first['mgr_level']);
      }
      if (level.isEmpty && loginMgrLevel != null && loginMgrLevel.isNotEmpty) {
        level = loginMgrLevel;
      }
      if (level.isEmpty) {
        level = normalizeMgrLevel(
          _myServices.sharedPreferences.getString('mgr_level'),
        );
      }

      managerLevel.value = level;
      if (level.isNotEmpty) {
        await _myServices.sharedPreferences.setString('mgr_level', level);
      } else {
        debugPrint(
          'Warning: No manager level found (DB/login/prefs) — defaulting empty',
        );
      }
    } catch (e) {
      debugPrint('Error getting manager level: $e');
      final cached = normalizeMgrLevel(
        _myServices.sharedPreferences.getString('mgr_level'),
      );
      managerLevel.value = cached;
    }
  }

  void getTasheratName() async {
    // var tasheratName =
    //     await _db.readData("SELECT manager_level FROM users where role = 3");
    // this.tasheratName.value = tasheratName[0]["tasherat_name"];
  }

  // Future<void> loadDistributed() async {
  //   var nidUserLogin =
  //       await _db.readData("SELECT nid FROM users where role = 3");
  //   //   //   await _db
  //       .readData(
  //           "SELECT * FROM distributions WHERE document_id = ${documents[currentDocumentIndex.value].documentNumber} AND person_nid != $nidUserLogin")
  //       .then((value) => distributed.value = value);

  //   //   //   for (var dist in distributed) {
  //     //     //     //     //   }
  // }

  void setDocumentList(List<DocumentModel> docs, DocumentModel currentDoc) {
    documents.value = docs
        .where((d) => !WaredSyncedAway.contains(d.documentId))
        .toList();
    // المكاتبة المفتوحة لازم تفضل موجودة حتى لو اتسجّلت في syncedAway
    // (وإلا يتحمّل documents[0] الغلط أو يظهر «لا يوجد ملف رئيسي»).
    if (documents.indexWhere((d) => d.documentId == currentDoc.documentId) <
        0) {
      documents.insert(0, currentDoc);
    }
    final index =
        documents.indexWhere((d) => d.documentId == currentDoc.documentId);
    currentDocumentIndex.value = index >= 0 ? index : 0;
    // Calculate document counts when setting the list
    _calculateDocumentCounts();
  }

  Future<void> _calculateDocumentCounts() async {
    try {
      // Get total unexported documents count (where exported_date IS NULL or empty)
      var totalResult = await _db.readData(
          "SELECT COUNT(*) as count FROM $_documentsTable WHERE exported_date IS NULL OR exported_date = ''");
      totalDocuments.value = totalResult.first['count'] ?? 0;

      // Count unexported documents that are distributed
      var processedResult = await _db.readData(
          "SELECT COUNT(*) as count FROM $_documentsTable WHERE (exported_date IS NULL OR exported_date = '') AND is_distributed = '1'");
      processedDocuments.value = processedResult.first['count'] ?? 0;

      // Calculate remaining documents
      remainingDocuments.value =
          totalDocuments.value - processedDocuments.value;
    } catch (e) {
      // Handle error silently
    }
  }

  DocumentModel? goToNextDocument({required String currentDocumentId}) {
    final index =
        documents.indexWhere((doc) => doc.documentId == currentDocumentId);
    if (index != -1 && index < documents.length - 1) {
      return documents[index + 1];
    }
    // المكاتبة الحالية اتشالت بعد الـ sync — انتقل لأول متبقية
    if (index == -1 && documents.isNotEmpty) {
      return documents.first;
    }
    return null;
  }

  DocumentModel? goToPreviousDocument({required String currentDocumentId}) {
    final index =
        documents.indexWhere((doc) => doc.documentId == currentDocumentId);

    if (index > 0) {
      return documents[index - 1];
    }
    // المكاتبة الحالية اتشالت بعد الـ sync — انتقل لآخر متبقية
    if (index == -1 && documents.isNotEmpty) {
      return documents.last;
    }
    return null;
  }

  bool get nextIsDisabled {
    if (documents.isEmpty) return true;
    return currentDocumentIndex.value >= documents.length - 1 &&
        currentDocumentIndex.value >= 0 &&
        currentDocumentIndex.value < documents.length;
  }

  bool get backIsDisabled {
    if (documents.isEmpty) return true;
    return currentDocumentIndex.value <= 0;
  }

  Future<void> loadAttachments() async {
    try {
      isPdfLoading.value = true;
      final docId = documents[currentDocumentIndex.value].documentId;
      final files = DocumentFileService.instance;

      // امسح كاش تالف قبل التحميل — يمنع «ملف موجود» وهو ناقص بعد قطع الشبكة
      await files.purgeInvalidMainFiles(
        docId: docId,
        filesTable: _filesTable,
      );

      final queue = Get.find<DocumentDownloadQueue>();
      // فتح من الكاش إن وُجد — GETFILES فقط لو الملف مش موجود (أو عبر الضغط المطوّل).
      var ok = await queue.downloadNow(_inboxKind, docId);

      // لو بعد التحميل الملف لسه تالف/ناقص — مسح وإعادة محاولة مرة
      if (!await files.hasLocalFile(docId: docId, filesTable: _filesTable)) {
        await files.purgeInvalidMainFiles(
          docId: docId,
          filesTable: _filesTable,
        );
        ok = await queue.downloadNow(_inboxKind, docId);
      }

      await _bindMainDocumentFromDb(docId, preferOriginalOnly: _scope.source == WaredInboxSource.archive);

      if (!ok || mainDocument.isEmpty) {
        showStatusSnackbar(
          'تحميل المكاتبة',
          'تعذّر فتح الملف — تحقق من الاتصال أو أعد التحميل من القائمة',
          isSuccess: false,
        );
      }

      await _db
          .readData(
        "SELECT * FROM $_filesTable WHERE document_id = '$docId' AND file_type = '1'",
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

  /// بعد الحفظ المحلي — حدّث مرجع الملف من SQLite فقط بدون GETFILES
  /// (عشان forceRefresh ما يمسحش file_type=2 قبل الرفع الأونلاين).
  Future<void> reloadLocalMainDocument() async {
    if (documents.isEmpty) return;
    final docId = documents[currentDocumentIndex.value].documentId;
    await _bindMainDocumentFromDb(
      docId,
      preferOriginalOnly: _scope.source == WaredInboxSource.archive,
    );
  }

  Future<void> _bindMainDocumentFromDb(
    String docId, {
    required bool preferOriginalOnly,
  }) async {
    final files = DocumentFileService.instance;
    if (!preferOriginalOnly) {
      final edited = await _db.readData(
          "SELECT * FROM $_filesTable WHERE document_id = '$docId' AND file_type = '2'");
      if (edited.isNotEmpty) {
        mainDocument.value = edited;
      } else {
        final original = await _db.readData(
            "SELECT * FROM $_filesTable WHERE document_id = '$docId' AND file_type = '0'");
        mainDocument.value = original;
      }
    } else {
      final original = await _db.readData(
          "SELECT * FROM $_filesTable WHERE document_id = '$docId' AND file_type = '0'");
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

  Future<void> loadOfficers({bool clearPreviousSelections = false}) async {
    // Store previously selected officer IDs to maintain selection state
    final selectedOfficerIds =
        selectedOfficers.map((o) => o.officerNid).toList();

    // تحديد مصدر البيانات: cache (mock/online) أو SQLite (offline)
    // استبعاد المسجّل دخولاً فقط — لا فلترة بفرع القيادة.
    final cache = DefinitionCache.instance;
    final loggedInNid = await _loggedInOfficerNid();
    late List<Map<dynamic, dynamic>> rawOfficers;

    bool isLoggedInOfficer(Map o) {
      if (loggedInNid.isEmpty) return false;
      return RealApiMapper.normalizeNumericId(o['officer_nid']) == loggedInNid;
    }

    if (cache.hasData) {
      rawOfficers =
          cache.officers.where((o) => !isLoggedInOfficer(o)).toList();
    } else {
      rawOfficers = await _db.readData('SELECT * FROM officers');
      rawOfficers =
          rawOfficers.where((o) => !isLoggedInOfficer(o)).toList();
    }

    print(
        '👮 [loadOfficers] excludeNid="$loggedInNid" مصدر=${cache.hasData ? "cache" : "SQLite"}');

    // استخدام rawOfficers عبر .then مزيّف لإبقاء منطق المعالجة كما هو
    await Future.value(rawOfficers).then((value) {
      print('👮 [loadOfficers] نتيجة: ${value.length} ضابط → ${value.map((e) => e['officer_name']).toList()}');
      final officersList = value.map((e) => OfficerModel.fromMap(e)).toList();

      // Restore selection state for previously selected officers
      if (selectedOfficerIds.isNotEmpty) {
        for (var i = 0; i < officersList.length; i++) {
          if (selectedOfficerIds.contains(officersList[i].officerNid)) {
            officersList[i] = officersList[i].copyWith(isSelected: true);
          }
        }
      }

      // First separate selected and unselected officers
      final selectedItems = officersList.where((o) => o.isSelected).toList();
      final unselectedItems = officersList.where((o) => !o.isSelected).toList();

      // Sort the selected and unselected groups by rank
      selectedItems.sort((a, b) => compareRanks(a.rankName, b.rankName));
      unselectedItems.sort((a, b) => compareRanks(a.rankName, b.rankName));

      // If there are selected officers from the previous state,
      // try to preserve their order
      List<OfficerModel> orderedSelectedItems = [];
      if (selectedOfficers.isNotEmpty) {
        // Create a map of officer IDs to their positions in the previous list
        final oldOrder = Map<String, int>.fromEntries(selectedOfficers
            .asMap()
            .entries
            .map((e) => MapEntry(e.value.officerNid, e.key)));

        // Sort selected items based on their previous order
        orderedSelectedItems = List.from(selectedItems);
        orderedSelectedItems.sort((a, b) {
          final posA = oldOrder[a.officerNid] ?? 999;
          final posB = oldOrder[b.officerNid] ?? 999;
          return posA.compareTo(posB);
        });
      } else {
        // If there was no previous order, just use the rank-sorted list
        orderedSelectedItems = selectedItems;
      }

      // Create a completely new list with selected items first
      final sortedList = [...orderedSelectedItems, ...unselectedItems];

      // Verify the order
      if (sortedList.isNotEmpty) {
        for (int i = 0; i < orderedSelectedItems.length; i++) {
          if (!sortedList[i].isSelected) {}
        }

        for (int i = orderedSelectedItems.length; i < sortedList.length; i++) {
          if (sortedList[i].isSelected) {}
        }
      }

      // Update the main list with selected items first
      officers.assignAll(sortedList);

      // Update selectedOfficers list to match the order
      selectedOfficers.assignAll(orderedSelectedItems);

      // Log the first few selected officers for debugging
      if (orderedSelectedItems.isNotEmpty) {
        for (int i = 0;
            i <
                (orderedSelectedItems.length > 3
                    ? 3
                    : orderedSelectedItems.length);
            i++) {}
      }

      // Clear previous selections if requested
      if (clearPreviousSelections) {
        for (var officer in officers) {
          officer.isSelected = false;
        }
        selectedOfficers.clear();
      }

      // Force UI update
      update();
    });
  }

  int compareRanks(String rankA, String rankB) {
    final rankOrder = {
      "لواء": 0,
      'عميد': 1,
      'عقيد': 2,
      'مقدم': 3,
      'رائد': 4,
      'نقيب': 5,
      'ملازم اول': 6,
      'ملازم': 7,
      'مساعد': 8,
      'null': 9,
    };

    // Default to the end of the list if rank is not in the predefined order
    final rankAValue = rankOrder[rankA] ?? 8;
    final rankBValue = rankOrder[rankB] ?? 8;

    return rankAValue.compareTo(rankBValue);
  }

  void toggleOfficerSelection(OfficerModel officer) async {
    try {
      if (officers.isEmpty) {
        await loadOfficers();
      }

      final index =
          officers.indexWhere((o) => o.officerNid == officer.officerNid);

      // Toggle selection
      final current = officers[index];
      final updatedOfficer = current.copyWith(isSelected: !current.isSelected);
      final updatedList = List<OfficerModel>.from(officers);
      updatedList[index] = updatedOfficer;

      // Update selectedOfficers
      if (updatedOfficer.isSelected) {
        if (!selectedOfficers
            .any((o) => o.officerNid == updatedOfficer.officerNid)) {
          selectedOfficers.add(updatedOfficer);
        }

        // ضابط عادي = له شخصيًا فقط. رئيس الفرع = الفرع يظهر محدد في العرض.
        await _autoSetOfficerDistributionSettings(updatedOfficer);
        _selectBranchIfOfficerIsHead(updatedOfficer);
      } else {
        selectedOfficers
            .removeWhere((o) => o.officerNid == updatedOfficer.officerNid);
        await _deselectBranchForOfficer(updatedOfficer.officerNid);
      }

      // Reorder list: selected (sorted) + unselected (sorted)
      final selected = updatedList.where((o) => o.isSelected).toList()
        ..sort((a, b) => compareRanks(a.rankName, b.rankName));

      final unselected = updatedList.where((o) => !o.isSelected).toList()
        ..sort((a, b) => compareRanks(a.rankName, b.rankName));

      final reordered = [...selected, ...unselected];

      // Update observables
      officers.assignAll(reordered);
      selectedOfficers.assignAll(selected);
      update();

      officers.refresh();
      selectedOfficers.refresh();
    } catch (e) {}
  }

  /// لو الضابط رئيس فرع: نعلّم الفرع في العرض فقط. الضابط العادي لا يعلّم فرعه.
  void _selectBranchIfOfficerIsHead(
    OfficerModel officer, {
    int? distributionType,
    String? isFromManager,
    String? isFromDeputy,
  }) {
    final nid = RealApiMapper.normalizeNumericId(officer.officerNid);
    if (nid.isEmpty) return;
    final branchIdx = branches.indexWhere(
      (b) => RealApiMapper.normalizeNumericId(b.branchHeadNid) == nid,
    );
    if (branchIdx == -1) return;
    _applyDistributionToBranchCode(
      branchCode: branches[branchIdx].branchCode,
      distributionType:
          distributionType ?? _parseDistributionType(officer.distributionType),
      isFromManager: isFromManager ?? officer.isFromManager,
      isFromDeputy: isFromDeputy ?? officer.isFromDeputy,
    );
    _reorderBranchesList(branches.toList());
  }

  int _parseDistributionType(dynamic value) {
    if (value == null) return 0;
    if (value is int) return value;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString().trim()) ?? 0;
  }

  String _mergeOriginFlag(String? current, String? incoming) {
    final c = current?.toString() ?? '0.0';
    final i = incoming?.toString() ?? '0.0';
    if (c == '1' || c == '1.0' || i == '1' || i == '1.0') return '1.0';
    return i.isNotEmpty ? i : c;
  }

  /// تطبيق MAIN_FLAG وأعلام الأصل على فرع بـ [branchCode] (= TO_DEP من التوزيع).
  void _applyDistributionToBranchCode({
    required String branchCode,
    required int distributionType,
    String? isFromManager,
    String? isFromDeputy,
  }) {
    if (branchCode.isEmpty) return;
    final norm = RealApiMapper.normalizeNumericId(branchCode);
    final index = branches.indexWhere(
      (b) =>
          b.branchCode == branchCode ||
          RealApiMapper.normalizeNumericId(b.branchCode) == norm,
    );
    if (index == -1) return;

    final current = branches[index];
    final currentType = _parseDistributionType(current.distributionType);
    // إحاطة السيد المدير (17744): معلومية ثابتة دائمًا
    final isManagerBriefing = norm == '17744' || branchCode == '17744';
    final mergedType = isManagerBriefing
        ? 0
        : (distributionType == 1 || currentType == 1)
            ? 1
            : distributionType;
    final updatedBranch = current.copyWith(
      isSelected: true,
      distributionType: mergedType,
      isFromManager: _mergeOriginFlag(current.isFromManager, isFromManager),
      isFromDeputy: _mergeOriginFlag(current.isFromDeputy, isFromDeputy),
    );
    branches[index] = updatedBranch;

    final selectedIdx = selectedBranches.indexWhere(
      (b) =>
          b.branchCode == updatedBranch.branchCode ||
          RealApiMapper.normalizeNumericId(b.branchCode) == norm,
    );
    if (selectedIdx == -1) {
      selectedBranches.add(updatedBranch);
    } else {
      selectedBranches[selectedIdx] = updatedBranch;
    }
  }

  /// اختيار/تحديث فرع من توزيع — يفضّل [targetBranchCode] (TO_DEP) ثم رئيس الفرع ثم فرع الضابط.
  Future<void> _selectBranchForOfficer(
    String officerNid, {
    String? targetBranchCode,
    int? distributionType,
    String? isFromManager,
    String? isFromDeputy,
  }) async {
    try {
      final officer =
          officers.firstWhereOrNull((o) => o.officerNid == officerNid);
      final incomingType = distributionType ??
          _parseDistributionType(officer?.distributionType);

      void applyToBranch(int index) {
        _applyDistributionToBranchCode(
          branchCode: branches[index].branchCode,
          distributionType: incomingType,
          isFromManager: isFromManager,
          isFromDeputy: isFromDeputy,
        );
      }

      // أولوية: فرع التوزيع من الـ API (TO_DEP)
      final toDep = targetBranchCode?.trim() ?? '';
      if (toDep.isNotEmpty) {
        final toDepIdx = branches.indexWhere((b) => b.branchCode == toDep);
        if (toDepIdx != -1) {
          applyToBranch(toDepIdx);
          _reorderBranchesList(branches.toList());
          return;
        }
      }

      // ثانياً: لو الضابط رئيس فرع
      final branchesToSelect =
          branches.where((b) => b.branchHeadNid == officerNid).toList();

      if (branchesToSelect.isNotEmpty) {
        for (var branch in branchesToSelect) {
          final index =
              branches.indexWhere((b) => b.branchCode == branch.branchCode);
          if (index != -1) applyToBranch(index);
        }
        _reorderBranchesList(branches.toList());
      } else {
        // ثالثاً: ضابط عادي — فرعه الافتراضي
        final officerBranchCode = officer?.branchCode ?? '';
        if (officerBranchCode.isNotEmpty) {
          final branchIdx =
              branches.indexWhere((b) => b.branchCode == officerBranchCode);
          if (branchIdx != -1) applyToBranch(branchIdx);
          _reorderBranchesList(branches.toList());
        }
      }
    } catch (e) {}
  }

  // Helper method to deselect branch when officer with branch head NID is deselected
  Future<void> _deselectBranchForOfficer(String officerNid) async {
    try {
      // Find branches where this officer is the branch head
      final nid = RealApiMapper.normalizeNumericId(officerNid);
      final branchesToDeselect = branches
          .where(
            (b) => RealApiMapper.normalizeNumericId(b.branchHeadNid) == nid,
          )
          .toList();

      if (branchesToDeselect.isNotEmpty) {
        for (var branch in branchesToDeselect) {
          if (branch.isSelected) {
            // Update the branch selection state
            final index =
                branches.indexWhere((b) => b.branchCode == branch.branchCode);
            if (index != -1) {
              final updatedBranch = branches[index].copyWith(isSelected: false);
              branches[index] = updatedBranch;

              // Remove from selectedBranches
              selectedBranches
                  .removeWhere((b) => b.branchCode == branch.branchCode);
            }
          }
        }

        // Reorder the branches list to put selected branches at the top
        _reorderBranchesList(branches.toList());
      } else {}
    } catch (e) {}
  }

  // Helper method to automatically set distribution type and end date for officer
  Future<void> _autoSetOfficerDistributionSettings(OfficerModel officer) async {
    try {
      // Check if this officer is a branch head
      final isBranchHead =
          branches.any((b) => b.branchHeadNid == officer.officerNid);

      if (isBranchHead) {
        // Set distribution type to اساسي (1) for branch heads
        final updatedOfficer = officer.copyWith(
          distributionType: officer.distributionType, // اساسي
          assignmentEndDate: DateTime.now()
              .add(const Duration(days: 30))
              .toString(), // Default 30 days
        );

        // Update in main list
        final index =
            officers.indexWhere((o) => o.officerNid == officer.officerNid);
        if (index != -1) {
          officers[index] = updatedOfficer;
        }

        // Update in selected list
        final selectedIndex = selectedOfficers
            .indexWhere((o) => o.officerNid == officer.officerNid);
        if (selectedIndex != -1) {
          selectedOfficers[selectedIndex] = updatedOfficer;
        }

        // Sync with related branch
        await _syncOfficerWithBranch(updatedOfficer);

        // Force refresh
        officers.refresh();
        selectedOfficers.refresh();
      } else {
        // Set distribution type to معلومية (0) for regular officers
        final updatedOfficer = officer.copyWith(
          distributionType: officer.distributionType, // معلومية
        );

        // Update in main list
        final index =
            officers.indexWhere((o) => o.officerNid == officer.officerNid);
        if (index != -1) {
          officers[index] = updatedOfficer;
        }

        // Update in selected list
        final selectedIndex = selectedOfficers
            .indexWhere((o) => o.officerNid == officer.officerNid);
        if (selectedIndex != -1) {
          selectedOfficers[selectedIndex] = updatedOfficer;
        }

        // Force refresh
        officers.refresh();
        selectedOfficers.refresh();
      }
    } catch (e) {}
  }

  // Helper method to automatically set distribution type and end date for branch
  Future<void> _autoSetBranchDistributionSettings(BranchModel branch) async {
    try {
      // إحاطة السيد المدير (17744): معلومية ثابتة؛ باقي الأفرع كما هي
      final forcedType = RealApiMapper.normalizeNumericId(branch.branchCode) ==
                  '17744' ||
              branch.branchCode == '17744'
          ? 0
          : branch.distributionType;
      final updatedBranch = branch.copyWith(
        distributionType: forcedType,
      );

      // Update in main list
      final index =
          branches.indexWhere((b) => b.branchCode == branch.branchCode);
      if (index != -1) {
        branches[index] = updatedBranch;
      }

      // Update in selected list
      final selectedIndex =
          selectedBranches.indexWhere((b) => b.branchCode == branch.branchCode);
      if (selectedIndex != -1) {
        selectedBranches[selectedIndex] = updatedBranch;
      }

      // Sync with related officer (branch head)
      await _syncBranchWithOfficer(updatedBranch);

      // Force refresh
      branches.refresh();
      selectedBranches.refresh();
    } catch (e) {}
  }

  // Helper method to synchronize branch with its related officer
  Future<void> _syncBranchWithOfficer(BranchModel branch) async {
    try {
      // Find the officer who is the branch head
      final branchHeadOfficer = officers.firstWhere(
        (o) => o.officerNid == branch.branchHeadNid,
        orElse: () => OfficerModel(
          rankName: '',
          officerName: '',
          officerNid: '',
        ),
      );

      if (branchHeadOfficer.officerNid.isNotEmpty) {
        // Update the officer with the same distribution type
        final updatedOfficer = branchHeadOfficer.copyWith(
          distributionType: branch.distributionType,
        );

        // Update in main officers list
        final officerIndex = officers
            .indexWhere((o) => o.officerNid == branchHeadOfficer.officerNid);
        if (officerIndex != -1) {
          officers[officerIndex] = updatedOfficer;
        }

        // Update in selected officers list if present
        final selectedOfficerIndex = selectedOfficers
            .indexWhere((o) => o.officerNid == branchHeadOfficer.officerNid);
        if (selectedOfficerIndex != -1) {
          selectedOfficers[selectedOfficerIndex] = updatedOfficer;
        }

        // Force refresh officers lists
        officers.refresh();
        selectedOfficers.refresh();
      }
    } catch (e) {}
  }

  // Helper method to synchronize officer with its related branch
  Future<void> _syncOfficerWithBranch(OfficerModel officer) async {
    try {
      // Find the branch where this officer is the branch head
      final relatedBranch = branches.firstWhere(
        (b) => b.branchHeadNid == officer.officerNid,
        orElse: () => BranchModel(
          isMainBranch: 0,
          branchName: '',
          branchCode: '',
          branchHeadNid: '',
        ),
      );

      if (relatedBranch.branchCode.isNotEmpty) {
        // Update the branch with the same distribution type
        final updatedBranch = relatedBranch.copyWith(
          distributionType: officer.distributionType,
        );

        // Update in main branches list
        final branchIndex = branches
            .indexWhere((b) => b.branchCode == relatedBranch.branchCode);
        if (branchIndex != -1) {
          branches[branchIndex] = updatedBranch;
        }

        // Update in selected branches list if present
        final selectedBranchIndex = selectedBranches
            .indexWhere((b) => b.branchCode == relatedBranch.branchCode);
        if (selectedBranchIndex != -1) {
          selectedBranches[selectedBranchIndex] = updatedBranch;
        }

        // Force refresh branches lists
        branches.refresh();
        selectedBranches.refresh();
      }
    } catch (e) {}
  }

  // Method to update distribution type for both officers and branches with synchronization
  void updateDistributionType(dynamic item, int distributionType) {
    if (item is OfficerModel) {
      // Handle officer
      final index = officers.indexWhere((o) => o.officerNid == item.officerNid);
      if (index != -1) {
        final updatedOfficer =
            officers[index].copyWith(distributionType: distributionType);
        officers[index] = updatedOfficer;

        // If this officer is in selectedOfficers, update that too
        final selectedIndex =
            selectedOfficers.indexWhere((o) => o.officerNid == item.officerNid);
        if (selectedIndex != -1) {
          selectedOfficers[selectedIndex] = updatedOfficer;
        }

        // Sync with related branch
        _syncOfficerWithBranch(updatedOfficer);

        // Force refresh both lists
        officers.refresh();
        selectedOfficers.refresh();
      }
    } else if (item is BranchModel) {
      // Handle branch
      final index = branches.indexWhere((b) => b.branchCode == item.branchCode);
      if (index != -1) {
        final updatedBranch = branches[index]
            .copyWith(distributionType: distributionType);
        branches[index] = updatedBranch;

        // If this branch is in selectedBranches, update that too
        final selectedIndex =
            selectedBranches.indexWhere((b) => b.branchCode == item.branchCode);
        if (selectedIndex != -1) {
          selectedBranches[selectedIndex] = updatedBranch;
        }

        // Sync with related officer
        _syncBranchWithOfficer(updatedBranch);

        // Force refresh both lists
        branches.refresh();
        selectedBranches.refresh();
      }
    }
  }

  void _reorderOfficersList(List<OfficerModel> officersList) {
    try {
      // Ensure we create new lists to avoid reference issues
      final selectedItems = officersList.where((o) => o.isSelected).toList();
      final unselectedItems = officersList.where((o) => !o.isSelected).toList();

      // Log the first few selected officers for debugging
      if (selectedItems.isNotEmpty) {
        for (int i = 0;
            i < (selectedItems.length > 3 ? 3 : selectedItems.length);
            i++) {}
      }

      // Verify selection status before updating
      for (int i = 0; i < selectedItems.length; i++) {
        if (!selectedItems[i].isSelected) {
          // Fix the selection state if needed
          selectedItems[i] = selectedItems[i].copyWith(isSelected: true);
        }
      }

      // Create a completely new list to trigger reactivity
      final newList = [...selectedItems, ...unselectedItems];

      // Verify the final order
      if (newList.isNotEmpty && selectedItems.isNotEmpty) {
        // Verify correct ordering
        for (int i = 0; i < selectedItems.length; i++) {
          if (!newList[i].isSelected) {}
        }
      }

      // Assign to the observable to trigger UI update
      officers.assignAll(newList);

      // Update selectedOfficers list to match
      selectedOfficers.assignAll(selectedItems);

      // Ensure the selection state is properly updated in the UI
      update();
    } catch (e) {}
  }

  Future<void> loadBranches({bool clearPreviousSelections = false}) async {
    // Store previously selected branch codes to maintain selection state
    final selectedBranchCodes =
        selectedBranches.map((b) => b.branchCode).toList();

    // تحديد مصدر البيانات: cache (mock/online) أو SQLite (offline)
    // لا فلترة بفرع المستخدم — 17744 يُستبعد للمدير فقط (مش النائب).
    final cache = DefinitionCache.instance;
    late List<Map<dynamic, dynamic>> rawBranches;

    if (cache.hasData) {
      rawBranches = List<Map<dynamic, dynamic>>.from(cache.branches);
    } else {
      rawBranches = await _db.readData('SELECT * FROM branches');
    }

    print(
        '🌿 [loadBranches] مصدر=${cache.hasData ? "cache" : "SQLite"}');

    await Future.value(rawBranches).then((value) {
      print('🌿 [loadBranches] نتيجة: ${value.length} فرع → ${value.map((e) => e['branch_name']).toList()}');
      final branchesList = value.map((e) => BranchModel.fromMap(e)).toList();
      if (managerLevel.value == '1') {
        branchesList.removeWhere((b) => b.branchCode == "17744");
      }
      // Restore selection state for previously selected branches
      if (selectedBranchCodes.isNotEmpty) {
        for (var i = 0; i < branchesList.length; i++) {
          if (selectedBranchCodes.contains(branchesList[i].branchCode)) {
            final prev = selectedBranches.firstWhereOrNull(
                (b) => b.branchCode == branchesList[i].branchCode);
            branchesList[i] = branchesList[i].copyWith(
              isSelected: true,
              distributionType: prev?.distributionType ??
                  branchesList[i].distributionType,
              isFromManager:
                  prev?.isFromManager ?? branchesList[i].isFromManager,
              isFromDeputy: prev?.isFromDeputy ?? branchesList[i].isFromDeputy,
            );
          }
        }
      }

      // First separate selected and unselected branches
      final selectedItems = branchesList.where((b) => b.isSelected).toList();
      final unselectedItems = branchesList.where((b) => !b.isSelected).toList();

      // If there are selected branches from the previous state,
      // try to preserve their order
      List<BranchModel> orderedSelectedItems = [];
      if (selectedBranches.isNotEmpty) {
        // Create a map of branch codes to their positions in the previous list
        final oldOrder = Map<String, int>.fromEntries(selectedBranches
            .asMap()
            .entries
            .map((e) => MapEntry(e.value.branchCode, e.key)));

        // Sort selected items based on their previous order
        orderedSelectedItems = List.from(selectedItems);
        orderedSelectedItems.sort((a, b) {
          final posA = oldOrder[a.branchCode] ?? 999;
          final posB = oldOrder[b.branchCode] ?? 999;
          return posA.compareTo(posB);
        });
      } else {
        // If there was no previous order, just use the unsorted list
        orderedSelectedItems = selectedItems;
      }

      // Create a completely new list with selected items first
      final sortedList = [...orderedSelectedItems, ...unselectedItems];

      // Verify the order
      if (sortedList.isNotEmpty) {
        for (int i = 0; i < orderedSelectedItems.length; i++) {
          if (!sortedList[i].isSelected) {}
        }

        for (int i = orderedSelectedItems.length; i < sortedList.length; i++) {
          if (sortedList[i].isSelected) {}
        }
      }

      // Update the main list with selected items first
      branches.assignAll(sortedList);

      // Update selectedBranches list to match the order
      selectedBranches.assignAll(orderedSelectedItems);

      // Log the first few selected branches for debugging
      if (orderedSelectedItems.isNotEmpty) {
        for (int i = 0;
            i <
                (orderedSelectedItems.length > 3
                    ? 3
                    : orderedSelectedItems.length);
            i++) {}
      }

      // Clear previous selections if requested
      if (clearPreviousSelections) {
        for (var branch in branches) {
          branch.isSelected = false;
        }
        selectedBranches.clear();
      }

      // Force UI update
      update();
    });
  }

  void toggleBranchSelection(BranchModel branch) async {
    try {
      if (branches.isEmpty) {
        await loadBranches(); // Ensure branches are loaded before toggling
      }

      final index =
          branches.indexWhere((b) => b.branchCode == branch.branchCode);

      if (index != -1) {
        // Create a new instance with the updated selection state
        final updatedBranch =
            branches[index].copyWith(isSelected: !branches[index].isSelected);

        // If this branch is being selected (not deselected)
        if (updatedBranch.isSelected) {
          // First update the selection state in the list
          final updatedList = List<BranchModel>.from(branches);
          updatedList[index] = updatedBranch;

          // Add to selectedBranches if not already there
          if (!selectedBranches
              .any((b) => b.branchCode == updatedBranch.branchCode)) {
            selectedBranches.add(updatedBranch);
          }

          // Automatically select officers who have the branch head NID
          await _selectBranchHeadOfficers(updatedBranch.branchHeadNid);

          // Auto-set distribution type and end date for the branch
          await _autoSetBranchDistributionSettings(updatedBranch);

          // Create a completely new list with this branch at the top of the selected items
          final otherSelectedItems = updatedList
              .where((b) =>
                  b.isSelected && b.branchCode != updatedBranch.branchCode)
              .toList();
          final unselectedItems =
              updatedList.where((b) => !b.isSelected).toList();

          // Create the final ordered list with the newly selected branch at the top
          final newList = [
            updatedBranch,
            ...otherSelectedItems,
            ...unselectedItems
          ];

          // Update the observable list
          branches.assignAll(newList);

          // Update selectedBranches to match the new order
          selectedBranches.assignAll([updatedBranch, ...otherSelectedItems]);
        } else {
          // This is a deselection, so just update and reorder normally
          final updatedList = List<BranchModel>.from(branches);
          updatedList[index] = updatedBranch;

          // Remove from selectedBranches
          selectedBranches
              .removeWhere((b) => b.branchCode == updatedBranch.branchCode);
          // Automatically deselect officers who have the branch head NID
          await _deselectBranchHeadOfficers(updatedBranch.branchHeadNid);
          await _deselectOfficersOnBranch(updatedBranch.branchCode);

          // Reorder the list normally
          _reorderBranchesList(updatedList);
        }

        // Verify that reordering worked correctly
        if (branches.isNotEmpty && updatedBranch.isSelected) {
          // The branch should now be at the top of the list
          final newIndex = branches
              .indexWhere((b) => b.branchCode == updatedBranch.branchCode);
          if (newIndex != 0) {
            // Force update the list again to make sure
            final allSelected = branches.where((b) => b.isSelected).toList();
            final allUnselected = branches.where((b) => !b.isSelected).toList();

            // Move this branch to the top of the selected items
            allSelected
                .removeWhere((b) => b.branchCode == updatedBranch.branchCode);

            // Create the final ordered list with the newly selected branch at the top
            final fixedList = [updatedBranch, ...allSelected, ...allUnselected];
            branches.assignAll(fixedList);
          }
        }

        // Force UI update
        update();
        // Refresh the lists to ensure Obx detects the changes
        branches.refresh();
        selectedBranches.refresh();
      } else {}
    } catch (e) {}
  }

  // Helper method to select officers who have the branch head NID
  Future<void> _selectBranchHeadOfficers(String branchHeadNid) async {
    try {
      final headNid = RealApiMapper.normalizeNumericId(branchHeadNid);
      if (headNid.isEmpty) return;

      final officersToSelect = officers
          .where(
            (o) => RealApiMapper.normalizeNumericId(o.officerNid) == headNid,
          )
          .toList();

      if (officersToSelect.isNotEmpty) {
        for (var officer in officersToSelect) {
          if (!officer.isSelected) {
            final index = officers.indexWhere(
              (o) =>
                  RealApiMapper.normalizeNumericId(o.officerNid) == headNid,
            );
            if (index != -1) {
              final updatedOfficer = officers[index].copyWith(isSelected: true);
              officers[index] = updatedOfficer;

              if (!selectedOfficers.any(
                (o) =>
                    RealApiMapper.normalizeNumericId(o.officerNid) == headNid,
              )) {
                selectedOfficers.add(updatedOfficer);
              }

              await _autoSetOfficerDistributionSettings(updatedOfficer);
            }
          }
        }

        _reorderOfficersList(officers.toList());
      }
    } catch (e) {}
  }

  /// بعد تحميل توزيعات الأفرع: علّم رؤساءها في واجهة الضباط (سايكل العرض)
  /// قبل أخذ لقطة المقارنة — مش كتأشيرة شخصية جديدة.
  Future<void> _selectBranchHeadsForSelectedBranches() async {
    final headNids = <String>{};
    for (final b in selectedBranches) {
      final h = RealApiMapper.normalizeNumericId(b.branchHeadNid);
      if (h.isNotEmpty) headNids.add(h);
    }
    for (final b in branches.where((x) => x.isSelected)) {
      final h = RealApiMapper.normalizeNumericId(b.branchHeadNid);
      if (h.isNotEmpty) headNids.add(h);
    }
    for (final h in headNids) {
      await _selectBranchHeadOfficers(h);
    }
  }

  /// رئيس فرع لفرع محدد حاليًا — عرض مرتبط بالفرع، مش توزيعة شخص منفصلة.
  bool _isImplicitHeadOfSelectedBranch(OfficerModel officer) {
    final nid = RealApiMapper.normalizeNumericId(officer.officerNid);
    if (nid.isEmpty) return false;
    bool matches(BranchModel b) =>
        RealApiMapper.normalizeNumericId(b.branchHeadNid) == nid;
    return selectedBranches.any(matches) ||
        branches.where((b) => b.isSelected).any(matches);
  }

  Set<String> _headNidsOfSelectedBranches() {
    final heads = <String>{};
    void addFrom(BranchModel b) {
      final h = RealApiMapper.normalizeNumericId(b.branchHeadNid);
      if (h.isNotEmpty) heads.add(h);
    }

    for (final b in selectedBranches) {
      addFrom(b);
    }
    for (final b in branches.where((x) => x.isSelected)) {
      addFrom(b);
    }
    return heads;
  }

  Set<String> _personalOfficerNids(Set<String> allSelected) =>
      allSelected.difference(_headNidsOfSelectedBranches());

  Future<void> _refreshOwnBranchCode() async {
    final code = await _commanderDeptCode();
    _ownBranchCodeNorm = RealApiMapper.normalizeNumericId(code);
  }

  Set<String> _branchCodesExcludingOwn(Set<String> codes) {
    if (_ownBranchCodeNorm.isEmpty) return codes;
    return codes.where((c) => c != _ownBranchCodeNorm).toSet();
  }

  // Helper method to deselect officers who have the branch head NID
  Future<void> _deselectBranchHeadOfficers(String branchHeadNid) async {
    try {
      // Find officers who have this NID
      final officersToDeselect =
          officers.where((o) => o.officerNid == branchHeadNid).toList();

      if (officersToDeselect.isNotEmpty) {
        for (var officer in officersToDeselect) {
          if (officer.isSelected) {
            // Update the officer selection state
            final index =
                officers.indexWhere((o) => o.officerNid == officer.officerNid);
            if (index != -1) {
              final updatedOfficer =
                  officers[index].copyWith(isSelected: false);
              officers[index] = updatedOfficer;

              // Remove from selectedOfficers
              selectedOfficers
                  .removeWhere((o) => o.officerNid == officer.officerNid);
            }
          }
        }

        // Reorder the officers list to put selected officers at the top
        _reorderOfficersList(officers.toList());
      } else {}
    } catch (e) {}
  }

  void _reorderBranchesList(List<BranchModel> branchesList) {
    try {
      // Ensure we create new lists to avoid reference issues
      final selectedItems = branchesList.where((b) => b.isSelected).toList();
      final unselectedItems = branchesList.where((b) => !b.isSelected).toList();

      // Verify selection status before updating
      for (int i = 0; i < selectedItems.length; i++) {
        if (!selectedItems[i].isSelected) {
          // Fix the selection state if needed
          selectedItems[i] = selectedItems[i].copyWith(isSelected: true);
        }
      }

      // Create a completely new list to trigger reactivity
      final newList = [...selectedItems, ...unselectedItems];

      // Verify the final order
      if (newList.isNotEmpty && selectedItems.isNotEmpty) {
        // Verify correct ordering
        for (int i = 0; i < selectedItems.length; i++) {
          if (!newList[i].isSelected) {}
        }
      }

      // Assign to the observable to trigger UI update
      branches.assignAll(newList);

      // Update the selectedBranches list to match
      selectedBranches.assignAll(selectedItems);

      // Ensure the selection state is properly updated in the UI
      update();
      // Refresh the lists to ensure Obx detects the changes
      branches.refresh();
      selectedBranches.refresh();
    } catch (e) {}
  }

  Future<void> searchOfficersAndBranches(String query) async {
    // Update the search query for highlighting in the UI
    searchQuery.value = query.trim();

    if (query.trim().isEmpty) {
      // If query is empty, reset to show all officers and branches
      // await loadOfficers();
      // await loadBranches();
      // Separate selected and unselected items
      final selectedItems = officers.where((o) => o.isSelected).toList();
      final unselectedItems = officers.where((o) => !o.isSelected).toList();

      // Create new list with selected items first
      final newList = [...selectedItems, ...unselectedItems];
      officers.assignAll(newList);

      // Do the same for branches
      final selectedBranchItems = branches.where((b) => b.isSelected).toList();
      final unselectedBranchItems =
          branches.where((b) => !b.isSelected).toList();
      branches.assignAll([...selectedBranchItems, ...unselectedBranchItems]);

      // Update the selected lists
      selectedOfficers.assignAll(selectedItems);
      selectedBranches.assignAll(selectedBranchItems);

      // Refresh to ensure UI updates
      update();
      officers.refresh();
      branches.refresh();
      selectedOfficers.refresh();
      selectedBranches.refresh();
      return;
    }

    // Store previously selected officer and branch data (including distribution types)
    final selectedOfficerData = Map<String, Map<String, dynamic>>.fromEntries(
        selectedOfficers.map((o) => MapEntry(o.officerNid, {
              'isSelected': o.isSelected,
              'distributionType': o.distributionType,
              'distributionNote': o.distributionNote,
              'assignmentEndDate': o.assignmentEndDate,
            })));

    final selectedBranchData = Map<String, Map<String, dynamic>>.fromEntries(
        selectedBranches.map((b) => MapEntry(b.branchCode, {
              'isSelected': b.isSelected,
              'distributionType': b.distributionType,
            })));

    // Filter officers
    await _db.readData("SELECT * FROM officers").then((value) {
      final allOfficers = value.map((e) => OfficerModel.fromMap(e)).toList();

      // Filter officers based on search query, but always include previously selected officers
      final filteredOfficers = allOfficers.where((officer) {
        final matchesSearch =
            officer.officerName.toLowerCase().contains(query.toLowerCase()) ||
                (officer.branchName != null &&
                    officer.branchName!
                        .toLowerCase()
                        .contains(query.toLowerCase()));

        // Include if it matches search OR if it was previously selected
        final wasPreviouslySelected =
            selectedOfficerData.containsKey(officer.officerNid);
        return matchesSearch || wasPreviouslySelected;
      }).toList();

      // Restore selection state and distribution types
      for (var i = 0; i < filteredOfficers.length; i++) {
        if (selectedOfficerData.containsKey(filteredOfficers[i].officerNid)) {
          final preservedData =
              selectedOfficerData[filteredOfficers[i].officerNid]!;
          filteredOfficers[i] = filteredOfficers[i].copyWith(
            isSelected: preservedData['isSelected'] ?? false,
            distributionType: preservedData['distributionType'] ?? 0,
            distributionNote: preservedData['distributionNote'],
            assignmentEndDate: preservedData['assignmentEndDate'],
          );
        }
      }

      // Sort and reorder - prioritize search results over previously selected items
      final searchResultOfficers = filteredOfficers.where((o) {
        final matchesSearch =
            o.officerName.toLowerCase().contains(query.toLowerCase()) ||
                (o.branchName != null &&
                    o.branchName!.toLowerCase().contains(query.toLowerCase()));
        return matchesSearch;
      }).toList();

      final previouslySelectedOfficers = filteredOfficers.where((o) {
        final matchesSearch =
            o.officerName.toLowerCase().contains(query.toLowerCase()) ||
                (o.branchName != null &&
                    o.branchName!.toLowerCase().contains(query.toLowerCase()));
        return !matchesSearch && o.isSelected;
      }).toList();

      // Sort search results by rank
      searchResultOfficers.sort((a, b) => compareRanks(a.rankName, b.rankName));
      // Sort previously selected items by rank
      previouslySelectedOfficers
          .sort((a, b) => compareRanks(a.rankName, b.rankName));

      // Create final sorted list: search results first, then previously selected items
      final sortedOfficerList = [
        ...searchResultOfficers,
        ...previouslySelectedOfficers
      ];

      // Update the list
      officers.assignAll(sortedOfficerList);

      // Update selectedOfficers list to match all selected items
      final allSelectedOfficers = [
        ...searchResultOfficers.where((o) => o.isSelected),
        ...previouslySelectedOfficers
      ];
      selectedOfficers.assignAll(allSelectedOfficers);

      // Log some selected officers for debugging
      if (allSelectedOfficers.isNotEmpty) {
        for (int i = 0;
            i <
                (allSelectedOfficers.length > 3
                    ? 3
                    : allSelectedOfficers.length);
            i++) {}
      }
    });

    // Filter branches
    await _db.readData("SELECT * FROM branches").then((value) {
      final allBranches = value.map((e) => BranchModel.fromMap(e)).toList();

      // Filter branches based on search query, but always include previously selected branches
      final filteredBranches = allBranches.where((branch) {
        final matchesSearch =
            branch.branchName.toLowerCase().contains(query.toLowerCase());

        // Include if it matches search OR if it was previously selected
        final wasPreviouslySelected =
            selectedBranchData.containsKey(branch.branchCode);
        return matchesSearch || wasPreviouslySelected;
      }).toList();

      // Restore selection state and distribution types
      for (var i = 0; i < filteredBranches.length; i++) {
        if (selectedBranchData.containsKey(filteredBranches[i].branchCode)) {
          final preservedData =
              selectedBranchData[filteredBranches[i].branchCode]!;
          filteredBranches[i] = filteredBranches[i].copyWith(
            isSelected: preservedData['isSelected'] ?? false,
            distributionType: preservedData['distributionType'] ?? 0,
          );
        }
      }

      // Sort and reorder - prioritize search results over previously selected items
      final searchResultBranches = filteredBranches.where((b) {
        final matchesSearch =
            b.branchName.toLowerCase().contains(query.toLowerCase());
        return matchesSearch;
      }).toList();

      final previouslySelectedBranches = filteredBranches.where((b) {
        final matchesSearch =
            b.branchName.toLowerCase().contains(query.toLowerCase());
        return !matchesSearch && b.isSelected;
      }).toList();

      // Create final sorted list: search results first, then previously selected items
      final sortedBranchList = [
        ...searchResultBranches,
        ...previouslySelectedBranches
      ];

      // Update the list
      branches.assignAll(sortedBranchList);

      // Update selectedBranches list to match all selected items
      final allSelectedBranches = [
        ...searchResultBranches.where((b) => b.isSelected),
        ...previouslySelectedBranches
      ];
      selectedBranches.assignAll(allSelectedBranches);

      // Log some selected branches for debugging
      if (allSelectedBranches.isNotEmpty) {
        for (int i = 0;
            i <
                (allSelectedBranches.length > 3
                    ? 3
                    : allSelectedBranches.length);
            i++) {}
      }
    });

    // Force UI update
    update();
    // Refresh the lists to ensure Obx detects the changes
    officers.refresh();
    branches.refresh();
    selectedOfficers.refresh();
    selectedBranches.refresh();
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

    SyncResponseLogger.logRelatedForDocument(
      inbox: 'WARED-OPEN',
      parentDocId: parentDocId,
      relatedRows: relatedDocument.toList(),
    );

    if (relatedDocument.isEmpty) {
      relatedDocuments = [].obs;
      debugPrint('[WARED-OPEN] لا يوجد إيماء في SQLite للمكاتبة $parentDocId');
      return;
    }

    // Loop through all related documents and collect their files
    List<Map<String, dynamic>> allRelatedFiles = [];

    for (var doc in relatedDocument) {
      final relatedDocId = doc['document_id']?.toString() ?? '';
      if (relatedDocId.isNotEmpty) {
        final downloaded = await DocumentFileService.instance.ensureDocumentFile(
          docId: relatedDocId,
          filesTable: _filesTable,
          storagePrefKey: _scope.storagePrefKey,
        );
        debugPrint(
          '[WARED-OPEN] GETFILES للإيماء $relatedDocId → ${downloaded ? "نجح" : "فشل"}',
        );
      }

      final relatedFiles = await _db.readData(
          "SELECT * FROM $_filesTable WHERE document_id = '$relatedDocId' AND file_type = 0");

      if (relatedFiles.isNotEmpty) {
        // Convert the database result to the correct type
        final convertedFiles = relatedFiles
            .map<Map<String, dynamic>>(
                (e) => e.map((key, value) => MapEntry(key.toString(), value)))
            .toList();
        allRelatedFiles.addAll(convertedFiles);
      } else {
        debugPrint(
          '[WARED-OPEN] لا ملف file_type=0 للإيماء $relatedDocId بعد التحميل',
        );
      }
    }

    if (allRelatedFiles.isNotEmpty) {
      relatedDocuments.value = allRelatedFiles;
      debugPrint(
        '[WARED-OPEN] عرض ${allRelatedFiles.length} ملف إيماء للمكاتبة $parentDocId',
      );
    } else {
      relatedDocuments = [].obs;
      debugPrint(
        '[WARED-OPEN] إيماء موجود في SQLite لكن لا ملفات للعرض — $parentDocId',
      );
    }
  }

  void showOfficerComments(OfficerModel officer) {
    final initialComment = officer.distributionNote ?? "";

    showCommentDialog(
      title: isReadOnly
          ? "عرض تكليف ${officer.rankName} / ${officer.officerName}"
          : "تكليف ${officer.rankName} / ${officer.officerName}",
      initialComment: initialComment,
      isReadOnly: isReadOnly,
      onSave: (newComment) {
        if (isReadOnly) return;
        // Find the officer in the list and update the comment
        final index =
            officers.indexWhere((o) => o.officerNid == officer.officerNid);
        if (index != -1) {
          final updatedOfficer =
              officers[index].copyWith(distributionNote: newComment);
          officers[index] = updatedOfficer;

          // If this officer is in selectedOfficers, update that too
          final selectedIndex = selectedOfficers
              .indexWhere((o) => o.officerNid == officer.officerNid);
          if (selectedIndex != -1) {
            selectedOfficers[selectedIndex] = updatedOfficer;
          }

          // Force refresh both lists to ensure UI updates
          officers.refresh();
          selectedOfficers.refresh();
        }
      },
    );
  }

  void updateAssignmentEndDate(dynamic item, String endDate) {
    if (item is OfficerModel) {
      // Handle officer
      final index = officers.indexWhere((o) => o.officerNid == item.officerNid);
      if (index != -1) {
        final updatedOfficer =
            officers[index].copyWith(assignmentEndDate: endDate);
        officers[index] = updatedOfficer;

        // If this officer is in selectedOfficers, update that too
        final selectedIndex =
            selectedOfficers.indexWhere((o) => o.officerNid == item.officerNid);
        if (selectedIndex != -1) {
          selectedOfficers[selectedIndex] = updatedOfficer;
        }

        // Sync with related branch
        _syncOfficerWithBranch(updatedOfficer);

        // Force refresh both lists
        officers.refresh();
        selectedOfficers.refresh();
      }
    } else if (item is BranchModel) {
      // Branches don't support assignment end dates - removed as per requirements
    }
  }

  String _distPersonNid(dynamic value) =>
      RealApiMapper.normalizeNumericId(value);

  /// هل person_nid هو رئيس الفرع TO_DEP؟
  bool _isBranchHeadPerson(Map dist) {
    final branchCode = dist['branch_code']?.toString() ?? '';
    if (branchCode.isEmpty) return false;
    final personNid = _distPersonNid(dist['person_nid']);
    if (personNid.isEmpty) return true;
    final branchIndex = branches.indexWhere(
      (b) =>
          RealApiMapper.normalizeNumericId(b.branchCode) ==
              RealApiMapper.normalizeNumericId(branchCode) ||
          b.branchCode == branchCode,
    );
    if (branchIndex == -1) return false;
    final headNid =
        RealApiMapper.normalizeNumericId(branches[branchIndex].branchHeadNid);
    return headNid.isNotEmpty && headNid == personNid;
  }

  /// سطر فيه شخص معروف في قائمة الضباط (بما فيهم رئيس الفرع).
  bool _isOfficerDistributionRow(Map dist) {
    final personNid = _distPersonNid(dist['person_nid']);
    if (personNid.isEmpty) return false;
    return officers.any(
      (o) => RealApiMapper.normalizeNumericId(o.officerNid) == personNid,
    );
  }

  /// سطر توزيع فرع — علامة صريحة، أو فارغ، أو رئيس الفرع، أو ليس ضابطًا معروفًا.
  bool _isBranchDistributionRow(Map dist) {
    final note = dist['distribution_note']?.toString().trim() ?? '';
    if (note == _branchDistMarker) return true;
    if (_isBranchHeadPerson(dist)) return true;

    final branchCode = dist['branch_code']?.toString() ?? '';
    if (branchCode.isEmpty) return false;
    final branchIndex = branches.indexWhere(
      (b) =>
          RealApiMapper.normalizeNumericId(b.branchCode) ==
              RealApiMapper.normalizeNumericId(branchCode) ||
          b.branchCode == branchCode,
    );
    if (branchIndex == -1) return false;
    final personNid = _distPersonNid(dist['person_nid']);
    if (personNid.isEmpty) return true;
    return !officers.any(
      (o) => RealApiMapper.normalizeNumericId(o.officerNid) == personNid,
    );
  }

  Map<String, dynamic> _findBranchDistributionRecord(
    List<Map> records,
    String branchCode,
  ) {
    final normCode = RealApiMapper.normalizeNumericId(branchCode);
    final branchIndex = branches.indexWhere(
      (b) =>
          RealApiMapper.normalizeNumericId(b.branchCode) == normCode ||
          b.branchCode == branchCode,
    );
    final headNid = branchIndex != -1
        ? RealApiMapper.normalizeNumericId(branches[branchIndex].branchHeadNid)
        : '';
    for (final record in records) {
      final recCode = record['branch_code']?.toString() ?? '';
      if (recCode != branchCode &&
          RealApiMapper.normalizeNumericId(recCode) != normCode) {
        continue;
      }
      final note = record['distribution_note']?.toString().trim() ?? '';
      if (note == _branchDistMarker) {
        return Map<String, dynamic>.from(record);
      }
      final personNid = _distPersonNid(record['person_nid']);
      if (personNid.isEmpty || personNid == headNid) {
        return Map<String, dynamic>.from(record);
      }
      final isOfficer = officers.any(
        (o) =>
            RealApiMapper.normalizeNumericId(o.officerNid) == personNid &&
            personNid != headNid,
      );
      if (!isOfficer) return Map<String, dynamic>.from(record);
    }
    return <String, dynamic>{};
  }

  /// عند إلغاء فرع: إلغاء كل الضباط التابعين له.
  Future<void> _deselectOfficersOnBranch(String branchCode) async {
    try {
      var changed = false;
      for (var i = 0; i < officers.length; i++) {
        final o = officers[i];
        if (o.branchCode == branchCode && o.isSelected) {
          officers[i] = o.copyWith(isSelected: false);
          selectedOfficers.removeWhere((x) => x.officerNid == o.officerNid);
          changed = true;
        }
      }
      if (changed) {
        _reorderOfficersList(officers.toList());
      }
    } catch (e) {}
  }

  /// قبل الحفظ: لا يُحفظ ضابط على فرع غير محدد.
  void _pruneOfficersOutsideSelectedBranches() {
    final selectedCodes =
        branches.where((b) => b.isSelected).map((b) => b.branchCode).toSet();
    for (var i = 0; i < officers.length; i++) {
      final o = officers[i];
      final code = o.branchCode ?? '';
      if (o.isSelected && code.isNotEmpty && !selectedCodes.contains(code)) {
        officers[i] = o.copyWith(isSelected: false);
      }
    }
    selectedOfficers.assignAll(officers.where((o) => o.isSelected));
  }

  Future<void> loadDocumentDistributions() async {
    // دائمًا نعيد الملء من DB — early return كان يخلي الديالوج يعرض تحديد ناقص.
    selectedOfficers.clear();
    selectedBranches.clear();
    for (var i = 0; i < officers.length; i++) {
      if (officers[i].isSelected) {
        officers[i] = officers[i].copyWith(isSelected: false);
      }
    }
    for (var i = 0; i < branches.length; i++) {
      if (branches[i].isSelected) {
        branches[i] = branches[i].copyWith(isSelected: false);
      }
    }

    await _refreshOwnBranchCode();

    // Load officers and branches without clearing previous selections
    await loadOfficers(clearPreviousSelections: false);
    await loadBranches(clearPreviousSelections: false);

    // Now load the distribution data for the current document
    try {
      final documentId = documents[currentDocumentIndex.value].documentId;
      final escId = documentId.replaceAll("'", "''");
      // 17744 يُتجاهل عند التحميل للمدير فقط؛ النائب يشوفه عادي.
      final excludeManagerGroup = managerLevel.value == '1';
      final allDistributions = await _db.readData(
        excludeManagerGroup
            ? "SELECT * FROM $_distributionsTable WHERE document_id = '$escId' "
                "AND branch_code != '17744'"
            : "SELECT * FROM $_distributionsTable WHERE document_id = '$escId'",
      );

      final branchRows =
          allDistributions.where((d) => _isBranchDistributionRow(d)).toList();
      print(
          '📊 [loadDocumentDistributions] سجلات DB=${allDistributions.length} '
          'أفرع=${branchRows.length} ضباط=${allDistributions.length - branchRows.length}');

      // 1) سطور الفرع فقط → تبويب الأفرع (مش سطور الضباط)
      // عشان توزيعة ضابط محدد متتعلمش الفرع وتتسبب في إرسال لرئيس الفرع كمان
      for (final dist in branchRows) {
        final branchCode = dist['branch_code']?.toString() ?? '';
        if (branchCode.isEmpty) continue;
        final distributionType =
            _parseDistributionType(dist['distribution_type']);
        final isFromManager = dist['is_from_manager']?.toString() ?? '0.0';
        final isFromDeputy = dist['is_from_deputy']?.toString() ?? '0.0';
        print(
            '   📌 فرع TO_DEP=$branchCode MAIN_FLAG=$distributionType '
            'from_mgr=$isFromManager from_deputy=$isFromDeputy');
        _applyDistributionToBranchCode(
          branchCode: branchCode,
          distributionType: distributionType,
          isFromManager: isFromManager,
          isFromDeputy: isFromDeputy,
        );
      }
      _reorderBranchesList(branches.toList());

      // 2) كل شخص معروف في قائمة الضباط يتحدد — بما فيهم رؤساء الأفرع
      if (allDistributions.isNotEmpty) {
        final processedOfficerNids = <String>{};
        for (final dist in allDistributions) {
          if (!_isOfficerDistributionRow(dist)) continue;
          final personNid = _distPersonNid(dist['person_nid']);
          if (personNid.isEmpty || processedOfficerNids.contains(personNid)) {
            continue;
          }
          processedOfficerNids.add(personNid);

          final distributionType =
              _parseDistributionType(dist['distribution_type']);
          final distributionNote = dist['distribution_note'] ?? '';
          final assignmentEndDate = dist['assignment_end_date'];
          final isFromManager = dist['is_from_manager']?.toString() ?? '0.0';
          final isFromDeputy = dist['is_from_deputy']?.toString() ?? '0.0';

          final index = officers.indexWhere(
            (o) => RealApiMapper.normalizeNumericId(o.officerNid) == personNid,
          );
          if (index != -1) {
            officers[index] = officers[index].copyWith(
              isSelected: true,
              distributionType: distributionType,
              distributionNote: distributionNote,
              assignmentEndDate: assignmentEndDate,
              isFromManager: isFromManager,
              isFromDeputy: isFromDeputy,
            );
            if (!selectedOfficers.any(
              (o) =>
                  RealApiMapper.normalizeNumericId(o.officerNid) == personNid,
            )) {
              selectedOfficers.add(officers[index]);
            }
            // رئيس الفرع المبعوت شخصيًا → الفرع يظهر محدد في تبويب الأفرع
            _selectBranchIfOfficerIsHead(
              officers[index],
              distributionType: distributionType,
              isFromManager: isFromManager,
              isFromDeputy: isFromDeputy,
            );
          }
        }
        _reorderOfficersList(officers.toList());
      }

      // سايكل العرض: رؤساء الأفرع المحددة يظهروا في تبويب الضباط قبل اللقطة
      await _selectBranchHeadsForSelectedBranches();
      _captureDistributionPrimarySnapshot();
      update();
    } catch (e) {
      debugPrint('❌ [loadDocumentDistributions] $e');
    }
  }

  Future<void> saveDistribution() async {
    if (isReadOnly) return;
    try {
      print('🔄 [saveDistribution] بدء حفظ التوزيعات');

      // لا نشيل ضباط لأن فرعهم مش محدد — التوزيع للشخص مستقل عن تبويب الأفرع

      // Update selectedOfficers and selectedBranches from current selections
      final selectedOfficersInList =
          officers.where((o) => o.isSelected).toList();
      final selectedBranchesInList =
          branches.where((b) => b.isSelected).toList();

      print('   - Officers selected: ${selectedOfficersInList.length}');
      print('   - Branches selected: ${selectedBranchesInList.length}');
      for (var branch in selectedBranchesInList) {
        print(
            '      • ${branch.branchName} (is_from_manager=${branch.isFromManager}, is_from_deputy=${branch.isFromDeputy})');
      }

      // Update the observable lists
      selectedOfficers.clear();
      selectedOfficers.addAll(selectedOfficersInList);

      selectedBranches.clear();
      selectedBranches.addAll(selectedBranchesInList);

      final documentId = documents[currentDocumentIndex.value].documentId;
      if (_ownBranchCodeNorm.isEmpty) {
        await _refreshOwnBranchCode();
      }
      final changed = await _selectionChangedVsDb(documentId);
      final branchesChanged = changed.branches;
      final officersChanged = changed.officers;
      await _setDistributionActedFlag(documentId, acted: branchesChanged);

      if (!branchesChanged && !officersChanged) {
        print(
            'saveDistribution: تخطي إعادة الكتابة — لا تغيير مقابل DB '
            '(ownBranch=$_ownBranchCodeNorm)');
        return;
      }

      print(
        'saveDistribution: branchesChanged=$branchesChanged '
        'officersChanged=$officersChanged ownBranch=$_ownBranchCodeNorm',
      );

      // حفظ كل التوزيعات الموجودة (الأصلية والجديدة)
      final allExistingDistributions = await _db.readData(
          "SELECT * FROM $_distributionsTable WHERE document_id = '$documentId'");

      // حذف كل توزيعات المكاتبة (بما فيها سجلات API ذات is_main ≠ 1)
      await _db.deleteData(
          "DELETE FROM $_distributionsTable WHERE document_id = '$documentId'");

      // Save branch distributions - only save what's in selectedBranches
      print('🔄 حفظ التوزيعات (branches):');
      print('   - Total selectedBranches: ${selectedBranches.length}');
      print(
          '   - Total allExistingDistributions: ${allExistingDistributions.length}');

      for (var branch in selectedBranches) {
        print('   ✨ معالجة: ${branch.branchName} (${branch.branchCode})');

        // Check if this branch exists in original distributions (سطر فرع فقط)
        final existingDistribution = _findBranchDistributionRecord(
          allExistingDistributions,
          branch.branchCode,
        );

        print(
            '      existingDistribution.isEmpty: ${existingDistribution.isEmpty}');

        // استخدام القيم من branch object (قد تكون من المدير/النائب أو جديدة)
        final isFromManager = branch.isFromManager?.toString() ?? '0';
        final isFromDeputy = branch.isFromDeputy?.toString() ?? '0';
        // إحاطة السيد المدير (17744): معلومية ثابتة عند الحفظ المحلي
        final savedDistributionType =
            RealApiMapper.normalizeNumericId(branch.branchCode) == '17744' ||
                    branch.branchCode == '17744'
                ? 0
                : branch.distributionType;

        if (existingDistribution.isEmpty) {
          // توزيعة جديدة - حفظها بالقيم من branch object
          try {
            final branchHeadNid =
                await _branchHeadNidForCode(branch.branchCode);
            final personNidValue = branchHeadNid.isEmpty
                ? 'NULL'
                : "'${branchHeadNid.replaceAll("'", "''")}'";
            final insertQuery =
                "INSERT INTO $_distributionsTable (document_id, person_nid, branch_code, distribution_note, distribution_type, assignment_end_date, is_from_manager, is_from_deputy, is_main) VALUES ('$documentId', $personNidValue, '${branch.branchCode}', '$_branchDistMarker', '$savedDistributionType', '', '$isFromManager', '$isFromDeputy', '1')";
            print('      📝 SQL Query: $insertQuery');
            final result = await _db.insertData(insertQuery);
            print('      ✅ INSERT result: $result');
            print(
                '      ✅ تم حفظ توزيعة branch جديدة: ${branch.branchName} (is_from_manager=$isFromManager, is_from_deputy=$isFromDeputy)');
          } catch (e) {
            print('      ❌ ERROR في حفظ التوزيعة: $e');
          }
        } else {
          // توزيعة موجودة - نعيد حفظها مع الاحتفاظ بالتعديلات الجديدة
          try {
            final branchHeadNid =
                await _branchHeadNidForCode(branch.branchCode);
            final personNidValue = branchHeadNid.isEmpty
                ? 'NULL'
                : "'${branchHeadNid.replaceAll("'", "''")}'";
            final insertQuery =
                "INSERT INTO $_distributionsTable (document_id, person_nid, branch_code, distribution_note, distribution_type, assignment_end_date, is_from_manager, is_from_deputy, is_main) VALUES ('$documentId', $personNidValue, '${existingDistribution['branch_code']}', '$_branchDistMarker', '$savedDistributionType', '${existingDistribution['assignment_end_date']}', '${existingDistribution['is_from_manager']}', '${existingDistribution['is_from_deputy']}', '1')";
            await _db.insertData(insertQuery);
            print(
                '      ℹ️ تم إعادة حفظ توزيعة موجودة: ${branch.branchName} (distribution_type=$savedDistributionType, is_from_manager=${existingDistribution['is_from_manager']}, is_from_deputy=${existingDistribution['is_from_deputy']})');
          } catch (e) {
            print('      ❌ ERROR في إعادة حفظ التوزيعة: $e');
          }
        }
        print('   ✅ انتهى معالجة: ${branch.branchName}');
      }
      print('🏁 انتهى حفظ جميع التوزيعات');

      // Save officer distributions (شخصي فقط — مش رؤساء أفرع محددة كسايكل عرض)
      for (var officer in selectedOfficers) {
        if (_isImplicitHeadOfSelectedBranch(officer)) {
          print(
            '   ⏭ تخطي Officer رئيس فرع محدد (عرض فقط): '
            '${officer.officerName} (${officer.officerNid})',
          );
          continue;
        }
        print(
            '   ✨ معالجة Officer: ${officer.officerName} (${officer.officerNid})');

        final officerType =
            officer.distributionType ?? 1; // Default to معلومية if null
        final officerComment =
            officer.distributionNote?.replaceAll("'", "''") ??
                ""; // Escape single quotes

        // Handle assignment end date properly
        String assignmentEndDate;
        if (officer.assignmentEndDate == null ||
            officer.assignmentEndDate == "null" ||
            officer.assignmentEndDate!.isEmpty) {
          // Set default end date based on distribution type
          if (officerType == 1) {
            // اساسي
            assignmentEndDate =
                DateTime.now().add(const Duration(days: 30)).toString();
          } else {
            // معلومية
            assignmentEndDate =
                DateTime.now().add(const Duration(days: 7)).toString();
          }
        } else {
          assignmentEndDate = officer.assignmentEndDate!;
        }

        // Check if this officer exists in original distributions
        final existingDistribution = allExistingDistributions.firstWhere(
          (record) => record['person_nid'] == officer.officerNid,
          orElse: () => <String, dynamic>{},
        );

        // استخدام القيم من officer object (قد تكون من المدير/النائب أو جديدة)
        final isFromManager = officer.isFromManager?.toString() ?? '0';
        final isFromDeputy = officer.isFromDeputy?.toString() ?? '0';

        if (existingDistribution.isEmpty) {
          // Officer جديد - حفظه بالقيم من officer object
          try {
            final insertQuery =
                "INSERT INTO $_distributionsTable (document_id, person_nid, branch_code, distribution_note, distribution_type, assignment_end_date, is_from_manager, is_from_deputy, is_main) VALUES ('$documentId', '${officer.officerNid}', '${officer.branchCode}', '$officerComment', '$officerType', '$assignmentEndDate', '$isFromManager', '$isFromDeputy', '1')";
            await _db.insertData(insertQuery);
            print(
                '      ✅ تم حفظ officer جديد: ${officer.officerName} (is_from_manager=$isFromManager, is_from_deputy=$isFromDeputy)');
          } catch (e) {
            print('      ❌ ERROR في حفظ الـ officer: $e');
          }
        } else {
          // Officer موجود - نعيد حفظه بنفس البيانات القديمة مع تحديث البيانات الحالية
          try {
            final insertQuery =
                "INSERT INTO $_distributionsTable (document_id, person_nid, branch_code, distribution_note, distribution_type, assignment_end_date, is_from_manager, is_from_deputy, is_main) VALUES ('$documentId', '${officer.officerNid}', '${officer.branchCode}', '$officerComment', '$officerType', '$assignmentEndDate', '${existingDistribution['is_from_manager']}', '${existingDistribution['is_from_deputy']}', '1')";
            await _db.insertData(insertQuery);
            print(
                '      ℹ️ تم إعادة حفظ officer موجود: ${officer.officerName} (is_from_manager=${existingDistribution['is_from_manager']}, is_from_deputy=${existingDistribution['is_from_deputy']})');
          } catch (e) {
            print('      ❌ ERROR في إعادة حفظ الـ officer: $e');
          }
        }
      }

      // Verify that the data was saved correctly
      final verificationQuery = await _db.readData(
          "SELECT * FROM $_distributionsTable WHERE document_id = '$documentId'");
      for (var record in verificationQuery) {
        print("Record: ${record['branch_code']}");
      }

      // Update document counts after saving distribution
      _calculateDocumentCounts();

      await _db.updateData(
        "UPDATE $_documentsTable SET is_distributed = 1, is_changed = 1, "
        "server_synced_at = NULL, "
        "last_modified = '${DateTime.now().toLocal().add(const Duration(hours: 3))}' "
        "WHERE document_id = '$documentId'",
      );

    } catch (e) {
      print('❌❌❌ FATAL ERROR in saveDistribution: $e');
      print('Stack trace: $e');
    }
  }

  /// قبل الرفع للسيرفر:
  /// - لو التوزيعات موجودة في SQLite ومفيش تغيير عن الأساس → تخطّي (سريع).
  /// - لو الجدول فاضي وفيه تحديد، أو التوزيع اتغيّر في الواجهة → [saveDistribution].
  Future<void> ensureDistributionsFlushedForSync() async {
    if (isReadOnly || documents.isEmpty) return;

    final documentId = documents[currentDocumentIndex.value].documentId;
    final escId = documentId.replaceAll("'", "''");
    final countRows = await _db.readData(
      "SELECT COUNT(*) AS c FROM $_distributionsTable "
      "WHERE document_id = '$escId'",
    );
    final dbCount = countRows.isNotEmpty
        ? int.tryParse(countRows.first['c']?.toString() ?? '0') ?? 0
        : 0;

    final hasSelection = officers.any((o) => o.isSelected) ||
        branches.any((b) => b.isSelected) ||
        selectedOfficers.isNotEmpty ||
        selectedBranches.isNotEmpty;

    if (_ownBranchCodeNorm.isEmpty) {
      await _refreshOwnBranchCode();
    }
    final changed = await _selectionChangedVsDb(documentId);
    final selectionChanged = changed.branches || changed.officers;

    if (dbCount > 0 && !selectionChanged) {
      debugPrint(
        '[ensureDistributionsFlushedForSync] تخطّي — '
        'SQLite فيه $dbCount توزيع ولم يتغيّر التحديد مقابل DB',
      );
      await _setDistributionActedFlag(documentId, acted: false);
      return;
    }

    if (!hasSelection) {
      debugPrint(
        '[ensureDistributionsFlushedForSync] لا يوجد تحديد في الواجهة — '
        'نُبقي صفوف SQLite كما هي (dbCount=$dbCount)',
      );
      return;
    }

    await saveDistribution();
    debugPrint(
      '[ensureDistributionsFlushedForSync] تم تفريغ التوزيعات إلى SQLite '
      'قبل الإرسال (dbCount كان=$dbCount, changed=$selectionChanged)',
    );
  }

  /// لقطة الأفرع/الضباط بعد تحميل المكاتبة — تُعاد لكل document_id.
  void _captureDistributionPrimarySnapshot() {
    if (documents.isEmpty) return;
    _primarySnapshotDocumentId =
        documents[currentDocumentIndex.value].documentId;
    primarySelectedBranches
      ..clear()
      ..addAll(List<BranchModel>.from(selectedBranches));
    _primaryOfficerNids
      ..clear()
      ..addAll(_currentSelectedOfficerNids());
  }

  Set<String> _normalizedBranchCodes(Iterable<BranchModel> items) {
    final codes = <String>{};
    for (final b in items) {
      final n = RealApiMapper.normalizeNumericId(b.branchCode);
      if (n.isNotEmpty) codes.add(n);
    }
    return codes;
  }

  Set<String> _currentSelectedBranchCodes() {
    return {
      ..._normalizedBranchCodes(branches.where((b) => b.isSelected)),
      ..._normalizedBranchCodes(selectedBranches),
    };
  }

  Set<String> _currentSelectedOfficerNids() {
    final nids = <String>{};
    void addNid(String? raw) {
      final n = RealApiMapper.normalizeNumericId(raw);
      if (n.isNotEmpty) nids.add(n);
    }

    for (final o in officers.where((x) => x.isSelected)) {
      addNid(o.officerNid);
    }
    for (final o in selectedOfficers) {
      addNid(o.officerNid);
    }
    return nids;
  }

  /// قراءة أكواد الأفرع / الضباط الشخصيين من SQLite للمكاتبة.
  Future<({Set<String> branchCodes, Set<String> personalOfficerNids})>
      _readDbDistributionSets(String documentId) async {
    final escId = documentId.replaceAll("'", "''");
    final rows = await _db.readData(
      "SELECT * FROM $_distributionsTable WHERE document_id = '$escId'",
    );
    final branchCodes = <String>{};
    final officerNids = <String>{};

    for (final dist in rows) {
      final code =
          RealApiMapper.normalizeNumericId(dist['branch_code']?.toString());
      if (_isBranchDistributionRow(dist) && code.isNotEmpty) {
        branchCodes.add(code);
      }
      if (_isOfficerDistributionRow(dist)) {
        final nid = _distPersonNid(dist['person_nid']);
        if (nid.isNotEmpty) officerNids.add(nid);
      }
    }

    // إحاطة السيد المدير (17744) وإحاطة السيد النائب (17745) مستبعدة من قائمة أفرع المدير
    if (managerLevel.value == '1') {
      branchCodes.remove('17744');
      branchCodes.remove('17745');
    }

    final headNids = <String>{};
    for (final code in branchCodes) {
      for (final b in branches) {
        if (RealApiMapper.normalizeNumericId(b.branchCode) == code) {
          final h = RealApiMapper.normalizeNumericId(b.branchHeadNid);
          if (h.isNotEmpty) headNids.add(h);
          break;
        }
      }
    }

    return (
      branchCodes: branchCodes,
      personalOfficerNids: officerNids.difference(headNids),
    );
  }

  /// مقارنة التحديد الحالي مع اللقطة الأصلية أو صفوف DB — للتحقق من أي تعديل فعلي في الأفرع أو الضباط.
  Future<({bool branches, bool officers})> _selectionChangedVsDb(
    String documentId,
  ) async {
    final db = await _readDbDistributionSets(documentId);
    final currentBranches =
        _branchCodesExcludingOwn(_currentSelectedBranchCodes());
    final currentOfficers =
        _personalOfficerNids(_currentSelectedOfficerNids());

    // الأفرع والضباط الأصلية التي وردت مع المكاتبة:
    // نعتمد لقطة التحميل (primary snapshot) إذا كانت لنفس المكاتبة، أو صفوف الـ DB
    final Set<String> originalBranches;
    final Set<String> originalOfficers;

    if (_primarySnapshotDocumentId == documentId) {
      originalBranches = _branchCodesExcludingOwn(
        _normalizedBranchCodes(primarySelectedBranches),
      );
      originalOfficers = _personalOfficerNids(_primaryOfficerNids);
    } else {
      originalBranches = _branchCodesExcludingOwn(db.branchCodes);
      originalOfficers = db.personalOfficerNids;
    }

    final branchesChanged = !setEquals(currentBranches, originalBranches);
    final officersChanged = !setEquals(currentOfficers, originalOfficers);
    print(
      '[dist-vs-db] branchesChanged=$branchesChanged '
      'officersChanged=$officersChanged '
      'uiBranches=$currentBranches originalBranches=$originalBranches '
      'dbBranches=${_branchCodesExcludingOwn(db.branchCodes)} '
      'uiOfficers=$currentOfficers originalOfficers=$originalOfficers '
      'own=$_ownBranchCodeNorm',
    );
    return (branches: branchesChanged, officers: officersChanged);
  }

  Future<void> _setDistributionActedFlag(
    String documentId, {
    required bool acted,
  }) async {
    final userMngLevel =
        await _db.readData("SELECT mgr_level FROM users WHERE role = 3");
    if (userMngLevel.isEmpty) return;
    final mngLevel = userMngLevel.first['mgr_level']?.toString();
    final flagValue = acted ? '1' : '0';
    final column = mngLevel == '1' ? 'manager_flag' : 'deputy_flag';
    final escId = documentId.replaceAll("'", "''");
    await _db.updateData(
      "UPDATE $_documentsTable SET $column = '$flagValue' "
      "WHERE document_id = '$escId'",
    );
    for (var i = 0; i < documents.length; i++) {
      if (documents[i].documentId == documentId) {
        documents[i] = mngLevel == '1'
            ? documents[i].copyWith(managerFlag: flagValue)
            : documents[i].copyWith(deputyFlag: flagValue);
        break;
      }
    }
  }

  Future<String> _branchHeadNidForCode(String branchCode) async {
    final normalized = RealApiMapper.normalizeNumericId(branchCode);
    if (normalized.isEmpty) return '';
    final escNorm = normalized.replaceAll("'", "''");
    final escRaw = branchCode.replaceAll("'", "''");
    final rows = await _db.readData(
      "SELECT branch_head_nid FROM branches "
      "WHERE branch_code = '$escNorm' OR branch_code = '$escRaw' LIMIT 1",
    );
    if (rows.isEmpty) return '';
    return RealApiMapper.normalizeNumericId(rows.first['branch_head_nid']);
  }

  /// يُستدعى بعد حفظ تعديلات المكاتبة (PDF / ملاحظات) لمزامنة السيرفر.
  /// يُرجع true إذا تم الرفع بنجاح (وفي بدون إحاطة: تم الحذف محلياً).
  Future<bool> syncAfterDocumentSave({String? syncContext}) async {
    if (isReadOnly || documents.isEmpty) return false;
    final documentId = documents[currentDocumentIndex.value].documentId;
    return syncDocumentById(documentId, syncContext: syncContext);
  }

  /// رفع في الخلفية بعد الحفظ المحلي — لا يعتمد على currentDocumentIndex
  /// حتى لو اتقفلت الصفحة أو اتمسح الـ controller.
  void enqueueSyncAfterSave({String? syncContext}) {
    if (isReadOnly || documents.isEmpty) return;
    final documentId = documents[currentDocumentIndex.value].documentId;
    enqueueSyncDocumentById(documentId, syncContext: syncContext);
  }

  /// رفع مكاتبة محددة في الخلفية (نفس مسار الحفظ العادي).
  void enqueueSyncDocumentById(
    String documentId, {
    String? syncContext,
  }) {
    if (isReadOnly || documentId.isEmpty) return;
    final contextLabel = syncContext ?? inboxScopeLabel;
    final docsTable = _documentsTable;
    final distTable = _distributionsTable;
    final filesTable = _filesTable;
    final source = _scope.source;

    Future(() async {
      try {
        final syncResult = await syncAfterEdit(
          documentId,
          syncContext: contextLabel,
          documentsTable: docsTable,
          distributionsTable: distTable,
          filesTable: filesTable,
        );
        debugPrint(
          '📡 [enqueueSyncDocumentById/wared] success=${syncResult.success} '
          'status=${syncResult.statusCode} message=${syncResult.message}'
          ' | سياق: $contextLabel | id=$documentId',
        );
        if (!syncResult.success) {
          final detail = (syncResult.message ?? '').trim();
          final isOffline = detail == 'غير متصل' ||
              detail.contains('غير متصل') ||
              !Get.isRegistered<ConnectionService>() ||
              !Get.find<ConnectionService>().isOnline;

          if (isOffline) {
            showStatusSnackbar(
              'تم الحفظ محلياً',
              'تم حفظ الإجراءات محلياً لحين الاتصال بالشبكة',
              isSuccess: true,
            );
            return;
          }

          showStatusSnackbar(
            'فشلت المزامنة مع السيرفر',
            detail.isEmpty ? 'تعذر رفع المكاتبة — الحفظ المحلي ما زال موجودًا' : detail,
            isSuccess: false,
          );
          return;
        }

        if (!isClosed) {
          removeDocumentFromNavigationList(documentId);
        }

        if (source == WaredInboxSource.noBriefing) {
          if (Get.isRegistered<InboxControllerWaredNoBriefing>()) {
            await Get.find<InboxControllerWaredNoBriefing>().loadDocuments();
          }
          return;
        }

        if (source == WaredInboxSource.recent) {
          // الـ purge حصل داخل syncAfterEdit — حدّث الـ inbox المحلي فورًا.
          if (Get.isRegistered<InboxControllerWared>()) {
            await Get.find<InboxControllerWared>().applyAllFilters();
          }
          if (!isClosed) {
            try {
              await prepareNavigationList();
            } catch (_) {}
          }
          // Wareddocs/Saderdocs في الخلفية — مش جزء من انتظار الإرسال.
          _refreshInboxesFromServerInBackground();
        }
      } catch (e) {
        debugPrint('📡 [enqueueSyncDocumentById/wared] خطأ: $e');
      }
    });
  }

  /// بعد نجاح الرفع: ريفرش السيرفر بدون تعطيل واجهة الإرسال.
  void _refreshInboxesFromServerInBackground() {
    if (!Get.isRegistered<DocumentSyncOrchestrator>()) return;
    Future(() async {
      try {
        await Get.find<DocumentSyncOrchestrator>().refreshInboxesFromServer();
        if (!isClosed) {
          try {
            await prepareNavigationList();
          } catch (_) {}
        }
      } catch (e) {
        debugPrint('📡 [refreshInboxes background/wared] $e');
      }
    });
  }

  Future<bool> syncDocumentById(
    String documentId, {
    String? syncContext,
    String? documentsTable,
    String? distributionsTable,
    String? filesTable,
    WaredInboxSource? source,
  }) async {
    final docsTable = documentsTable ?? _documentsTable;
    final distTable = distributionsTable ?? _distributionsTable;
    final filesTbl = filesTable ?? _filesTable;
    final inboxSource = source ?? _scope.source;

    final syncResult = await syncAfterEdit(
      documentId,
      syncContext: syncContext ?? inboxScopeLabel,
      documentsTable: docsTable,
      distributionsTable: distTable,
      filesTable: filesTbl,
    );
    print(
      '📡 [syncAfterDocumentSave/wared] success=${syncResult.success} '
      'status=${syncResult.statusCode} message=${syncResult.message}'
      '${syncContext != null ? " | سياق: $syncContext" : ""}',
    );

    if (!syncResult.success) return false;

    if (inboxSource == WaredInboxSource.noBriefing ||
        inboxSource == WaredInboxSource.recent) {
      removeDocumentFromNavigationList(documentId);
      await _calculateDocumentCounts();
    }

    if (inboxSource == WaredInboxSource.noBriefing) {
      if (Get.isRegistered<InboxControllerWaredNoBriefing>()) {
        await Get.find<InboxControllerWaredNoBriefing>().loadDocuments();
      }
      return true;
    }

    if (inboxSource == WaredInboxSource.recent) {
      // تحديث محلي سريع بعد الـ purge — بدون انتظار Wareddocs/Saderdocs.
      if (Get.isRegistered<InboxControllerWared>()) {
        await Get.find<InboxControllerWared>().applyAllFilters();
      }
      try {
        await prepareNavigationList();
      } catch (_) {}
      _refreshInboxesFromServerInBackground();
    }
    return true;
  }

  void unzipDocument(DocumentModel document) async {
    try {
      String? docsFilePath =
          _myServices.sharedPreferences.getString(_scope.storagePrefKey);
      if (docsFilePath != null) {
        String actualFilePath =
            p.join(docsFilePath, "${document.documentId}.zip");
        String destinationPath = p.join(docsFilePath, document.documentId);
        final destinationDir = Directory(destinationPath);

        // Check if document is already extracted
        // if (destinationDir.existsSync()) {
        //   // Check if files are already in the database
        //   final existingFiles = await _db.readData(
        //       "SELECT COUNT(*) as count FROM documentFiles WHERE document_id = '${document.documentId}'");
        // if (destinationDir.existsSync()) {
        //   // Check if files are already in the database
        //   final existingFiles = await _db.readData(
        //       "SELECT COUNT(*) as count FROM documentFiles WHERE document_id = '${document.documentId}'");

        //   int fileCount =
        //       (existingFiles.isNotEmpty) ? existingFiles[0]['count'] ?? 0 : 0;
        //   int fileCount =
        //       (existingFiles.isNotEmpty) ? existingFiles[0]['count'] ?? 0 : 0;

        //   if (fileCount > 0) {
        //     // Reload attachments to ensure UI is updated
        //     await loadAttachments();
        //     await loadRelatedDocuments();
        //     return;
        //   }
        //   if (fileCount > 0) {
        //     // Reload attachments to ensure UI is updated
        //     await loadAttachments();
        //     await loadRelatedDocuments();
        //     return;
        //   }

        //   // Files exist on disk but not in database, so process them
        //   await processAllDocumentFolders(document);
        //   await loadAttachments();
        //   await loadRelatedDocuments();
        //   // Files exist on disk but not in database, so process them
        //   await processAllDocumentFolders(document);
        //   await loadAttachments();
        //   await loadRelatedDocuments();

        //   return;
        // }
        //   return;
        // }

        // Document not extracted yet, check if ZIP file exists
        if (File(actualFilePath).existsSync()) {
          // Ensure destination directory exists
          destinationDir.createSync(recursive: true);

          final zipFile = File(actualFilePath);

          // Process the ZIP archive entries
          final archive = ZipDecoder().decodeBytes(zipFile.readAsBytesSync());

          for (final file in archive) {}

          // Check if archive contains a single directory as root
          bool hasSingleRootDir = false;
          String rootDirName = '';

          if (archive.isNotEmpty) {
            // Count top-level directories
            final topLevelDirs = <String>{};

            for (final file in archive) {
              // Normalize path separators first
              final normalizedName = file.name.replaceAll('\\', '/');
              final pathParts = normalizedName.split('/');
              if (pathParts.isNotEmpty && pathParts[0].isNotEmpty) {
                // Only consider it a directory if it's not a file (doesn't have an extension)
                final firstPart = pathParts[0];
                if (!firstPart.contains('.') && pathParts.length > 1) {
                  topLevelDirs.add(firstPart);
                }
              }
            }

            // If there's exactly one top-level directory, we'll extract directly from it
            if (topLevelDirs.length == 1) {
              hasSingleRootDir = true;
              rootDirName = topLevelDirs.first;
            } else {}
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
              "SELECT COUNT(*) as count FROM $_filesTable WHERE document_id = '${document.documentId}'");
          int processedCount =
              (result.isNotEmpty) ? result[0]['count'] ?? 0 : 0;
        } else {
          // showStatusSnackbar(
          //   "الملف غير موجود",
          //   "ملف الضغط غير موجود: ${document.documentId}",
          //   isSuccess: false,
          // );
        }
      } else {}
    } catch (e) {}
  }

  Future<void> processAllDocumentFolders(DocumentModel document) async {
    try {
      String? currentPath =
          _myServices.sharedPreferences.getString(_scope.storagePrefKey);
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
      // await _db.deleteData(
      //     "DELETE FROM documentFiles WHERE document_id = '$documentId'");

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
        } catch (e) {}
        return result;
      }

      // Process all files in the document folder
      final allFiles = listFilesRecursively(parentDir);

      for (var file in allFiles) {}

      // Separate main files and attachment files
      for (var file in allFiles) {
        final filePath = file.path;
        final ext = p.extension(filePath).replaceFirst('.', '').toLowerCase();

        // Check if file is in an attachment directory
        if (filePath.contains('${p.separator}attachment${p.separator}') ||
            filePath.endsWith('${p.separator}attachment')) {
          await _db.insertData('''
            INSERT OR IGNORE INTO $_filesTable (
              document_id, file_path, file_type, file_extention, file_name
            ) VALUES (
              '$documentId', '$filePath', '1', '$ext', '${p.basename(filePath)}'
            )
          ''');
          attachmentFileCount++;
        } else {
          await _db.insertData('''
            INSERT OR IGNORE INTO $_filesTable (
              document_id, file_path, file_type, file_extention, file_name
            ) VALUES (
              '$documentId', '$filePath', '0', '$ext', '${p.basename(filePath)}'
            )
          ''');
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
              "SELECT COUNT(*) as count FROM $_filesTable WHERE document_id = '$relatedDocId'");

          int fileCount =
              (existingFiles.isNotEmpty) ? existingFiles[0]['count'] ?? 0 : 0;

          if (fileCount > 0) {
          } else {
            // Check if ZIP file exists for the related document
            String? docsFilePath = _myServices.sharedPreferences
                .getString('extracted_zip_path_wared');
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
                    } catch (e) {}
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
                        INSERT OR IGNORE INTO $_filesTable (
                          document_id, file_path, file_type, file_extention, file_name
                        ) VALUES (
                          '$relatedDocId', '$filePath', '1', '$ext', '${p.basename(filePath)}'
                        )
                      ''');
                      relatedAttachCount++;
                    } else {
                      await _db.insertData('''
                        INSERT OR IGNORE INTO $_filesTable (
                          document_id, file_path, file_type, file_extention, file_name
                        ) VALUES (
                          '$relatedDocId', '$filePath', '0', '$ext', '${p.basename(filePath)}'
                        )
                      ''');
                      relatedMainCount++;
                    }
                  }
                } catch (e) {}
              } else {}
            }
          }
        }

        // After processing all related documents, load them into the relatedDocuments list
        await _db
            .readData(
                "SELECT * FROM $_filesTable WHERE document_id = '${relatedDocument.first['document_id']}'")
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

  // Tasherat methods
  Future<void> loadTasherat() async {
    try {
      final cache = DefinitionCache.instance;
      final List<Map<dynamic, dynamic>> result;
      final dbRows = await _db.readData(
        'SELECT * FROM tasherat ORDER BY id ASC',
      );
      if (dbRows.isNotEmpty) {
        result = dbRows;
      } else if (cache.hasData && cache.tasherat.isNotEmpty) {
        result = cache.tasherat;
      } else {
        result = [];
      }
      print(
        '📋 [loadTasherat] مصدر=${dbRows.isNotEmpty ? "SQLite" : (cache.hasData ? "cache" : "فارغ")}  '
        'عدد=${result.length}',
      );
      final seen = <String>{};
      final uniqueList = <Map<String, dynamic>>[];
      for (final item in result) {
        final name = (item['tasherat_name'] ??
                item['tasherat_content'] ??
                item['text'] ??
                '')
            .toString()
            .trim();
        final key = name.toLowerCase();
        if (key.isNotEmpty && !seen.contains(key)) {
          seen.add(key);
          uniqueList.add(Map<String, dynamic>.from(item));
        }
      }
      tasheratList.assignAll(uniqueList);
    } catch (e) {
      print('📋 [loadTasherat] ❌ خطأ: $e');
    }
  }

  void searchTasherat(String query) {
    tasheratSearchQuery.value = query;
  }

  void toggleTasheratSelection(int tasheratId) {
    final index = tasheratList.indexWhere((t) => t['id'] == tasheratId);
    if (index != -1) {
      tasheratList[index]['isSelected'] = !tasheratList[index]['isSelected'];

      // Update selectedTasherat list
      selectedTasherat.clear();
      selectedTasherat
          .addAll(tasheratList.where((t) => t['isSelected'] == true));
    }
  }

  /// مفتاح ثابت لكل تأشيرة — يطابق مفتاح الدايلوج.
  String tasheratItemKey(Map<String, dynamic> tasherat) {
    final id = tasherat['id'];
    if (id != null) return 'id:$id';
    final code = tasherat['tasherat_code']?.toString().trim() ?? '';
    if (code.isNotEmpty) return 'code:$code';
    final text = tasherat['tasherat_name'] ??
        tasherat['tasherat_content'] ??
        tasherat['text'] ??
        '';
    return 'text:$text';
  }

  /// اختيار التأشيرات لكل مكاتبة — يفضل بعد قفل الدايلوج.
  final Map<String, List<Map<String, dynamic>>> _tasheratSelectionByDoc = {};

  List<Map<String, dynamic>> tasheratSelectionFor(String documentId) {
    return (_tasheratSelectionByDoc[documentId] ?? [])
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  void persistTasheratSelectionFor(
    String documentId,
    List<Map<String, dynamic>> items,
  ) {
    _tasheratSelectionByDoc[documentId] =
        items.map((e) => Map<String, dynamic>.from(e)).toList();
    selectedTasherat
      ..clear()
      ..addAll(_tasheratSelectionByDoc[documentId]!);
  }

  void clearTasheratSelectionFor(String documentId) {
    _tasheratSelectionByDoc.remove(documentId);
    selectedTasherat.clear();
    clearFollowUpFor(documentId);
  }

  /// مسودة المتابعة لكل مكاتبة — تفضل بعد قفل الدايلوج وقبل الحرق.
  final Map<String, ({bool enabled, String? date})> _followUpByDoc = {};

  ({bool enabled, String? date})? followUpDraftFor(String documentId) {
    final draft = _followUpByDoc[documentId];
    if (draft == null) return null;
    return (enabled: draft.enabled, date: draft.date);
  }

  void persistFollowUpFor(
    String documentId, {
    required bool enabled,
    String? date,
  }) {
    _followUpByDoc[documentId] = (
      enabled: enabled,
      date: enabled ? date : null,
    );
  }

  void clearFollowUpFor(String documentId) {
    _followUpByDoc.remove(documentId);
  }

  Future<void> saveFollowUp({
    required bool followUp,
    String? followUpDate,
  }) async {
    if (isReadOnly) return;
    if (documents.isEmpty) return;
    final idx = currentDocumentIndex.value;
    if (idx < 0 || idx >= documents.length) return;

    final documentId = documents[idx].documentId;
    final flag = followUp ? 1 : 0;
    final dateValue =
        followUp ? (followUpDate?.trim() ?? '').replaceAll("'", "''") : '';

    await _db.updateData(
      "UPDATE $_documentsTable SET follow_up_flag = $flag, "
      "follow_up_date = '$dateValue', is_changed = 1, server_synced_at = NULL "
      "WHERE document_id = '$documentId'",
    );

    final current = documents[idx];
    documents[idx] = DocumentModel(
      id: current.id,
      documentId: current.documentId,
      documentNumber: current.documentNumber,
      documentTitle: current.documentTitle,
      documentSubject: current.documentSubject,
      documentDate: current.documentDate,
      documentTime: current.documentTime,
      fromDep: current.fromDep,
      toDep: current.toDep,
      fromDistDep: current.fromDistDep,
      security: current.security,
      priority: current.priority,
      managerNotes: current.managerNotes,
      deputyNotes: current.deputyNotes,
      managerFlag: current.managerFlag,
      deputyFlag: current.deputyFlag,
      fromManager: current.fromManager,
      fromDeputy: current.fromDeputy,
      subject: current.subject,
      isChanged: 1,
      exportedDate: current.exportedDate,
      importedDate: current.importedDate,
      lastModified: current.lastModified,
      isDistributed: current.isDistributed,
      isConfirmed: current.isConfirmed,
      docInNo: current.docInNo,
      followUpFlag: flag,
      followUpDate: dateValue.isEmpty ? null : followUpDate?.trim(),
    );
  }

  Future<String?> _commanderDeptCode() async {
    try {
      final rows =
          await _db.readData('SELECT branch_code FROM users WHERE role = 3 LIMIT 1');
      if (rows.isNotEmpty) {
        final code =
            RealApiMapper.normalizeNumericId(rows.first['branch_code']);
        if (code.isNotEmpty) return code;
      }
      final loginUserJson =
          _myServices.sharedPreferences.getString('login_user');
      if (loginUserJson != null && loginUserJson.isNotEmpty) {
        final loginUser =
            Map<String, dynamic>.from(jsonDecode(loginUserJson) as Map);
        final code = RealApiMapper.normalizeNumericId(loginUser['branch_code']);
        if (code.isNotEmpty) return code;
      }
    } catch (e) {
      print('📋 [_commanderDeptCode] خطأ: $e');
    }
    return null;
  }

  /// NID المسجّل دخولاً — يُستبعد من قائمة التوزيع (لا يوزّع لنفسه).
  Future<String> _loggedInOfficerNid() async {
    try {
      final rows =
          await _db.readData('SELECT nid FROM users WHERE role = 3 LIMIT 1');
      if (rows.isNotEmpty) {
        final nid = RealApiMapper.normalizeNumericId(rows.first['nid']);
        if (nid.isNotEmpty) return nid;
      }
      final loginUserJson =
          _myServices.sharedPreferences.getString('login_user');
      if (loginUserJson != null && loginUserJson.isNotEmpty) {
        final loginUser =
            Map<String, dynamic>.from(jsonDecode(loginUserJson) as Map);
        final nid = RealApiMapper.normalizeNumericId(
          loginUser['nid'] ?? loginUser['NID'],
        );
        if (nid.isNotEmpty) return nid;
      }
    } catch (e) {
      print('📋 [_loggedInOfficerNid] خطأ: $e');
    }
    return '';
  }

  bool get _isOnlineMode =>
      Get.isRegistered<ConnectionService>() &&
      Get.find<ConnectionService>().isOnline;

  bool _apiMutationSucceeded(Map<String, dynamic>? body) {
    if (body == null) return true;
    final status = body['statusCode'] ?? body['StatusCode'] ?? body['status'];
    if (status == null) return true;
    if (status is num) return status == 200 || status == 0;
    final text = status.toString();
    return text == '200' || text == '0' || text.toLowerCase() == 'success';
  }

  Future<void> _refreshTasheratDefinitionsFromServer() async {
    if (!Get.isRegistered<IApiService>()) return;
    try {
      final api = Get.find<IApiService>();
      final result = await api.getDefinition('');
      if (!result.isSuccess || result.data == null) return;

      final rawTasherat = result.data!['TASHERAT'] as List<dynamic>? ?? [];
      final tasherat = <Map<String, dynamic>>[];
      for (final raw in rawTasherat) {
        if (raw is! Map) continue;
        final tm = Map<String, dynamic>.from(raw);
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
        tasherat.add({'tasherat_code': code, 'tasherat_name': name});
      }

      final cache = DefinitionCache.instance;
      cache.store(
        branchCode: cache.branchCode,
        officers: cache.officers,
        branches: cache.branches,
        tasherat: tasherat,
      );

      await TasheratDefinitionSync.replaceFromApiDefinition(_db, result.data!);
      await loadTasherat();
      print('📋 [_refreshTasheratDefinitionsFromServer] عدد=${tasherat.length}');
    } catch (e) {
      print('📋 [_refreshTasheratDefinitionsFromServer] ❌ $e');
    }
  }

  Future<void> addTasherat(String tasheratText) async {
    final trimmed = tasheratText.trim();
    if (trimmed.isEmpty) {
      showStatusSnackbar(
        'تنبيه',
        'يرجى إدخال نص التأشيرة',
        isSuccess: false,
        isBottom: true,
      );
      return;
    }

    try {
      String code = TasheratDefinitionSync.localCode;

      if (_isOnlineMode && Get.isRegistered<IApiService>()) {
        final depCode = await _commanderDeptCode();
        if (depCode == null || depCode.isEmpty) {
          showStatusSnackbar(
            'خطأ',
            'كود الفرع غير متوفر — تعذر إضافة التأشيرة على السيرفر',
            isSuccess: false,
            isBottom: true,
          );
          return;
        }

        final api = Get.find<IApiService>();
        final result = await api.addDecision(
          name: trimmed,
          depCode: depCode,
        );
        if (!result.isSuccess || !_apiMutationSucceeded(result.data)) {
          showStatusSnackbar(
            'خطأ',
            result.error ?? 'فشل إضافة التأشيرة على السيرفر',
            isSuccess: false,
            isBottom: true,
          );
          return;
        }

        final serverCode = RealApiMapper.normalizeNumericId(
          result.data?['DCSN_STMT_CODE'] ??
              result.data?['code'] ??
              result.data?['tasherat_code'],
        );
        if (serverCode.isNotEmpty) {
          code = serverCode;
        }
      }

      // إضافة فورية إلى SQLite
      final escaped = trimmed.replaceAll("'", "''");
      final newId = await _db.insertData(
        "INSERT INTO tasherat (tasherat_name, tasherat_code) "
        "VALUES ('$escaped', '$code')",
      );

      // تحديث فوري للحالة المعروضة في الـ UI
      final newItem = <String, dynamic>{
        'id': newId > 0 ? newId : null,
        'tasherat_name': trimmed,
        'tasherat_code': code,
        'isSelected': false,
      };

      final normTrimmed = trimmed.toLowerCase();
      final existingIndex = tasheratList.indexWhere(
        (t) =>
            (t['tasherat_name'] ?? t['tasherat_content'] ?? '')
                .toString()
                .trim()
                .toLowerCase() ==
            normTrimmed,
      );
      if (existingIndex == -1) {
        tasheratList.add(newItem);
        tasheratList.refresh();
      }

      DefinitionCache.instance.addTasherat(newItem);

      showStatusSnackbar(
        'نجح',
        'تم إضافة التأشيرة بنجاح',
        isSuccess: true,
        isBottom: true,
      );

      // تحديث ومزامنة في الخلفية من السيرفر
      if (_isOnlineMode && Get.isRegistered<IApiService>()) {
        unawaited(_refreshTasheratDefinitionsFromServer());
      }
    } catch (e) {
      showStatusSnackbar(
        'خطأ',
        'حدث خطأ أثناء إضافة التأشيرة',
        isSuccess: false,
        isBottom: true,
      );
    }
  }

  Future<void> deleteTasherat({
    int? tasheratId,
    String? tasheratCode,
  }) async {
    try {
      int itemIndex = -1;
      if (tasheratId != null) {
        itemIndex = tasheratList.indexWhere((t) => t['id'] == tasheratId);
      }
      if (itemIndex == -1 && tasheratCode != null && tasheratCode.isNotEmpty) {
        final normalized = RealApiMapper.normalizeNumericId(tasheratCode);
        itemIndex = tasheratList.indexWhere(
          (t) =>
              RealApiMapper.normalizeNumericId(t['tasherat_code']) ==
              normalized,
        );
      }
      if (itemIndex == -1) return;

      final item = tasheratList[itemIndex];
      final resolvedId = item['id'] as int?;
      final code = RealApiMapper.normalizeNumericId(item['tasherat_code']);

      if (_isOnlineMode &&
          Get.isRegistered<IApiService>() &&
          code.isNotEmpty &&
          code != TasheratDefinitionSync.localCode) {
        final api = Get.find<IApiService>();
        final result = await api.deleteDecision(code: code);
        if (!result.isSuccess || !_apiMutationSucceeded(result.data)) {
          showStatusSnackbar(
            'خطأ',
            result.error ?? 'فشل حذف التأشيرة على السيرفر',
            isSuccess: false,
            isBottom: true,
          );
          return;
        }
      }

      // حذف فوري من SQLite
      if (resolvedId != null) {
        await _db.deleteData('DELETE FROM tasherat WHERE id = $resolvedId');
      } else if (code.isNotEmpty) {
        await _db.deleteData("DELETE FROM tasherat WHERE tasherat_code = '$code'");
      }

      // تحديث فوري للحالة المعروضة في الـ UI
      tasheratList.removeWhere((t) {
        if (resolvedId != null && t['id'] == resolvedId) return true;
        final c = RealApiMapper.normalizeNumericId(t['tasherat_code']);
        if (code.isNotEmpty && c == code) return true;
        return false;
      });
      tasheratList.refresh();

      selectedTasherat.removeWhere((t) {
        if (resolvedId != null && t['id'] == resolvedId) return true;
        final c = RealApiMapper.normalizeNumericId(t['tasherat_code']);
        if (code.isNotEmpty && c == code) return true;
        return false;
      });
      selectedTasherat.refresh();

      DefinitionCache.instance.removeTasherat(code: code, id: resolvedId);

      showStatusSnackbar(
        'نجح',
        'تم حذف التأشيرة بنجاح',
        isSuccess: true,
        isBottom: true,
      );

      // مزامنة السيرفر في الخلفية
      if (_isOnlineMode && Get.isRegistered<IApiService>()) {
        unawaited(_refreshTasheratDefinitionsFromServer());
      }
    } catch (e) {
      showStatusSnackbar(
        'خطأ',
        'حدث خطأ أثناء حذف التأشيرة',
        isSuccess: false,
        isBottom: true,
      );
    }
  }

  Future<void> saveTasherat(
    selectedTasheratText, {
    bool followUp = false,
    String? followUpDate,
    bool showSnackbar = true,
  }) async {
    if (isReadOnly) return;
    try {
      final documentId = documents[currentDocumentIndex.value].documentId;
      final noteText = selectedTasheratText?.toString() ?? '';
      final escapedText = noteText.replaceAll("'", "''");
      final flag = followUp ? 1 : 0;
      final dateValue =
          followUp ? (followUpDate?.trim() ?? '').replaceAll("'", "''") : '';

      final isDeputy = managerLevel.value == '2';
      final noteCol = isDeputy ? 'deputy_notes' : 'manager_notes';
      await _db.updateData(
        "UPDATE $_documentsTable SET $noteCol = '$escapedText', "
        "follow_up_flag = $flag, follow_up_date = '$dateValue', "
        "is_changed = 1, server_synced_at = NULL "
        "WHERE document_id = '$documentId'",
      );

      final idx = currentDocumentIndex.value;
      if (idx >= 0 && idx < documents.length) {
        final current = documents[idx];
        documents[idx] = DocumentModel(
          id: current.id,
          documentId: current.documentId,
          documentNumber: current.documentNumber,
          documentTitle: current.documentTitle,
          documentSubject: current.documentSubject,
          documentDate: current.documentDate,
          documentTime: current.documentTime,
          fromDep: current.fromDep,
          toDep: current.toDep,
          fromDistDep: current.fromDistDep,
          security: current.security,
          priority: current.priority,
          managerNotes: isDeputy ? current.managerNotes : noteText,
          deputyNotes: isDeputy ? noteText : current.deputyNotes,
          managerFlag: current.managerFlag,
          deputyFlag: current.deputyFlag,
          fromManager: current.fromManager,
          fromDeputy: current.fromDeputy,
          subject: current.subject,
          isChanged: 1,
          exportedDate: current.exportedDate,
          importedDate: current.importedDate,
          lastModified: current.lastModified,
          isDistributed: current.isDistributed,
          isConfirmed: current.isConfirmed,
          docInNo: current.docInNo,
          followUpFlag: flag,
          followUpDate: dateValue.isEmpty ? null : followUpDate?.trim(),
        );
      }

      if (showSnackbar) {
        showStatusSnackbar(
          'نجح',
          'تم حفظ التأشيرة بنجاح',
          isSuccess: true,
          isBottom: true,
        );
      }
      _calculateDocumentCounts();
    } catch (e) {}
  }
}
