import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/model/distribution_step_model.dart';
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
import 'package:newmsdcarcheive/core/sync/metadata_sync_service.dart';
import 'package:newmsdcarcheive/core/sync/document_sync_orchestrator.dart';
import 'package:newmsdcarcheive/core/sync/file_download_status.dart';
import 'package:newmsdcarcheive/core/sync/sync_response_logger.dart';
import 'package:newmsdcarcheive/core/sync/sync_after_edit.dart';
import 'package:newmsdcarcheive/core/sync/sync_archive_wared.dart';
import 'package:newmsdcarcheive/core/sync/sync_to_manager.dart';
import 'package:newmsdcarcheive/core/sync/tasherat_definition_sync.dart';
import 'package:newmsdcarcheive/core/sync/wared_recent_period_counter.dart';
import 'package:newmsdcarcheive/core/sync/wared_synced_away.dart';
import 'package:newmsdcarcheive/core/sync/document_inbox_purge.dart';
import 'package:newmsdcarcheive/core/utils/document_datetime.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_wared.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_wared_secondary.dart';
import 'package:newmsdcarcheive/model/branch_model.dart';
import 'package:newmsdcarcheive/model/document_model.dart';
import 'package:newmsdcarcheive/model/officer_model.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/comment_dialog.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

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
      case WaredInboxSource.noBriefingAmana:
        if (Get.isRegistered<InboxControllerWaredNoBriefing>()) {
          await Get.find<InboxControllerWaredNoBriefing>().loadDocuments();
        }
        break;
      case WaredInboxSource.archive:
        if (Get.isRegistered<InboxControllerWaredArchive>()) {
          await Get.find<InboxControllerWaredArchive>().loadDocuments();
        }
        break;
      case WaredInboxSource.directionBranch:
        if (Get.isRegistered<InboxControllerWaredDirectionBranch>()) {
          await Get.find<InboxControllerWaredDirectionBranch>().loadDocuments();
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
      case WaredInboxSource.noBriefingAmana:
        if (Get.isRegistered<InboxControllerWaredNoBriefing>()) {
          return Get.find<InboxControllerWaredNoBriefing>().documents.toList();
        }
        break;
      case WaredInboxSource.archive:
        if (Get.isRegistered<InboxControllerWaredArchive>()) {
          return Get.find<InboxControllerWaredArchive>().documents.toList();
        }
        break;
      case WaredInboxSource.directionBranch:
        if (Get.isRegistered<InboxControllerWaredDirectionBranch>()) {
          return Get.find<InboxControllerWaredDirectionBranch>()
              .documents
              .toList();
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
    _originalDistributionBaseline.remove(documentId);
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

  /// لقطة التوزيع الأصلية (قبل أي حفظ تلقائي) لكل مكاتبة — تبقى حتى لو اتقفلت
  /// الصفحة ورجعت، عشان مقارنة "هل في تعديل فعلي" تفضل صح بعد الحفظ التلقائي.
  static final Map<String, ({List<BranchModel> branches, Set<String> officers})>
      _originalDistributionBaseline = {};

  Future<void> _autoSaveChain = Future<void>.value();
  bool _autoSavePending = false;

  /// حفظ تلقائي للتوزيعات في SQLite بعد أي تغيير في الأفرع/الضباط (بدون زر حفظ).
  /// لا يعلّم المكاتبة للرفع — الرفع بيتم من "حفظ وإرسال" فقط.
  void scheduleDistributionAutoSave() {
    if (isReadOnly || documents.isEmpty) return;
    final idx = currentDocumentIndex.value;
    if (idx < 0 || idx >= documents.length) return;
    final docId = documents[idx].documentId;
    if (docId.isEmpty) return;

    // احتفظ باللقطة الأصلية قبل أول حفظ تلقائي
    if (_primarySnapshotDocumentId == docId &&
        !_originalDistributionBaseline.containsKey(docId)) {
      _originalDistributionBaseline[docId] = (
        branches: List<BranchModel>.from(primarySelectedBranches),
        officers: Set<String>.from(_primaryOfficerNids),
      );
    }

    if (_autoSavePending) return;
    _autoSavePending = true;
    _autoSaveChain = _autoSaveChain.then((_) async {
      _autoSavePending = false;
      if (isReadOnly || documents.isEmpty) return;
      final i = currentDocumentIndex.value;
      if (i < 0 || i >= documents.length) return;
      // لو المستخدم انتقل لمكاتبة تانية قبل ما الحفظ يبدأ، متحفظش تحديد مكاتبة غلط
      if (documents[i].documentId != docId) return;
      await saveDistribution(autoSave: true);
    }).catchError((Object e) {
      debugPrint('[distribution autosave] $e');
    });
  }

  /// الأكواد الأولية لأقسام/أفرع الضابط (المسترجعة من الباك إند)
  final Set<String> _officerSubBranchCodes = <String>{};

  /// فرع المستخدم الحالي (مجموعة المدير/النائب) — يُستثنى من مقارنة DEBUTYFLAG.
  String _ownBranchCodeNorm = '';
  final RxList<OfficerModel> selectedOfficers = <OfficerModel>[].obs;
  RxList relatedDocuments = [].obs;
  RxList relatedAttachments = [].obs;
  final RxInt relatedCount = 0.obs;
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
  late final RxString managerLevel = () {
    try {
      final cached = _myServices.sharedPreferences.getString('mgr_level');
      if (cached != null && cached.isNotEmpty) {
        return normalizeMgrLevel(cached).obs;
      }
      final loginUserJson =
          _myServices.sharedPreferences.getString('login_user');
      if (loginUserJson != null && loginUserJson.isNotEmpty) {
        final loginUser =
            Map<String, dynamic>.from(jsonDecode(loginUserJson) as Map);
        final lvl =
            normalizeMgrLevel(loginUser['mgr_level'] ?? loginUser['MGR_LEVEL']);
        if (lvl.isNotEmpty) return lvl.obs;
      }
    } catch (_) {}
    return ''.obs;
  }();
  final RxString tasheratName = ''.obs;

  // مسار التوزيع (من endpoint: POST api/ArchiveMobile/get_doc_timeline)
  final RxList<DistributionStepModel> distributionSteps =
      <DistributionStepModel>[].obs;
  final RxBool isDistributionStepsLoading = false.obs;
  final RxString distributionStepsError = ''.obs;
  final RxString timelineSenderUnit = ''.obs;
  final RxString timelineSenderUnitDocId = ''.obs;
  String? _loadedTimelineDocId;
  String? _inFlightTimelineDocId;
  static final Map<String,
          ({List<DistributionStepModel> steps, String senderUnit})>
      _timelineSessionCache = {};

  // Document count tracking
  final RxInt totalDocuments = 0.obs;
  final RxInt processedDocuments = 0.obs;
  final RxInt remainingDocuments = 0.obs;

  /// عداد الـ AppBar مشترك بين صفحات التفاصيل (كل مكاتبة ليها controller بـ tag).
  /// بعد الـ sync في الخلفية الـ controller القديم بيتقفل — التحديث يوصل عبر دول.
  static final RxInt uiTotalDocuments = 0.obs;
  static final RxInt uiRemainingDocuments = 0.obs;

  /// نائب فقط عند "2" — أي قيمة أخرى (بما فيها الفارغ) تُعامل كمدير للألوان.
  bool get isDeputyLevel => managerLevel.value == '2';

  /// مدير فقط عند "1".
  bool get isManagerLevel => managerLevel.value == '1';

  /// قيادة (مدير أو نائب).
  bool get isLeadership => isManagerLevel || isDeputyLevel;

  /// باقي الضباط (ليس مدير وليس نائب).
  bool get isRegularOfficer => !isLeadership;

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

      var level = '';

      if (loginNid != null && loginNid.isNotEmpty) {
        final esc = loginNid.replaceAll("'", "''");
        final rows = await _db.readData(
          "SELECT mgr_level FROM users WHERE nid = '$esc' LIMIT 1",
        );
        if (rows.isNotEmpty) {
          level = normalizeMgrLevel(rows.first['mgr_level']);
        }
      }

      if (level.isEmpty && loginMgrLevel != null && loginMgrLevel.isNotEmpty) {
        level = loginMgrLevel;
      }

      if (level.isEmpty && (loginNid == null || loginNid.isEmpty)) {
        level = normalizeMgrLevel(
          _myServices.sharedPreferences.getString('mgr_level'),
        );
      }

      managerLevel.value = level;
      await _myServices.sharedPreferences.setString('mgr_level', level);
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
    DocumentInboxPurge.markActive(currentDoc.documentId);
    documents.value =
        docs.where((d) => !WaredSyncedAway.contains(d.documentId)).toList();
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
      if (_scope.source == WaredInboxSource.recent) {
        await _calculateRecentPeriodCounts();
        return;
      }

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

      uiTotalDocuments.value = totalDocuments.value;
      uiRemainingDocuments.value = remainingDocuments.value;
    } catch (e) {
      // Handle error silently
    }
  }

  /// الشمال = اللي لسه في الوارد حديثاً خلال الفترة.
  /// اليمين = كل اللي وصل في الفترة، بما فيه اللي انتقل لأرشيف الوارد.
  Future<void> _calculateRecentPeriodCounts() async {
    final period = _recentInboxPeriod();
    final recentIds =
        await _documentIdsInPeriod('documents', period.start, period.end);
    var archiveIds = const <String>[];
    try {
      archiveIds = await _documentIdsInPeriod(
        'documents_archive',
        period.start,
        period.end,
      );
    } catch (_) {}

    WaredRecentPeriodCounter.absorb(period.start, period.end, recentIds);
    WaredRecentPeriodCounter.absorb(period.start, period.end, archiveIds);

    final total = WaredRecentPeriodCounter.total(period.start, period.end);
    _publishRecentCounts(remaining: recentIds.length, total: total);
    _refreshRecentPeriodTotalFromArchive(period.start, period.end);
  }

  ({DateTime start, DateTime end}) _recentInboxPeriod() {
    if (Get.isRegistered<InboxControllerWared>()) {
      final period = Get.find<InboxControllerWared>().selectedPeriod.value;
      if (period != null) {
        return (
          start:
              DateTime(period.start.year, period.start.month, period.start.day),
          end: DateTime(period.end.year, period.end.month, period.end.day),
        );
      }
    }
    final range = RealApiMapper.defaultWaredWeekRange();
    return (start: range.from, end: range.to);
  }

  Future<List<String>> _documentIdsInPeriod(
    String table,
    DateTime start,
    DateTime end,
  ) async {
    final rows = await _db.readData(
      'SELECT document_id, document_date FROM $table',
    );
    final ids = <String>[];
    for (final row in rows) {
      final id = row['document_id']?.toString().trim() ?? '';
      if (id.isEmpty) continue;
      final parsed = DocumentDateTime.parse(row['document_date']?.toString());
      if (parsed == null ||
          !WaredRecentPeriodCounter.containsDay(parsed, start, end)) {
        continue;
      }
      ids.add(id);
    }
    return ids;
  }

  void _publishRecentCounts({required int remaining, required int total}) {
    final shownTotal = total < remaining ? remaining : total;
    totalDocuments.value = shownTotal;
    remainingDocuments.value = remaining;
    processedDocuments.value = shownTotal - remaining;
    uiTotalDocuments.value = shownTotal;
    uiRemainingDocuments.value = remaining;
  }

  void _refreshRecentPeriodTotalFromArchive(DateTime start, DateTime end) {
    final key = WaredRecentPeriodCounter.periodKey(start, end);
    if (WaredRecentPeriodCounter.fetchedPeriods.contains(key) ||
        WaredRecentPeriodCounter.fetchingPeriods.contains(key)) {
      return;
    }
    if (!Get.isRegistered<ConnectionService>() ||
        !Get.find<ConnectionService>().isOnline ||
        !Get.isRegistered<IApiService>()) {
      return;
    }

    WaredRecentPeriodCounter.fetchingPeriods.add(key);
    final token = _myServices.sharedPreferences.getString('token') ?? '';
    final api = Get.find<IApiService>();
    Future<void>(() async {
      try {
        final chunks = RealApiMapper.inclusiveDateRangeChunks(start, end);
        final ids = <String>{};
        for (final chunk in chunks) {
          final result = await api.getWaredArchiveDocuments(
            token,
            fromDate: RealApiMapper.formatPathDate(chunk.from),
            toDate: RealApiMapper.formatPathDate(chunk.to),
          );
          if (!result.isSuccess || result.data == null) return;
          ids.addAll(RealApiMapper.recentWaredDocIdsFromPayload(result.data!));
        }
        WaredRecentPeriodCounter.absorb(start, end, ids);
        WaredRecentPeriodCounter.fetchedPeriods.add(key);
        if (_recentPeriodKey() != key) return;
        final total = WaredRecentPeriodCounter.total(start, end);
        final remaining = uiRemainingDocuments.value;
        final shownTotal = total < remaining ? remaining : total;
        uiTotalDocuments.value = shownTotal;
        if (!isClosed) {
          totalDocuments.value = shownTotal;
          processedDocuments.value = shownTotal - remainingDocuments.value;
        }
      } catch (e) {
        debugPrint('[WARED-COUNT] تعذر جلب إجمالي أرشيف الفترة: $e');
      } finally {
        WaredRecentPeriodCounter.fetchingPeriods.remove(key);
      }
    });
  }

  String _recentPeriodKey() {
    final period = _recentInboxPeriod();
    return WaredRecentPeriodCounter.periodKey(period.start, period.end);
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

      await _bindMainDocumentFromDb(docId,
          preferOriginalOnly: _scope.source == WaredInboxSource.archive);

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
      rawOfficers = cache.officers.where((o) => !isLoggedInOfficer(o)).toList();
    } else {
      rawOfficers = await _db.readData('SELECT * FROM officers');
      rawOfficers = rawOfficers.where((o) => !isLoggedInOfficer(o)).toList();
    }

    print(
        '👮 [loadOfficers] excludeNid="$loggedInNid" مصدر=${cache.hasData ? "cache" : "SQLite"}');

    // استخدام rawOfficers عبر .then مزيّف لإبقاء منطق المعالجة كما هو
    await Future.value(rawOfficers).then((value) {
      print(
          '👮 [loadOfficers] نتيجة: ${value.length} ضابط → ${value.map((e) => e['officer_name']).toList()}');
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

  Future<void> toggleOfficerSelection(OfficerModel officer) async {
    await _toggleOfficerSelectionImpl(officer);
    scheduleDistributionAutoSave();
  }

  Future<void> _toggleOfficerSelectionImpl(OfficerModel officer) async {
    try {
      if (isRegularOfficer && officer.isDimmed) return;
      if (officers.isEmpty) {
        await loadOfficers();
      }

      final index =
          officers.indexWhere((o) => o.officerNid == officer.officerNid);
      if (index == -1) return;

      // Toggle selection
      final current = officers[index];
      final updatedOfficer = current.copyWith(isSelected: !current.isSelected);
      officers[index] = updatedOfficer;

      // Update selectedOfficers
      if (updatedOfficer.isSelected) {
        if (!selectedOfficers
            .any((o) => o.officerNid == updatedOfficer.officerNid)) {
          selectedOfficers.add(updatedOfficer);
        }

        // ضابط عادي = له شخصيًا فقط. رئيس الفرع = الفرع يظهر محدد في العرض.
        await _autoSetOfficerDistributionSettings(updatedOfficer);
        await _selectBranchIfOfficerIsHead(updatedOfficer);
      } else {
        selectedOfficers
            .removeWhere((o) => o.officerNid == updatedOfficer.officerNid);
        await _deselectBranchForOfficer(updatedOfficer.officerNid);
      }

      if (isRegularOfficer) {
        // للضابط العادي (غير المدير والنائب): الحفاظ على مكان الضابط في الجدول بدون نقله لأعلى
        selectedOfficers
            .assignAll(officers.where((o) => o.isSelected).toList());
        update();
        officers.refresh();
        selectedOfficers.refresh();
        return;
      }

      // Reorder list: selected (sorted) + unselected (sorted)
      final updatedList = List<OfficerModel>.from(officers);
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

  /// استرجاع اسم الفرع من شتى الجداول والـ cache
  Future<String> _resolveBranchName(String branchCode) async {
    final norm = RealApiMapper.normalizeNumericId(branchCode);
    if (norm == '17744') return 'إحاطة السيد المدير';
    if (norm == '17745') return 'إحاطة السيد النائب';

    final inBranches = branches.firstWhereOrNull(
      (b) =>
          b.branchCode == branchCode ||
          RealApiMapper.normalizeNumericId(b.branchCode) == norm,
    );
    if (inBranches != null && inBranches.branchName.trim().isNotEmpty) {
      return inBranches.branchName.trim();
    }

    final inDef = DefinitionCache.instance.branches.firstWhereOrNull(
      (b) =>
          b['branch_code']?.toString() == branchCode ||
          RealApiMapper.normalizeNumericId(b['branch_code']) == norm,
    );
    if (inDef != null &&
        (inDef['branch_name']?.toString().trim().isNotEmpty ?? false)) {
      return inDef['branch_name'].toString().trim();
    }

    try {
      final rows = await _db.readData(
        "SELECT branch_name FROM branches WHERE branch_code = '$branchCode' OR branch_code = '$norm' LIMIT 1",
      );
      if (rows.isNotEmpty &&
          rows.first['branch_name']?.toString().trim().isNotEmpty == true) {
        return rows.first['branch_name'].toString().trim();
      }
    } catch (_) {}

    try {
      final offRows = await _db.readData(
        "SELECT branch_name FROM officers WHERE (branch_code = '$branchCode' OR branch_code = '$norm') AND branch_name IS NOT NULL AND branch_name != '' LIMIT 1",
      );
      if (offRows.isNotEmpty &&
          offRows.first['branch_name']?.toString().trim().isNotEmpty == true) {
        return offRows.first['branch_name'].toString().trim();
      }
    } catch (_) {}

    try {
      final fromRows = await _db.readData(
        "SELECT from_dep_name FROM fromDepartments WHERE from_dep_code = '$branchCode' OR from_dep_code = '$norm' LIMIT 1",
      );
      if (fromRows.isNotEmpty &&
          fromRows.first['from_dep_name']?.toString().trim().isNotEmpty ==
              true) {
        return fromRows.first['from_dep_name'].toString().trim();
      }
    } catch (_) {}

    try {
      final unitRows = await _db.readData(
        "SELECT unit_name FROM units WHERE unit_code = '$branchCode' OR unit_code = '$norm' LIMIT 1",
      );
      if (unitRows.isNotEmpty &&
          unitRows.first['unit_name']?.toString().trim().isNotEmpty == true) {
        return unitRows.first['unit_name'].toString().trim();
      }
    } catch (_) {}

    return 'فرع $branchCode';
  }

  /// استرجاع بيانات الضابط الموزع عليه خارج نطاق القائمة الحالية
  Future<OfficerModel> _resolveOfficerInfo(
    String personNid,
    String? branchCode,
  ) async {
    final normNid = RealApiMapper.normalizeNumericId(personNid);

    final inOfficers = officers.firstWhereOrNull(
      (o) =>
          o.officerNid == personNid ||
          RealApiMapper.normalizeNumericId(o.officerNid) == normNid,
    );
    if (inOfficers != null) return inOfficers;

    final inDef = DefinitionCache.instance.officers.firstWhereOrNull(
      (o) =>
          o['officer_nid']?.toString() == personNid ||
          RealApiMapper.normalizeNumericId(o['officer_nid']) == normNid,
    );
    if (inDef != null) {
      return OfficerModel(
        officerNid: personNid,
        officerName: inDef['officer_name']?.toString() ?? '',
        rankName: inDef['rank_name']?.toString() ?? '',
        branchCode: inDef['branch_code']?.toString() ?? branchCode,
        branchName: inDef['branch_name']?.toString(),
      );
    }

    try {
      final rows = await _db.readData(
        "SELECT * FROM officers WHERE officer_nid = '$personNid' OR officer_nid = '$normNid' LIMIT 1",
      );
      if (rows.isNotEmpty) {
        return OfficerModel.fromMap(rows.first);
      }
    } catch (_) {}

    final loggedInNid = await _loggedInOfficerNid();
    if (loggedInNid.isNotEmpty && loggedInNid == normNid) {
      try {
        final loginStr = _myServices.sharedPreferences.getString('login_user');
        final userStr = _myServices.sharedPreferences.getString('user_data');
        Map<String, dynamic>? m;
        if (loginStr != null && loginStr.isNotEmpty) {
          final dec = json.decode(loginStr);
          if (dec is Map) m = Map<String, dynamic>.from(dec);
        } else if (userStr != null && userStr.isNotEmpty) {
          final dec = json.decode(userStr);
          if (dec is Map) m = Map<String, dynamic>.from(dec);
        }
        if (m != null) {
          final dName = m['display_name']?.toString().trim() ?? '';
          final bCode = (m['branch_code'] ?? branchCode)?.toString();
          final bName = (bCode != null && bCode.isNotEmpty)
              ? await _resolveBranchName(bCode)
              : '';
          if (dName.isNotEmpty) {
            return OfficerModel(
              officerNid: personNid,
              officerName: dName,
              rankName: '',
              branchCode: bCode,
              branchName: bName.isNotEmpty ? bName : null,
            );
          }
        }
      } catch (_) {}
    }

    try {
      final userRows = await _db.readData(
        "SELECT display_name, job_name, branch_code FROM users WHERE nid = '$personNid' OR nid = '$normNid' LIMIT 1",
      );
      if (userRows.isNotEmpty) {
        final dName = userRows.first['display_name']?.toString().trim() ?? '';
        final jName = userRows.first['job_name']?.toString().trim() ?? '';
        final bCode = (userRows.first['branch_code'] ?? branchCode)?.toString();
        final bName = (bCode != null && bCode.isNotEmpty)
            ? await _resolveBranchName(bCode)
            : '';
        if (dName.isNotEmpty || jName.isNotEmpty) {
          return OfficerModel(
            officerNid: personNid,
            officerName: dName.isNotEmpty ? dName : jName,
            rankName: '',
            branchCode: bCode,
            branchName:
                bName.isNotEmpty ? bName : (jName.isNotEmpty ? jName : null),
          );
        }
      }
    } catch (_) {}

    final bName = (branchCode != null && branchCode.isNotEmpty)
        ? await _resolveBranchName(branchCode)
        : '';
    return OfficerModel(
      officerNid: personNid,
      officerName: 'ضابط ($personNid)',
      rankName: '',
      branchCode: branchCode,
      branchName: bName.isNotEmpty ? bName : null,
    );
  }

  /// لو الضابط رئيس فرع: نعلّم الفرع في العرض فقط. الضابط العادي لا يعلّم فرعه.
  Future<void> _selectBranchIfOfficerIsHead(
    OfficerModel officer, {
    int? distributionType,
    String? isFromManager,
    String? isFromDeputy,
    bool? isDimmed,
  }) async {
    final nid = RealApiMapper.normalizeNumericId(officer.officerNid);
    if (nid.isEmpty) return;
    final branchIdx = branches.indexWhere(
      (b) => RealApiMapper.normalizeNumericId(b.branchHeadNid) == nid,
    );
    if (branchIdx == -1) return;
    final targetBranch = branches[branchIdx];
    final dim = isRegularOfficer &&
        ((isDimmed ?? officer.isDimmed) || !targetBranch.isSubBranch);
    await _applyDistributionToBranchCode(
      branchCode: targetBranch.branchCode,
      distributionType:
          distributionType ?? _parseDistributionType(officer.distributionType),
      isFromManager: isFromManager ?? officer.isFromManager,
      isFromDeputy: isFromDeputy ?? officer.isFromDeputy,
      isDimmed: dim,
    );
    if (!isRegularOfficer) {
      _reorderBranchesList(branches.toList());
    }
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
  Future<void> _applyDistributionToBranchCode({
    required String branchCode,
    required int distributionType,
    String? isFromManager,
    String? isFromDeputy,
    bool isDimmed = false,
  }) async {
    if (branchCode.isEmpty) return;
    final norm = RealApiMapper.normalizeNumericId(branchCode);
    final index = branches.indexWhere(
      (b) =>
          b.branchCode == branchCode ||
          RealApiMapper.normalizeNumericId(b.branchCode) == norm,
    );
    if (index == -1) {
      if (isRegularOfficer) {
        final bName = await _resolveBranchName(branchCode);
        final isManagerBriefing = norm == '17744' || branchCode == '17744';
        final newBranch = BranchModel(
          branchCode: branchCode,
          branchName: bName,
          branchHeadNid: '',
          isMainBranch: 1,
          isSelected: true,
          distributionType: isManagerBriefing ? 0 : distributionType,
          isFromManager: _mergeOriginFlag('0.0', isFromManager),
          isFromDeputy: _mergeOriginFlag('0.0', isFromDeputy),
          isDimmed: true,
        );
        branches.add(newBranch);
        selectedBranches.add(newBranch);
      }
      return;
    }

    final current = branches[index];
    final currentType = _parseDistributionType(current.distributionType);
    // إحاطة السيد المدير (17744): معلومية ثابتة دائمًا
    final isManagerBriefing = norm == '17744' || branchCode == '17744';
    final mergedType = isManagerBriefing
        ? 0
        : (distributionType == 1 || currentType == 1)
            ? 1
            : distributionType;
    final isOwnBranch =
        _ownBranchCodeNorm.isNotEmpty && norm == _ownBranchCodeNorm;
    // للضابط العادي: الأفرع التابعة له (IS_SUB == 1) تظل قابلة للتعديل حتى لو كانت
    // المكاتبة عائدة من الأرشيف بعلم قيادة منسوخ على كل الصفوف؛ فرعه نفسه وغير التابعين يبقون dimmed.
    final dim =
        isRegularOfficer && (isDimmed || isOwnBranch || !current.isSubBranch);
    final updatedBranch = current.copyWith(
      isSelected: true,
      distributionType: mergedType,
      isFromManager: _mergeOriginFlag(current.isFromManager, isFromManager),
      isFromDeputy: _mergeOriginFlag(current.isFromDeputy, isFromDeputy),
      isDimmed: dim,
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
      final incomingType =
          distributionType ?? _parseDistributionType(officer?.distributionType);

      Future<void> applyToBranch(int index) async {
        await _applyDistributionToBranchCode(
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
          await applyToBranch(toDepIdx);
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
          if (index != -1) await applyToBranch(index);
        }
        _reorderBranchesList(branches.toList());
      } else {
        // ثالثاً: ضابط عادي — فرعه الافتراضي
        final officerBranchCode = officer?.branchCode ?? '';
        if (officerBranchCode.isNotEmpty) {
          final branchIdx =
              branches.indexWhere((b) => b.branchCode == officerBranchCode);
          if (branchIdx != -1) await applyToBranch(branchIdx);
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
          if (isRegularOfficer && branch.isDimmed) continue;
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

        // Reorder the branches list to put selected branches at the top (للمدير والنائب فقط)
        if (!isRegularOfficer) {
          _reorderBranchesList(branches.toList());
        }
      } else {}
    } catch (e) {}
  }

  // Helper method to automatically set distribution type and end date for officer
  Future<void> _autoSetOfficerDistributionSettings(OfficerModel officer) async {
    try {
      // Check if this officer is a branch head
      final normOfficerNid =
          RealApiMapper.normalizeNumericId(officer.officerNid);
      final isBranchHead = normOfficerNid.isNotEmpty &&
          branches.any(
            (b) =>
                RealApiMapper.normalizeNumericId(b.branchHeadNid) ==
                normOfficerNid,
          );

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
      final forcedType =
          RealApiMapper.normalizeNumericId(branch.branchCode) == '17744' ||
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
      final normHeadNid =
          RealApiMapper.normalizeNumericId(branch.branchHeadNid);
      if (normHeadNid.isEmpty) return;

      // Find the officer who is the branch head
      final officerIndex = officers.indexWhere(
        (o) => RealApiMapper.normalizeNumericId(o.officerNid) == normHeadNid,
      );

      if (officerIndex != -1) {
        final updatedOfficer = officers[officerIndex].copyWith(
          distributionType: branch.distributionType,
        );
        officers[officerIndex] = updatedOfficer;

        final selectedOfficerIndex = selectedOfficers.indexWhere(
          (o) => RealApiMapper.normalizeNumericId(o.officerNid) == normHeadNid,
        );
        if (selectedOfficerIndex != -1) {
          selectedOfficers[selectedOfficerIndex] = updatedOfficer;
        }

        officers.refresh();
        selectedOfficers.refresh();
      }
    } catch (e) {}
  }

  // Helper method to synchronize officer with its related branch
  Future<void> _syncOfficerWithBranch(OfficerModel officer) async {
    try {
      final normOfficerNid =
          RealApiMapper.normalizeNumericId(officer.officerNid);
      if (normOfficerNid.isEmpty) return;

      // Find the branch where this officer is the branch head
      final branchIndex = branches.indexWhere(
        (b) =>
            RealApiMapper.normalizeNumericId(b.branchHeadNid) == normOfficerNid,
      );

      if (branchIndex != -1) {
        final relatedBranch = branches[branchIndex];
        final updatedBranch = relatedBranch.copyWith(
          distributionType: officer.distributionType,
        );
        branches[branchIndex] = updatedBranch;

        final normCode =
            RealApiMapper.normalizeNumericId(relatedBranch.branchCode);
        final selectedBranchIndex = selectedBranches.indexWhere(
          (b) =>
              b.branchCode == relatedBranch.branchCode ||
              RealApiMapper.normalizeNumericId(b.branchCode) == normCode,
        );
        if (selectedBranchIndex != -1) {
          selectedBranches[selectedBranchIndex] = updatedBranch;
        }

        branches.refresh();
        selectedBranches.refresh();
      }
    } catch (e) {}
  }

  // Method to update distribution type for both officers and branches with synchronization
  void updateDistributionType(dynamic item, int distributionType) {
    if (isRegularOfficer) {
      if (item is BranchModel && item.isDimmed) return;
      if (item is OfficerModel && item.isDimmed) return;
    }
    if (item is OfficerModel) {
      final normNid = RealApiMapper.normalizeNumericId(item.officerNid);
      final index = officers.indexWhere(
        (o) =>
            o.officerNid == item.officerNid ||
            (normNid.isNotEmpty &&
                RealApiMapper.normalizeNumericId(o.officerNid) == normNid),
      );
      if (index != -1) {
        final updatedOfficer =
            officers[index].copyWith(distributionType: distributionType);
        officers[index] = updatedOfficer;

        final selectedIndex = selectedOfficers.indexWhere(
          (o) =>
              o.officerNid == item.officerNid ||
              (normNid.isNotEmpty &&
                  RealApiMapper.normalizeNumericId(o.officerNid) == normNid),
        );
        if (selectedIndex != -1) {
          selectedOfficers[selectedIndex] = updatedOfficer;
        }

        _syncOfficerWithBranch(updatedOfficer);

        officers.refresh();
        selectedOfficers.refresh();
        scheduleDistributionAutoSave();
      }
    } else if (item is BranchModel) {
      final normCode = RealApiMapper.normalizeNumericId(item.branchCode);
      final index = branches.indexWhere(
        (b) =>
            b.branchCode == item.branchCode ||
            (normCode.isNotEmpty &&
                RealApiMapper.normalizeNumericId(b.branchCode) == normCode),
      );
      if (index != -1) {
        final updatedBranch =
            branches[index].copyWith(distributionType: distributionType);
        branches[index] = updatedBranch;

        final selectedIndex = selectedBranches.indexWhere(
          (b) =>
              b.branchCode == item.branchCode ||
              (normCode.isNotEmpty &&
                  RealApiMapper.normalizeNumericId(b.branchCode) == normCode),
        );
        if (selectedIndex != -1) {
          selectedBranches[selectedIndex] = updatedBranch;
        }

        _syncBranchWithOfficer(updatedBranch);

        branches.refresh();
        selectedBranches.refresh();
        scheduleDistributionAutoSave();
      }
    }
  }

  void _reorderOfficersList(List<OfficerModel> officersList) {
    try {
      // Ensure we create new lists to avoid reference issues
      final selectedItems = officersList.where((o) => o.isSelected).toList();
      final unselectedItems = officersList.where((o) => !o.isSelected).toList();

      if (isRegularOfficer) {
        selectedItems.sort((a, b) {
          if (a.isDimmed && !b.isDimmed) return -1;
          if (!a.isDimmed && b.isDimmed) return 1;
          return 0;
        });
      }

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
    final cache = DefinitionCache.instance;
    late List<Map<dynamic, dynamic>> rawBranches;

    if (cache.hasData) {
      rawBranches = List<Map<dynamic, dynamic>>.from(cache.branches);
    } else {
      rawBranches = await _db.readData('SELECT * FROM branches');
    }

    print('🌿 [loadBranches] مصدر=${cache.hasData ? "cache" : "SQLite"}');

    await Future.value(rawBranches).then((value) {
      print(
          '🌿 [loadBranches] نتيجة: ${value.length} فرع → ${value.map((e) => e['branch_name']).toList()}');
      final branchesList = value.map((e) => BranchModel.fromMap(e)).toList();
      if (managerLevel.value == '1') {
        branchesList.removeWhere((b) => b.branchCode == "17744");
      }
      if (isRegularOfficer) {
        _officerSubBranchCodes.clear();
        for (final b in branchesList) {
          if (!b.isSubBranch) continue;
          final c = RealApiMapper.normalizeNumericId(b.branchCode);
          if (c.isNotEmpty) _officerSubBranchCodes.add(c);
          if (b.branchCode.isNotEmpty) _officerSubBranchCodes.add(b.branchCode);
        }
      }
      // Restore selection state for previously selected branches
      if (selectedBranchCodes.isNotEmpty) {
        for (var i = 0; i < branchesList.length; i++) {
          if (selectedBranchCodes.contains(branchesList[i].branchCode)) {
            final prev = selectedBranches.firstWhereOrNull(
                (b) => b.branchCode == branchesList[i].branchCode);
            branchesList[i] = branchesList[i].copyWith(
              isSelected: true,
              distributionType:
                  prev?.distributionType ?? branchesList[i].distributionType,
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

  Future<void> toggleBranchSelection(BranchModel branch) async {
    await _toggleBranchSelectionImpl(branch);
    scheduleDistributionAutoSave();
  }

  Future<void> _toggleBranchSelectionImpl(BranchModel branch) async {
    try {
      if (isRegularOfficer && branch.isDimmed) return;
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
          branches[index] = updatedBranch;

          // Add to selectedBranches if not already there
          if (!selectedBranches
              .any((b) => b.branchCode == updatedBranch.branchCode)) {
            selectedBranches.add(updatedBranch);
          }

          // Automatically select officers who have the branch head NID
          await _selectBranchHeadOfficers(
            updatedBranch.branchHeadNid,
            distributionType: updatedBranch.distributionType,
          );

          // Auto-set distribution type and end date for the branch
          await _autoSetBranchDistributionSettings(updatedBranch);

          if (isRegularOfficer) {
            // للضابط العادي: الحفاظ على مكان الفرع في الجدول بدون نقله لأعلى
            selectedBranches
                .assignAll(branches.where((b) => b.isSelected).toList());
          } else {
            final updatedList = List<BranchModel>.from(branches);
            final latestBranch = updatedList.firstWhere(
              (b) => b.branchCode == updatedBranch.branchCode,
              orElse: () => updatedBranch,
            );
            // Create a completely new list with this branch at the top of the selected items
            final otherSelectedItems = updatedList
                .where((b) =>
                    b.isSelected && b.branchCode != latestBranch.branchCode)
                .toList();
            final unselectedItems =
                updatedList.where((b) => !b.isSelected).toList();

            // Create the final ordered list with the newly selected branch at the top
            final newList = [
              latestBranch,
              ...otherSelectedItems,
              ...unselectedItems
            ];

            // Update the observable list
            branches.assignAll(newList);

            // Update selectedBranches to match the new order
            selectedBranches.assignAll([latestBranch, ...otherSelectedItems]);
          }
        } else {
          // This is a deselection
          branches[index] = updatedBranch;

          // Remove from selectedBranches
          selectedBranches
              .removeWhere((b) => b.branchCode == updatedBranch.branchCode);
          // Automatically deselect officers who have the branch head NID
          await _deselectBranchHeadOfficers(updatedBranch.branchHeadNid);
          await _deselectOfficersOnBranch(updatedBranch.branchCode);

          if (!isRegularOfficer) {
            // Reorder the list normally للمدير والنائب فقط
            _reorderBranchesList(List<BranchModel>.from(branches));
          }
        }

        // Verify that reordering worked correctly (للمدير والنائب فقط)
        if (!isRegularOfficer &&
            branches.isNotEmpty &&
            updatedBranch.isSelected) {
          // The branch should now be at the top of the list
          final newIndex = branches
              .indexWhere((b) => b.branchCode == updatedBranch.branchCode);
          if (newIndex != 0) {
            // Force update the list again to make sure
            final latestBranch = branches.firstWhere(
              (b) => b.branchCode == updatedBranch.branchCode,
              orElse: () => updatedBranch,
            );
            final allSelected = branches.where((b) => b.isSelected).toList();
            final allUnselected = branches.where((b) => !b.isSelected).toList();

            // Move this branch to the top of the selected items
            allSelected
                .removeWhere((b) => b.branchCode == latestBranch.branchCode);

            // Create the final ordered list with the newly selected branch at the top
            final fixedList = [latestBranch, ...allSelected, ...allUnselected];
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
  Future<void> _selectBranchHeadOfficers(
    String branchHeadNid, {
    bool isDimmed = false,
    int? distributionType,
  }) async {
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
          final index = officers.indexWhere(
            (o) => RealApiMapper.normalizeNumericId(o.officerNid) == headNid,
          );
          if (index == -1) continue;
          final current = officers[index];
          final dim = isRegularOfficer &&
              (isDimmed || current.isDimmed || !current.isSubOfficer);
          final nextType = distributionType ?? current.distributionType;
          if (!current.isSelected ||
              current.isDimmed != dim ||
              current.distributionType != nextType) {
            final updatedOfficer = current.copyWith(
              isSelected: true,
              isDimmed: dim,
              distributionType: nextType,
            );
            officers[index] = updatedOfficer;

            final selIdx = selectedOfficers.indexWhere(
              (o) => RealApiMapper.normalizeNumericId(o.officerNid) == headNid,
            );
            if (selIdx == -1) {
              selectedOfficers.add(updatedOfficer);
            } else {
              selectedOfficers[selIdx] = updatedOfficer;
            }

            if (!current.isSelected && distributionType == null) {
              await _autoSetOfficerDistributionSettings(updatedOfficer);
            }
          }
        }

        if (!isRegularOfficer) {
          _reorderOfficersList(officers.toList());
        }
      }
    } catch (e) {}
  }

  /// بعد تحميل توزيعات الأفرع: علّم رؤساءها في واجهة الضباط (سايكل العرض)
  /// قبل أخذ لقطة المقارنة — مش كتأشيرة شخصية جديدة.
  Future<void> _selectBranchHeadsForSelectedBranches() async {
    final headDimmed = <String, bool>{};
    final headDistType = <String, int>{};
    void collect(BranchModel b) {
      final h = RealApiMapper.normalizeNumericId(b.branchHeadNid);
      if (h.isEmpty) return;
      final dim = isRegularOfficer && (b.isDimmed || !b.isSubBranch);
      headDimmed[h] = (headDimmed[h] ?? false) || dim;
      final bType = _parseDistributionType(b.distributionType);
      // الحفاظ على نوع التوزيع (أساسي=1 / معلومية=0) من الفرع للضابط رئيس الفرع
      if (headDistType[h] == null || bType == 1) {
        headDistType[h] = bType;
      }
    }

    for (final b in selectedBranches) {
      collect(b);
    }
    for (final b in branches.where((x) => x.isSelected)) {
      collect(b);
    }
    for (final entry in headDimmed.entries) {
      await _selectBranchHeadOfficers(
        entry.key,
        isDimmed: entry.value,
        distributionType: headDistType[entry.key],
      );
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
          if (isRegularOfficer && officer.isDimmed) continue;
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

        // Reorder the officers list to put selected officers at the top (للمدير والنائب فقط)
        if (!isRegularOfficer) {
          _reorderOfficersList(officers.toList());
        }
      } else {}
    } catch (e) {}
  }

  void _reorderBranchesList(List<BranchModel> branchesList) {
    try {
      // Ensure we create new lists to avoid reference issues
      final selectedItems = branchesList.where((b) => b.isSelected).toList();
      final unselectedItems = branchesList.where((b) => !b.isSelected).toList();

      if (isRegularOfficer) {
        selectedItems.sort((a, b) {
          if (a.isDimmed && !b.isDimmed) return -1;
          if (!a.isDimmed && b.isDimmed) return 1;
          return 0;
        });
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
    final parentDocId = documents[currentDocumentIndex.value].documentId;
    final result = await _db.readData(
        "SELECT * FROM $_relatedTable WHERE parent_document_id = '$parentDocId'");

    // Convert keys to String
    relatedDocument.value = result
        .map<Map<String, dynamic>>(
            (e) => e.map((key, value) => MapEntry(key.toString(), value)))
        .toList();

    relatedCount.value = relatedDocument.length;

    SyncResponseLogger.logRelatedForDocument(
      inbox: 'WARED-OPEN',
      parentDocId: parentDocId,
      relatedRows: relatedDocument.toList(),
    );

    if (relatedDocument.isEmpty) {
      relatedDocuments.value = [];
      relatedCount.value = 0;
      debugPrint('[WARED-OPEN] لا يوجد إيماء في SQLite للمكاتبة $parentDocId');
      return;
    }

    // Loop through all related documents and collect their files
    List<Map<String, dynamic>> allRelatedFiles = [];

    for (var doc in relatedDocument) {
      final relatedDocId = doc['document_id']?.toString() ?? '';
      if (relatedDocId.isNotEmpty) {
        final downloaded =
            await DocumentFileService.instance.ensureDocumentFile(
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
      relatedDocuments.value = [];
      debugPrint(
        '[WARED-OPEN] إيماء موجود في SQLite لكن لا ملفات للعرض — $parentDocId',
      );
    }
    relatedCount.value = relatedDocument.length;
  }

  void showOfficerComments(OfficerModel officer) {
    final initialComment = officer.distributionNote ?? "";
    final effectiveReadOnly =
        isReadOnly || (isRegularOfficer && officer.isDimmed);

    showCommentDialog(
      title: effectiveReadOnly
          ? "عرض تكليف ${officer.rankName} / ${officer.officerName}"
          : "تكليف ${officer.rankName} / ${officer.officerName}",
      initialComment: initialComment,
      isReadOnly: effectiveReadOnly,
      onSave: (newComment) {
        if (effectiveReadOnly) return;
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
          scheduleDistributionAutoSave();
        }
      },
    );
  }

  void updateAssignmentEndDate(dynamic item, String endDate) {
    if (isRegularOfficer && item is OfficerModel && item.isDimmed) return;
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
        scheduleDistributionAutoSave();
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
    if (isRegularOfficer) {
      final note = dist['distribution_note']?.toString().trim() ?? '';
      if (note == _branchDistMarker &&
          (dist['branch_code']?.toString().isNotEmpty ?? false)) {
        return false;
      }
      return true;
    }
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

    final personNid = _distPersonNid(dist['person_nid']);
    if (isRegularOfficer) {
      if (personNid.isEmpty) return true;
      return !officers.any(
        (o) => RealApiMapper.normalizeNumericId(o.officerNid) == personNid,
      );
    }

    final branchIndex = branches.indexWhere(
      (b) =>
          RealApiMapper.normalizeNumericId(b.branchCode) ==
              RealApiMapper.normalizeNumericId(branchCode) ||
          b.branchCode == branchCode,
    );
    if (branchIndex == -1) return false;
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
          if (isRegularOfficer && o.isDimmed) continue;
          officers[i] = o.copyWith(isSelected: false);
          selectedOfficers.removeWhere((x) => x.officerNid == o.officerNid);
          changed = true;
        }
      }
      if (changed && !isRegularOfficer) {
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
        print('   📌 فرع TO_DEP=$branchCode MAIN_FLAG=$distributionType '
            'from_mgr=$isFromManager from_deputy=$isFromDeputy');
        final normBranchCode = RealApiMapper.normalizeNumericId(branchCode);
        final isOwnBranch = _ownBranchCodeNorm.isNotEmpty &&
            normBranchCode == _ownBranchCodeNorm;
        final isSubBranchCode = _officerSubBranchCodes.contains(branchCode) ||
            _officerSubBranchCodes.contains(normBranchCode);
        final bool shouldDim =
            isRegularOfficer && (isOwnBranch || !isSubBranchCode);
        await _applyDistributionToBranchCode(
          branchCode: branchCode,
          distributionType: distributionType,
          isFromManager: isFromManager,
          isFromDeputy: isFromDeputy,
          isDimmed: shouldDim,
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
            final currentOfficer = officers[index];
            // الضباط التابعون للمستخدم (IS_SUB == 1) يمكن تعديل أو إلغاء تكليفهم
            // حتى بعد عودة المكاتبة من الأرشيف (لأن الأرشيف ينسخ علم القيادة على كل الصفوف).
            final shouldDim = isRegularOfficer && !currentOfficer.isSubOfficer;
            officers[index] = currentOfficer.copyWith(
              isSelected: true,
              distributionType: distributionType,
              distributionNote: distributionNote,
              assignmentEndDate: assignmentEndDate,
              isFromManager: isFromManager,
              isFromDeputy: isFromDeputy,
              isDimmed: shouldDim,
            );
            if (!selectedOfficers.any(
              (o) =>
                  RealApiMapper.normalizeNumericId(o.officerNid) == personNid,
            )) {
              selectedOfficers.add(officers[index]);
            }
            // رئيس الفرع المبعوت شخصيًا → الفرع يظهر محدد في تبويب الأفرع
            await _selectBranchIfOfficerIsHead(
              officers[index],
              distributionType: distributionType,
              isFromManager: isFromManager,
              isFromDeputy: isFromDeputy,
              isDimmed: shouldDim,
            );
          } else if (isRegularOfficer) {
            final resolvedOfficer = await _resolveOfficerInfo(
              personNid,
              dist['branch_code']?.toString(),
            );
            final dimmedOfficer = resolvedOfficer.copyWith(
              isSelected: true,
              distributionType: distributionType,
              distributionNote: distributionNote,
              assignmentEndDate: assignmentEndDate,
              isFromManager: isFromManager,
              isFromDeputy: isFromDeputy,
              isDimmed: true,
            );
            officers.add(dimmedOfficer);
            selectedOfficers.add(dimmedOfficer);
          }
        }
        _reorderOfficersList(officers.toList());
      }

      // سايكل العرض: رؤساء الأفرع المحددة يظهروا في تبويب الضباط قبل اللقطة
      await _selectBranchHeadsForSelectedBranches();

      // لباقي الضباط (غير المدير والنائب):
      // إظهار IS_SUB == 1 دائماً + إظهار الموزع لها المكاتبة (dimmed) فقط، وإزالة الباقي (IS_SUB == 0 وغير موزع لها)
      if (isRegularOfficer) {
        branches.removeWhere((b) => !b.isSubBranch && !b.isSelected);
        officers.removeWhere((o) => !o.isSubOfficer && !o.isSelected);
        _reorderBranchesList(branches.toList());
        _reorderOfficersList(officers.toList());
      }

      _captureDistributionPrimarySnapshot();
      _logDistributionButtonProbe(
        documentId: documentId,
        dbRows: allDistributions.length,
        dbBranches: branchRows.length,
      );
      unawaited(loadDistributionSteps());
      update();
    } catch (e) {
      debugPrint('❌ [loadDocumentDistributions] $e');
    }
  }

  /// تحميل مسار التوزيع للمكاتبة من endpoint: `POST api/ArchiveMobile/get_doc_timeline`
  /// يعمل لجميع شاشات الوارد الثلاث (الوارد حديثاً، أرشيف الوارد، الوارد بدون إحاطة).
  Future<void> loadDistributionSteps([
    DocumentModel? targetDoc,
    bool forceRefresh = false,
  ]) async {
    final doc = targetDoc ??
        ((currentDocumentIndex.value >= 0 &&
                currentDocumentIndex.value < documents.length)
            ? documents[currentDocumentIndex.value]
            : null);
    if (doc == null) {
      distributionSteps.clear();
      distributionStepsError.value = '';
      timelineSenderUnit.value = '';
      timelineSenderUnitDocId.value = '';
      return;
    }

    final documentId = doc.documentId.trim();
    if (documentId.isEmpty) {
      distributionSteps.clear();
      distributionStepsError.value = '';
      timelineSenderUnit.value = '';
      timelineSenderUnitDocId.value = '';
      return;
    }

    if (!forceRefresh) {
      if (_inFlightTimelineDocId == documentId) return;
      if (_loadedTimelineDocId == documentId &&
          (distributionSteps.isNotEmpty ||
              distributionStepsError.value.isEmpty)) {
        return;
      }
    }

    _inFlightTimelineDocId = documentId;
    isDistributionStepsLoading.value = true;
    distributionStepsError.value = '';
    if (timelineSenderUnitDocId.value != documentId) {
      timelineSenderUnit.value = '';
      timelineSenderUnitDocId.value = '';
    }

    final currentUserNid = await _loggedInOfficerNid();
    final currentUserName = await _loggedInOfficerDisplayName();
    final cacheKey = '$currentUserNid|$documentId';

    try {
      if (!_isOnlineMode || !Get.isRegistered<IApiService>()) {
        final cached = _timelineSessionCache[cacheKey];
        if (cached != null) {
          distributionSteps.assignAll(cached.steps);
          timelineSenderUnit.value = cached.senderUnit;
          timelineSenderUnitDocId.value = documentId;
          _loadedTimelineDocId = documentId;
        } else {
          distributionSteps.clear();
          distributionStepsError.value =
              'لا يوجد اتصال بالسيرفر لعرض مسار التوزيع';
        }
        return;
      }

      final calcTnzUnitCode = await _resolveCalcTnzUnitCode();
      if (calcTnzUnitCode.isEmpty) {
        distributionSteps.clear();
        distributionStepsError.value =
            'تعذر تحديد كود الوحدة لجلب مسار التوزيع';
        return;
      }

      final api = Get.find<IApiService>();
      final result = await api.getDocTimeline(
        calcTnzUnitCode: calcTnzUnitCode,
        docId: documentId,
      );

      if (result.isSuccess) {
        final steps = DistributionStepModel.parseTimelineApi(
          result.data,
          currentUserNid: currentUserNid,
          currentUserName: currentUserName,
        );
        final senderUnit =
            DistributionStepModel.extractSenderUnitFromTimelineApi(result.data);
        _timelineSessionCache[cacheKey] = (
          steps: steps,
          senderUnit: senderUnit,
        );
        distributionSteps.assignAll(steps);
        timelineSenderUnit.value = senderUnit;
        timelineSenderUnitDocId.value = documentId;
        _loadedTimelineDocId = documentId;
        distributionStepsError.value = '';
      } else {
        final cached = _timelineSessionCache[cacheKey];
        if (cached != null && cached.steps.isNotEmpty) {
          distributionSteps.assignAll(cached.steps);
          timelineSenderUnit.value = cached.senderUnit;
          timelineSenderUnitDocId.value = documentId;
        } else {
          distributionSteps.clear();
          distributionStepsError.value =
              result.error ?? 'تعذر تحميل مسار التوزيع من السيرفر';
        }
      }
      update();
    } catch (e, st) {
      debugPrint('❌ [loadDistributionSteps] خطأ: $e\n$st');
      final cached = _timelineSessionCache[cacheKey];
      if (cached != null && cached.steps.isNotEmpty) {
        distributionSteps.assignAll(cached.steps);
        timelineSenderUnit.value = cached.senderUnit;
        timelineSenderUnitDocId.value = documentId;
      } else {
        distributionSteps.clear();
        distributionStepsError.value = 'حدث خطأ أثناء تحميل مسار التوزيع';
      }
    } finally {
      if (_inFlightTimelineDocId == documentId) {
        _inFlightTimelineDocId = null;
      }
      isDistributionStepsLoading.value = false;
    }
  }

  /// اسم المستخدم المسجّل دخولاً (احتياطي عند غياب `PersonCode` في صف مسار التوزيع).
  Future<String> _loggedInOfficerDisplayName() async {
    try {
      for (final prefKey in const ['login_user', 'user_data']) {
        final raw = _myServices.sharedPreferences.getString(prefKey);
        if (raw == null || raw.isEmpty) continue;
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          final m = Map<String, dynamic>.from(decoded);
          for (final key in const [
            'display_name',
            'DISPLAY_NAME',
            'off_name',
            'OFF_NAME',
          ]) {
            final value = m[key]?.toString().trim() ?? '';
            if (value.isNotEmpty) return value;
          }
        }
      }
      final rows = await _db.readData(
        'SELECT display_name FROM users WHERE role = 3 LIMIT 1',
      );
      if (rows.isNotEmpty) {
        final name = rows.first['display_name']?.toString().trim() ?? '';
        if (name.isNotEmpty) return name;
      }
    } catch (_) {}
    return '';
  }

  /// استخراج `CALC_TNZ_UNIT_CODE` الخاص بالوحدة لإرساله لـ `get_doc_timeline`.
  Future<String> _resolveCalcTnzUnitCode() async {
    try {
      final loginUserJson =
          _myServices.sharedPreferences.getString('login_user');
      if (loginUserJson != null && loginUserJson.isNotEmpty) {
        final decoded = jsonDecode(loginUserJson);
        if (decoded is Map) {
          final loginUser = Map<String, dynamic>.from(decoded);
          for (final key in const [
            'calc_tnz_unit_code',
            'CALC_TNZ_UNIT_CODE',
            'hia_unit_code',
            'HIA_UNIT_CODE',
            'sader_unit_code',
            'unit_code',
            'branch_code',
          ]) {
            final value = RealApiMapper.normalizeNumericId(loginUser[key]);
            if (value.isNotEmpty) return value;
          }
        }
      }

      final unitRows =
          await _db.readData('SELECT unit_code FROM units LIMIT 1');
      if (unitRows.isNotEmpty && unitRows.first['unit_code'] != null) {
        final value =
            RealApiMapper.normalizeNumericId(unitRows.first['unit_code']);
        if (value.isNotEmpty) return value;
      }

      final userRows = await _db.readData(
        'SELECT branch_code FROM users WHERE role = 3 LIMIT 1',
      );
      if (userRows.isNotEmpty && userRows.first['branch_code'] != null) {
        final value =
            RealApiMapper.normalizeNumericId(userRows.first['branch_code']);
        if (value.isNotEmpty) return value;
      }
    } catch (e) {
      debugPrint('❌ [_resolveCalcTnzUnitCode] خطأ: $e');
    }
    return '';
  }

  void _logDistributionButtonProbe({
    required String documentId,
    required int dbRows,
    required int dbBranches,
  }) {
    final shown = branches.where((branch) => branch.isSelected).length;
    final arrival =
        WaredDistributionArrival.lookup(_documentsTable, documentId);
    final verdict = _distributionButtonVerdict(
      arrival: arrival,
      dbRows: dbRows,
      shownBranches: shown,
    );
    print('═══════════════════════════════════════════════════════');
    print('[DIST-BTN] زر التوزيع  مكاتبة=$documentId');
    print('  جدول المكاتبات=$_documentsTable');
    print('  جدول التوزيعات=$_distributionsTable');
    if (arrival == null) {
      print('  رد السيرفر في الجلسة: مش متسجل');
    } else {
      print(
        '  رد السيرفر: DISTRIBUTIONSDOCS موجود=${arrival.keyPresent} '
        'إجمالي=${arrival.responseTotal} لهذه المكاتبة=${arrival.forThisDoc} '
        'اتحفظ=${arrival.inserted}',
      );
      print('  مفاتيح الرد: [${arrival.responseKeys}]');
    }
    print('  SQLite: سجلات=$dbRows أفرع=$dbBranches');
    print('  أفرع معلّمة على الشاشة: $shown');
    print('  الحكم: $verdict');
    print('═══════════════════════════════════════════════════════');
  }

  String _distributionButtonVerdict({
    required WaredDistributionArrival? arrival,
    required int dbRows,
    required int shownBranches,
  }) {
    if (arrival == null) {
      return 'مفيش رد متسجل في الجلسة. اضغط فلتر أمانة بدون إحاطة تاني، افتح المكاتبة، وبعدين زر التوزيع.';
    }
    if (!arrival.keyPresent || arrival.responseTotal == 0) {
      return 'التوزيعات مش جاية من السيرفر.';
    }
    if (arrival.forThisDoc == 0) {
      return 'الرد فيه توزيعات، لكن ولا واحدة مربوطة بالمكاتبة دي.';
    }
    if (dbRows == 0) {
      return 'الرد فيه أفرع للمكاتبة دي، والحفظ محطّهاش في الجدول.';
    }
    if (shownBranches == 0) {
      return 'الأفرع وصلت واتحفظت، والشاشة مش معلّماها.';
    }
    return 'الأفرع جاية وظاهرة على الشاشة.';
  }

  /// [autoSave]: حفظ تلقائي بعد كل تغيير — يكتب صفوف التوزيع في SQLite فقط
  /// من غير ما يعلّم المكاتبة للرفع (is_distributed / is_changed).
  Future<void> saveDistribution({
    bool markFromDeputy = false,
    bool autoSave = false,
  }) async {
    if (isReadOnly) return;
    try {
      print(
          '🔄 [saveDistribution] بدء حفظ التوزيعات markFromDeputy=$markFromDeputy');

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
      if (branchesChanged || officersChanged || !markFromDeputy) {
        await _setDistributionActedFlag(documentId, acted: branchesChanged);
      }

      // الحفظ اليدوي/الإرسال نهائي → اللقطة الأصلية المحفوظة مبقتش لازمة
      if (!autoSave) _originalDistributionBaseline.remove(documentId);

      // الحفظ التلقائي لازم يكتب دايماً (حتى لو رجع التحديد للأصل) عشان الـ DB ما تفضلش بتحديد قديم
      if (!autoSave && !branchesChanged && !officersChanged) {
        if (markFromDeputy) {
          await _db.updateData(
            "UPDATE $_distributionsTable SET is_from_deputy = '1' "
            "WHERE document_id = '$documentId'",
          );
          print(
            'saveDistribution: وُسمت التوزيعات الحالية is_from_deputy=1 '
            '(بدون إعادة كتابة)',
          );
        } else {
          print('saveDistribution: تخطي إعادة الكتابة — لا تغيير مقابل DB '
              '(ownBranch=$_ownBranchCodeNorm)');
        }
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
        final isFromDeputy =
            markFromDeputy ? '1' : (branch.isFromDeputy?.toString() ?? '0');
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
            final savedFromDeputy = markFromDeputy
                ? '1'
                : '${existingDistribution['is_from_deputy']}';
            final insertQuery =
                "INSERT INTO $_distributionsTable (document_id, person_nid, branch_code, distribution_note, distribution_type, assignment_end_date, is_from_manager, is_from_deputy, is_main) VALUES ('$documentId', $personNidValue, '${existingDistribution['branch_code']}', '$_branchDistMarker', '$savedDistributionType', '${existingDistribution['assignment_end_date']}', '${existingDistribution['is_from_manager']}', '$savedFromDeputy', '1')";
            await _db.insertData(insertQuery);
            print(
                '      ℹ️ تم إعادة حفظ توزيعة موجودة: ${branch.branchName} (distribution_type=$savedDistributionType, is_from_manager=${existingDistribution['is_from_manager']}, is_from_deputy=$savedFromDeputy)');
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
        final isFromDeputy =
            markFromDeputy ? '1' : (officer.isFromDeputy?.toString() ?? '0');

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
            final savedFromDeputy = markFromDeputy
                ? '1'
                : '${existingDistribution['is_from_deputy']}';
            final insertQuery =
                "INSERT INTO $_distributionsTable (document_id, person_nid, branch_code, distribution_note, distribution_type, assignment_end_date, is_from_manager, is_from_deputy, is_main) VALUES ('$documentId', '${officer.officerNid}', '${officer.branchCode}', '$officerComment', '$officerType', '$assignmentEndDate', '${existingDistribution['is_from_manager']}', '$savedFromDeputy', '1')";
            await _db.insertData(insertQuery);
            print(
                '      ℹ️ تم إعادة حفظ officer موجود: ${officer.officerName} (is_from_manager=${existingDistribution['is_from_manager']}, is_from_deputy=$savedFromDeputy)');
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
      if (autoSave) {
        unawaited(loadDistributionSteps(null, true));
        return;
      }

      _calculateDocumentCounts();

      await _db.updateData(
        "UPDATE $_documentsTable SET is_distributed = 1, is_changed = 1, "
        "server_synced_at = NULL, "
        "last_modified = '${DateTime.now().toLocal().add(const Duration(hours: 3))}' "
        "WHERE document_id = '$documentId'",
      );
      unawaited(loadDistributionSteps(null, true));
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

  /// هل المكاتبة الحالية تحتوي على أي أفرع أو توزيعات موجهة (سواء في الذاكرة أو قاعدة البيانات)؟
  Future<bool> hasDistributionsForCurrentDocument() async {
    if (documents.isEmpty) return false;
    final idx = currentDocumentIndex.value;
    if (idx < 0 || idx >= documents.length) return false;

    await _refreshOwnBranchCode();

    // 1. هل توجد أفرع أو ضباط محددين في التحديد الحالي بالذاكرة (باستثناء فرع المستخدم نفسه)؟
    final currentBranches =
        _branchCodesExcludingOwn(_currentSelectedBranchCodes());
    final currentOfficers = _personalOfficerNids(_currentSelectedOfficerNids());

    debugPrint(
      '🔍 [hasDistributionsForCurrentDocument] الذاكرة: '
      'branches=$currentBranches officers=$currentOfficers own=$_ownBranchCodeNorm',
    );

    if (currentBranches.isNotEmpty || currentOfficers.isNotEmpty) {
      return true;
    }

    // 2. هل توجد توزيعات مسجلة مسبقاً في قاعدة البيانات للمكاتبة (باستثناء فرع المستخدم نفسه)؟
    final documentId = documents[idx].documentId;
    if (documentId.isEmpty) return false;

    try {
      final db = await _readDbDistributionSets(documentId);
      final dbBranches = _branchCodesExcludingOwn(db.branchCodes);
      final dbOfficers = db.personalOfficerNids;

      debugPrint(
        '🔍 [hasDistributionsForCurrentDocument] قاعدة البيانات: '
        'dbBranches=$dbBranches dbOfficers=$dbOfficers',
      );

      if (dbBranches.isNotEmpty || dbOfficers.isNotEmpty) {
        return true;
      }
    } catch (e) {
      debugPrint('[hasDistributionsForCurrentDocument] خطأ فحص التوزيعات: $e');
    }

    return false;
  }

  /// لقطة الأفرع/الضباط بعد تحميل المكاتبة — تُعاد لكل document_id.
  void _captureDistributionPrimarySnapshot() {
    if (documents.isEmpty) return;
    final docId = documents[currentDocumentIndex.value].documentId;
    _primarySnapshotDocumentId = docId;
    // لو المكاتبة اتحفظ فيها تلقائياً قبل كده، نرجع للقطة الأصلية مش للمحفوظ
    final saved = _originalDistributionBaseline[docId];
    if (saved != null) {
      primarySelectedBranches
        ..clear()
        ..addAll(saved.branches);
      _primaryOfficerNids
        ..clear()
        ..addAll(saved.officers);
      return;
    }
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

  /// قراءة أكواد الأفرع / الضباط الشخصيين وتفاصيلهم من SQLite للمكاتبة.
  Future<
      ({
        Set<String> branchCodes,
        Set<String> personalOfficerNids,
        Map<String, int> branchTypes,
        Map<String, int> officerTypes,
        Map<String, String> officerNotes,
        Map<String, String> officerEndDates,
      })> _readDbDistributionSets(String documentId) async {
    final escId = documentId.replaceAll("'", "''");
    final rows = await _db.readData(
      "SELECT * FROM $_distributionsTable WHERE document_id = '$escId'",
    );
    final branchCodes = <String>{};
    final officerNids = <String>{};
    final branchTypes = <String, int>{};
    final officerTypes = <String, int>{};
    final officerNotes = <String, String>{};
    final officerEndDates = <String, String>{};

    for (final dist in rows) {
      final code =
          RealApiMapper.normalizeNumericId(dist['branch_code']?.toString());
      final distType = _parseDistributionType(dist['distribution_type']);
      if (_isBranchDistributionRow(dist) && code.isNotEmpty) {
        branchCodes.add(code);
        branchTypes[code] = distType;
      }
      if (_isOfficerDistributionRow(dist)) {
        final nid = _distPersonNid(dist['person_nid']);
        if (nid.isNotEmpty) {
          officerNids.add(nid);
          officerTypes[nid] = distType;
          officerNotes[nid] =
              (dist['distribution_note']?.toString() ?? '').trim();
          officerEndDates[nid] =
              (dist['assignment_end_date']?.toString() ?? '').trim();
        }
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
      branchTypes: branchTypes,
      officerTypes: officerTypes,
      officerNotes: officerNotes,
      officerEndDates: officerEndDates,
    );
  }

  /// مقارنة التحديد الحالي مع اللقطة الأصلية أو صفوف DB — للتحقق من أي تعديل فعلي في الأفرع أو الضباط أو نوع التوزيع.
  Future<({bool branches, bool officers})> _selectionChangedVsDb(
    String documentId,
  ) async {
    final db = await _readDbDistributionSets(documentId);
    final currentBranches =
        _branchCodesExcludingOwn(_currentSelectedBranchCodes());
    final currentOfficers = _personalOfficerNids(_currentSelectedOfficerNids());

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

    // التحقق من تغيّر نوع التوزيع (أساسي / معلومية) للأفرع المحددة مقابل DB
    var branchDetailsChanged = false;
    for (final b in branches.where((x) => x.isSelected)) {
      final code = RealApiMapper.normalizeNumericId(b.branchCode);
      if (code.isEmpty || code == _ownBranchCodeNorm) continue;
      if (managerLevel.value == '1' && (code == '17744' || code == '17745')) {
        continue;
      }
      final dbType = db.branchTypes[code];
      final uiType = _parseDistributionType(b.distributionType);
      if (dbType != null && dbType != uiType) {
        branchDetailsChanged = true;
        break;
      }
    }

    // التحقق من تغيّر نوع التوزيع (أساسي / معلومية) أو الملاحظة أو تاريخ الانتهاء للضباط المحددين مقابل DB
    var officerDetailsChanged = false;
    for (final o in officers.where((x) => x.isSelected)) {
      final nid = RealApiMapper.normalizeNumericId(o.officerNid);
      if (nid.isEmpty) continue;
      final dbType = db.officerTypes[nid];
      final uiType = _parseDistributionType(o.distributionType);
      if (dbType != null && dbType != uiType) {
        officerDetailsChanged = true;
        break;
      }
      final dbNote = db.officerNotes[nid];
      final uiNote = (o.distributionNote ?? '').trim();
      if (dbNote != null && dbNote != uiNote) {
        officerDetailsChanged = true;
        break;
      }
      final dbDate = db.officerEndDates[nid];
      final uiDate = (o.assignmentEndDate ?? '').trim();
      if (dbDate != null && uiDate.isNotEmpty && dbDate != uiDate) {
        officerDetailsChanged = true;
        break;
      }
    }

    final branchesChanged =
        !setEquals(currentBranches, originalBranches) || branchDetailsChanged;
    final officersChanged =
        !setEquals(currentOfficers, originalOfficers) || officerDetailsChanged;
    print(
      '[dist-vs-db] branchesChanged=$branchesChanged (details=$branchDetailsChanged) '
      'officersChanged=$officersChanged (details=$officerDetailsChanged) '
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
        final syncResult = source.isDirectionBranch
            ? await syncArchiveWared(
                documentId,
                syncContext: contextLabel,
                documentsTable: docsTable,
                distributionsTable: distTable,
              )
            : await syncAfterEdit(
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
              source.isDirectionBranch ? 'تم الحفظ محلياً' : 'تم التعديل',
              source.isDirectionBranch
                  ? 'سيتم التوزيع عند توفر الاتصال بالإنترنت'
                  : '',
              isSuccess: true,
            );
            return;
          }
          if (source.isDirectionBranch) {
            await _rollbackFailedDirectionBranchDistribution(
              documentId,
              docsTable: docsTable,
              distTable: distTable,
            );
          }
          showStatusSnackbar(
            'فشلت المزامنة مع السيرفر',
            detail.isEmpty
                ? 'تعذر رفع المكاتبة — الحفظ المحلي ما زال موجودًا'
                : detail,
            isSuccess: false,
          );
          return;
        }

        if (source.isDirectionBranch) {
          showStatusSnackbar(
            'تم الحفظ',
            'تم التوزيع والحفظ بنجاح',
            isSuccess: true,
          );
        }

        if (!isClosed && !source.isDirectionBranch) {
          removeDocumentFromNavigationList(documentId);
        }

        // دائمًا (حتى لو اتقفل الـ controller بعد التنقّل) — يحدّث عداد الـ AppBar المشترك
        if (source.isNoBriefingInbox ||
            source.isDirectionBranch ||
            source == WaredInboxSource.recent) {
          await _calculateDocumentCounts();
        }

        if (source.isNoBriefingInbox) {
          if (Get.isRegistered<InboxControllerWaredNoBriefing>()) {
            await Get.find<InboxControllerWaredNoBriefing>().loadDocuments();
          }
          return;
        }

        if (source.isDirectionBranch) {
          if (Get.isRegistered<InboxControllerWaredDirectionBranch>()) {
            await Get.find<InboxControllerWaredDirectionBranch>()
                .loadDocuments();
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
          // بعد ريفرش القائمة: أعد العدّ (الـ purge خلّص)
          await _calculateDocumentCounts();
          // Wareddocs/Saderdocs في الخلفية — مش جزء من انتظار الإرسال.
          _refreshInboxesFromServerInBackground();
        }
      } catch (e) {
        debugPrint('📡 [enqueueSyncDocumentById/wared] خطأ: $e');
      }
    });
  }

  /// إرسال للمدير في الخلفية بعد الحفظ والتحريق المحلي.
  void enqueueSendToManagerAfterSave({String? syncContext}) {
    if (isReadOnly || documents.isEmpty) return;
    final documentId = documents[currentDocumentIndex.value].documentId;
    enqueueSendToManagerDocumentById(documentId, syncContext: syncContext);
  }

  /// إرسال مكاتبة محددة للمدير في الخلفية.
  void enqueueSendToManagerDocumentById(
    String documentId, {
    String? syncContext,
  }) {
    if (isReadOnly || documentId.isEmpty) return;
    final contextLabel = syncContext ?? 'إرسال للمدير';
    final docsTable = _documentsTable;
    final distTable = _distributionsTable;
    final filesTable = _filesTable;
    final source = _scope.source;

    Future(() async {
      try {
        final syncResult = await sendToManagerAfterEdit(
          documentId,
          syncContext: contextLabel,
          documentsTable: docsTable,
          distributionsTable: distTable,
          filesTable: filesTable,
        );
        debugPrint(
          '📡 [enqueueSendToManagerDocumentById/wared] success=${syncResult.success} '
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
              'سيتم الإرسال للمدير عند توفر الاتصال بالإنترنت',
              isSuccess: true,
            );
            return;
          }

          showStatusSnackbar(
            'فشل الإرسال للمدير',
            detail.isEmpty
                ? 'تعذر رفع المكاتبة للمدير — الحفظ المحلي ما زال موجودًا'
                : detail,
            isSuccess: false,
          );
          return;
        }

        showStatusSnackbar(
          'تم الإرسال للمدير بنجاح',
          '',
          isSuccess: true,
        );

        if (!isClosed && !source.isDirectionBranch) {
          removeDocumentFromNavigationList(documentId);
        }

        if (source.isNoBriefingInbox ||
            source.isDirectionBranch ||
            source == WaredInboxSource.recent) {
          await _calculateDocumentCounts();
        }

        if (source.isNoBriefingInbox) {
          if (Get.isRegistered<InboxControllerWaredNoBriefing>()) {
            await Get.find<InboxControllerWaredNoBriefing>().loadDocuments();
          }
        }

        if (source.isDirectionBranch) {
          if (Get.isRegistered<InboxControllerWaredDirectionBranch>()) {
            await Get.find<InboxControllerWaredDirectionBranch>()
                .loadDocuments();
          }
        }

        if (source == WaredInboxSource.recent) {
          if (Get.isRegistered<InboxControllerWared>()) {
            await Get.find<InboxControllerWared>().applyAllFilters();
          }
          if (!isClosed) {
            try {
              await prepareNavigationList();
            } catch (_) {}
          }
          await _calculateDocumentCounts();
          _refreshInboxesFromServerInBackground();
        }
      } catch (e) {
        debugPrint('📡 [enqueueSendToManagerDocumentById/wared] خطأ: $e');
      }
    });
  }

  /// بعد نجاح الرفع: ريفرش السيرفر بدون تعطيل واجهة الإرسال (مع احترام WaredSyncedAway).
  void _refreshInboxesFromServerInBackground() {
    if (!Get.isRegistered<DocumentSyncOrchestrator>()) return;
    Future(() async {
      try {
        await Get.find<DocumentSyncOrchestrator>()
            .refreshInboxesFromServer(honorSyncedAway: true);
        if (!isClosed) {
          try {
            await prepareNavigationList();
            await _calculateDocumentCounts();
          } catch (_) {}
        }
      } catch (e) {
        debugPrint('📡 [refreshInboxes background/wared] $e');
      }
    });
  }

  Future<void> _rollbackFailedDirectionBranchDistribution(
    String documentId, {
    required String docsTable,
    required String distTable,
  }) async {
    final sanitizedId = documentId.trim().replaceAll("'", "''");
    if (sanitizedId.isEmpty) return;
    try {
      await _db.updateData(
        "UPDATE $docsTable SET is_distributed = 0, is_changed = 0, "
        "server_synced_at = NULL WHERE document_id = '$sanitizedId'",
      );
      await _db.deleteData(
        "DELETE FROM $distTable WHERE document_id = '$sanitizedId'",
      );
      await _calculateDocumentCounts();
      if (Get.isRegistered<InboxControllerWaredDirectionBranch>()) {
        await Get.find<InboxControllerWaredDirectionBranch>().loadDocuments();
      }
      debugPrint(
        '↩️ [rollbackDirectionBranch] تم إرجاع المكاتبة $sanitizedId إلى وارد جديد بعد فشل الرفع للسيرفر',
      );
    } catch (e) {
      debugPrint('⚠️ [rollbackDirectionBranch] خطأ أثناء التراجع: $e');
    }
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

    final syncResult = inboxSource.isDirectionBranch
        ? await syncArchiveWared(
            documentId,
            syncContext: syncContext ?? inboxScopeLabel,
            documentsTable: docsTable,
            distributionsTable: distTable,
          )
        : await syncAfterEdit(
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

    if (!syncResult.success) {
      if (inboxSource.isDirectionBranch) {
        final detail = (syncResult.message ?? '').trim();
        final isOffline = detail == 'غير متصل' ||
            detail.contains('غير متصل') ||
            !Get.isRegistered<ConnectionService>() ||
            !Get.find<ConnectionService>().isOnline;
        if (!isOffline) {
          await _rollbackFailedDirectionBranchDistribution(
            documentId,
            docsTable: docsTable,
            distTable: distTable,
          );
        }
      }
      return false;
    }

    if (inboxSource.isNoBriefingInbox || inboxSource == WaredInboxSource.recent) {
      removeDocumentFromNavigationList(documentId);
    }
    if (inboxSource.isNoBriefingInbox ||
        inboxSource.isDirectionBranch ||
        inboxSource == WaredInboxSource.recent) {
      await _calculateDocumentCounts();
    }

    if (inboxSource.isNoBriefingInbox) {
      if (Get.isRegistered<InboxControllerWaredNoBriefing>()) {
        await Get.find<InboxControllerWaredNoBriefing>().loadDocuments();
      }
      return true;
    }

    if (inboxSource.isDirectionBranch) {
      if (Get.isRegistered<InboxControllerWaredDirectionBranch>()) {
        await Get.find<InboxControllerWaredDirectionBranch>().loadDocuments();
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

  final Map<String, String> _chosenTasheratNotesByDoc = {};

  String? chosenTasheratNotesFor(String documentId) =>
      _chosenTasheratNotesByDoc[documentId];

  void persistChosenTasheratNotesFor(String documentId, String text) {
    if (text.trim().isEmpty) {
      _chosenTasheratNotesByDoc.remove(documentId);
    } else {
      _chosenTasheratNotesByDoc[documentId] = text;
    }
  }

  void clearChosenTasheratNotesFor(String documentId) {
    _chosenTasheratNotesByDoc.remove(documentId);
  }

  void clearTasheratSelectionFor(String documentId) {
    _tasheratSelectionByDoc.remove(documentId);
    selectedTasherat.clear();
    clearFollowUpFor(documentId);
    _chosenTasheratNotesByDoc.remove(documentId);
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
      final loginUserJson =
          _myServices.sharedPreferences.getString('login_user');
      if (loginUserJson != null && loginUserJson.isNotEmpty) {
        final loginUser =
            Map<String, dynamic>.from(jsonDecode(loginUserJson) as Map);
        final code = RealApiMapper.normalizeNumericId(
            loginUser['branch_code'] ?? loginUser['BRANCH_NO']);
        if (code.isNotEmpty) return code;
      }
      final nid = await _loggedInOfficerNid();
      if (nid.isNotEmpty) {
        final esc = nid.replaceAll("'", "''");
        final rows = await _db.readData(
            "SELECT branch_code FROM users WHERE nid = '$esc' LIMIT 1");
        if (rows.isNotEmpty) {
          final code =
              RealApiMapper.normalizeNumericId(rows.first['branch_code']);
          if (code.isNotEmpty) return code;
        }
      }
      final rows = await _db
          .readData('SELECT branch_code FROM users WHERE role = 3 LIMIT 1');
      if (rows.isNotEmpty) {
        final code =
            RealApiMapper.normalizeNumericId(rows.first['branch_code']);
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
      final rows =
          await _db.readData('SELECT nid FROM users WHERE role = 3 LIMIT 1');
      if (rows.isNotEmpty) {
        final nid = RealApiMapper.normalizeNumericId(rows.first['nid']);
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
        final code = (tm['DCSN_STMT_CODE'] ?? tm['tasherat_code'] ?? tm['code'])
                ?.toString()
                .trim() ??
            '';
        final name = (tm['DCSN_STMT_NAME'] ?? tm['tasherat_name'] ?? tm['name'])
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
      print(
          '📋 [_refreshTasheratDefinitionsFromServer] عدد=${tasherat.length}');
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
        await _db
            .deleteData("DELETE FROM tasherat WHERE tasherat_code = '$code'");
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

      if (managerLevel.value == '1') {
        await _db.updateData(
          "UPDATE $_documentsTable SET manager_notes = '$escapedText', "
          "follow_up_flag = $flag, follow_up_date = '$dateValue', "
          "is_changed = 1, server_synced_at = NULL "
          "WHERE document_id = '$documentId'",
        );
      } else {
        await _db.updateData(
          "UPDATE $_documentsTable SET deputy_notes = '$escapedText', "
          "follow_up_flag = $flag, follow_up_date = '$dateValue', "
          "is_changed = 1, server_synced_at = NULL "
          "WHERE document_id = '$documentId'",
        );
      }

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
          managerNotes:
              managerLevel.value == '1' ? noteText : current.managerNotes,
          deputyNotes:
              managerLevel.value == '1' ? current.deputyNotes : noteText,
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

      unawaited(loadDistributionSteps(null, true));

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

  /// نقل مكاتبة من أرشيف الوارد إلى الوارد حديثاً لإتاحة التعديل عليها وإعادة توزيعها.
  Future<DocumentModel?> reopenArchiveDocumentForEdit(String documentId) async {
    try {
      final sanitizedId = documentId.trim();
      if (sanitizedId.isEmpty) return null;
      DocumentInboxPurge.markActive(sanitizedId);

      // 1. قراءة المكاتبة من جدول documents_archive
      final archiveRows = await _db.readData(
        "SELECT * FROM documents_archive WHERE document_id = '$sanitizedId' LIMIT 1",
      );
      if (archiveRows.isEmpty) {
        // ignore: avoid_print
        print(
            '⚠️ [REOPEN] المكاتبة $sanitizedId غير موجودة في documents_archive');
        return null;
      }

      final archiveRow = Map<String, dynamic>.from(archiveRows.first);
      archiveRow.remove('id'); // ترك الترقيم التلقائي لجدول documents
      archiveRow['is_distributed'] = 0;
      // قفل فوري: مزامنة الوارد حديثاً لا تستبدل التوزيعات ولا صف المكاتبة
      // قبل ما المستخدم يخلّص الحفظ.
      archiveRow['is_changed'] = 1;
      archiveRow['exported_date'] = null;
      archiveRow['server_synced_at'] = null;

      final nowUtcPlus2 = DateTime.now().add(const Duration(hours: 2));
      archiveRow['last_modified'] = nowUtcPlus2.toString();

      // مسح أي نسخة قديمة في الوارد حديثاً إن وُجدت
      await _db.deleteData(
          "DELETE FROM documents WHERE document_id = '$sanitizedId'");

      final docColumns = archiveRow.keys.map((k) => '"$k"').join(', ');
      final docPlaceholders = archiveRow.keys.map((k) {
        final val = archiveRow[k];
        if (val == null) return 'NULL';
        final str = val.toString().replaceAll("'", "''");
        return "'$str'";
      }).join(', ');

      await _db.insertData(
        "INSERT INTO documents ($docColumns) VALUES ($docPlaceholders)",
      );

      // 2. نقل ملفات المكاتبة ونسخها فيزيائياً إلى مجلد wared_docs
      await _db.deleteData(
          "DELETE FROM documentFiles WHERE document_id = '$sanitizedId'");
      final fileRows = await _db.readData(
        "SELECT * FROM documentFilesArchive WHERE document_id = '$sanitizedId'",
      );

      String? waredBasePath = _myServices.sharedPreferences
          .getString(WaredInboxScope.recent.storagePrefKey);
      if (waredBasePath == null || waredBasePath.isEmpty) {
        final appDir = await getApplicationDocumentsDirectory();
        waredBasePath = p.join(appDir.path, 'wared_docs');
      }
      final destDocDir = Directory(p.join(waredBasePath, sanitizedId));
      if (!destDocDir.existsSync()) {
        destDocDir.createSync(recursive: true);
      }

      for (final f in fileRows) {
        final fileMap = Map<String, dynamic>.from(f);
        fileMap.remove('id');

        final oldPath = fileMap['file_path']?.toString();
        String newPath = oldPath ?? '';
        if (oldPath != null && oldPath.isNotEmpty) {
          final oldFile = File(oldPath);
          final fileName = p.basename(oldPath);
          final targetFile = File(p.join(destDocDir.path, fileName));
          if (oldFile.existsSync()) {
            try {
              if (oldFile.path != targetFile.path) {
                await oldFile.copy(targetFile.path);
              }
              newPath = targetFile.path;
            } catch (copyErr) {
              debugPrint('⚠️ [REOPEN] فشل نسخ الملف إلى wared_docs: $copyErr');
              newPath = targetFile.path;
            }
          } else {
            newPath = targetFile.path;
          }
        }
        fileMap['file_path'] = newPath;

        final fCols = fileMap.keys.map((k) => '"$k"').join(', ');
        final fVals = fileMap.keys.map((k) {
          final val = fileMap[k];
          if (val == null) return 'NULL';
          final str = val.toString().replaceAll("'", "''");
          return "'$str'";
        }).join(', ');
        await _db.insertData(
          "INSERT INTO documentFiles ($fCols) VALUES ($fVals)",
        );
      }

      // إذا لم تكن هناك صفوف في documentFilesArchive، نفحص مجلد الأرشيف مباشرة
      if (fileRows.isEmpty) {
        String? archiveBasePath = _myServices.sharedPreferences
            .getString(WaredInboxScope.archive.storagePrefKey);
        if (archiveBasePath != null && archiveBasePath.isNotEmpty) {
          final srcPdf =
              File(p.join(archiveBasePath, sanitizedId, '$sanitizedId.pdf'));
          if (srcPdf.existsSync()) {
            final targetPdf = File(p.join(destDocDir.path, '$sanitizedId.pdf'));
            try {
              await srcPdf.copy(targetPdf.path);
            } catch (_) {}
            await _db.insertData(
              "INSERT INTO documentFiles (document_id, file_path, file_type, file_extention, file_name) "
              "VALUES ('$sanitizedId', '${targetPdf.path.replaceAll("'", "''")}', '0', 'pdf', '$sanitizedId.pdf')",
            );
          }
        }
      }

      // 3. نقل المستندات المرتبطة والمرفقات
      await _db.deleteData(
          "DELETE FROM relatedDocuments WHERE document_id = '$sanitizedId'");
      final relRows = await _db.readData(
        "SELECT * FROM relatedDocumentsArchive WHERE document_id = '$sanitizedId'",
      );
      for (final r in relRows) {
        final relMap = Map<String, dynamic>.from(r);
        relMap.remove('id');
        final rCols = relMap.keys.map((k) => '"$k"').join(', ');
        final rVals = relMap.keys.map((k) {
          final val = relMap[k];
          if (val == null) return 'NULL';
          final str = val.toString().replaceAll("'", "''");
          return "'$str'";
        }).join(', ');
        await _db.insertData(
          "INSERT INTO relatedDocuments ($rCols) VALUES ($rVals)",
        );
      }

      // 4. نقل التوزيعات الحالية
      await _db.deleteData(
          "DELETE FROM distributions WHERE document_id = '$sanitizedId'");
      final distRows = await _db.readData(
        "SELECT * FROM distributionsArchive WHERE document_id = '$sanitizedId'",
      );
      for (final d in distRows) {
        final distMap = Map<String, dynamic>.from(d);
        distMap.remove('id');
        final dCols = distMap.keys.map((k) => '"$k"').join(', ');
        final dVals = distMap.keys.map((k) {
          final val = distMap[k];
          if (val == null) return 'NULL';
          final str = val.toString().replaceAll("'", "''");
          return "'$str'";
        }).join(', ');
        await _db.insertData(
          "INSERT INTO distributions ($dCols) VALUES ($dVals)",
        );
      }

      // لا نحذف من جداول الأرشيف الآن — نحتفظ بها كما هي حتى يقوم المستخدم بالحفظ فعلياً
      // إن تراجع أو خرج بالـ Back تظل المكاتبة في الأرشيف كما كانت

      // 5. جلب الموديل الجديد من جدول documents
      final freshRows = await _db.readData(
        "SELECT * FROM documents WHERE document_id = '$sanitizedId' LIMIT 1",
      );
      if (freshRows.isNotEmpty) {
        return DocumentModel.fromMap(freshRows.first);
      }
      return DocumentModel.fromMap(archiveRow);
    } catch (e) {
      // ignore: avoid_print
      print('❌ [REOPEN] خطأ أثناء استرجاع المكاتبة من الأرشيف: $e');
      return null;
    }
  }

  bool isReopenedForEdit = false;
  bool hasSavedReopenedDocument = false;

  /// إلغاء تعديل مكاتبة الأرشيف وتنظيف النسخة المؤقتة إن لم يتم الحفظ
  Future<void> cancelReopenedEdit(String documentId) async {
    final sanitizedId = documentId.trim().replaceAll("'", "''");
    if (sanitizedId.isEmpty) return;
    try {
      debugPrint(
          '🔄 [CANCEL-EDIT] إلغاء تعديل المكاتبة $sanitizedId وتنظيف النسخة المؤقتة');
      await _db.deleteData(
          "DELETE FROM distributions WHERE document_id = '$sanitizedId'");
      await _db.deleteData(
          "DELETE FROM relatedDocuments WHERE document_id = '$sanitizedId'");
      await _db.deleteData(
          "DELETE FROM documentFiles WHERE document_id = '$sanitizedId'");
      await _db.deleteData(
          "DELETE FROM documents WHERE document_id = '$sanitizedId'");

      String? waredBasePath = _myServices.sharedPreferences
          .getString(WaredInboxScope.recent.storagePrefKey);
      if (waredBasePath != null && waredBasePath.isNotEmpty) {
        final dir = Directory(p.join(waredBasePath, sanitizedId));
        if (dir.existsSync()) {
          try {
            await dir.delete(recursive: true);
          } catch (_) {}
        }
      }

      if (Get.isRegistered<InboxControllerWared>()) {
        await Get.find<InboxControllerWared>().applyAllFilters();
      }
      if (Get.isRegistered<InboxControllerWaredArchive>()) {
        await Get.find<InboxControllerWaredArchive>().loadDocuments();
      }
    } catch (e) {
      debugPrint('⚠️ [CANCEL-EDIT] خطأ أثناء إلغاء التعديل: $e');
    }
  }

  /// إتمام تعديل مكاتبة الأرشيف وحذف النسخة القديمة من الأرشيف بعد الحفظ الناجح
  Future<void> finalizeReopenedEdit(String documentId) async {
    hasSavedReopenedDocument = true;
    final sanitizedId = documentId.trim().replaceAll("'", "''");
    if (sanitizedId.isEmpty) return;
    try {
      debugPrint(
          '✅ [FINALIZE-EDIT] تثبيت تعديل المكاتبة $sanitizedId وحذف النسخة السابقة من الأرشيف');
      await _db.deleteData(
          "DELETE FROM distributionsArchive WHERE document_id = '$sanitizedId'");
      await _db.deleteData(
          "DELETE FROM relatedDocumentsArchive WHERE document_id = '$sanitizedId'");
      await _db.deleteData(
          "DELETE FROM documentFilesArchive WHERE document_id = '$sanitizedId'");
      await _db.deleteData(
          "DELETE FROM documents_archive WHERE document_id = '$sanitizedId'");

      if (Get.isRegistered<InboxControllerWared>()) {
        await Get.find<InboxControllerWared>().applyAllFilters();
      }
      if (Get.isRegistered<InboxControllerWaredArchive>()) {
        await Get.find<InboxControllerWaredArchive>().loadDocuments();
      }
    } catch (e) {
      debugPrint(
          '⚠️ [FINALIZE-EDIT] خطأ أثناء حذف النسخة السابقة من الأرشيف: $e');
    }
  }
}
