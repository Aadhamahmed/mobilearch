import 'package:flutter_date_pickers/flutter_date_pickers.dart' as dp;
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/core/api/app_mode.dart';
import 'package:newmsdcarcheive/core/api/real_api_mapper.dart';
import 'package:newmsdcarcheive/core/constant/amanah_filter.dart';
import 'package:newmsdcarcheive/core/database/db_handler.dart';
import 'package:newmsdcarcheive/core/database/wared_inbox_tables.dart';
import 'package:newmsdcarcheive/core/services/connection_service.dart';
import 'package:newmsdcarcheive/core/sync/document_sync_orchestrator.dart';
import 'package:newmsdcarcheive/core/utils/document_datetime.dart';
import 'package:newmsdcarcheive/model/document_model.dart';

abstract class InboxControllerWaredSecondary extends GetxController {
  InboxControllerWaredSecondary({required String tableName})
      : _tableName = tableName;

  final String _tableName;

  String get tableName => _tableName;
  final SqlDb _db = SqlDb();
  final ConnectionService _conn = Get.find<ConnectionService>();

  final RxBool isLoading = false.obs;
  final RxBool isRefreshing = false.obs;
  final RxList<DocumentModel> documents = <DocumentModel>[].obs;
  final Rx<dp.DatePeriod?> selectedPeriod = Rx<dp.DatePeriod?>(null);
  final RxBool amanahOnly = false.obs;
  final RxString sortField = 'documentDate'.obs;
  final RxString sortOrder = 'desc'.obs;

  dp.DatePeriod? _activeDatePeriod;
  String _searchQuery = '';

  bool get _isOnline => _conn.currentMode.value != AppMode.offline;

  @override
  void onInit() {
    super.onInit();
    assert(WaredInboxTables.isValid(tableName));
    ensureDefaultDatePeriod();
  }

  void ensureDefaultDatePeriod() {
    if (_activeDatePeriod == null) {
      _applyDefaultDatePeriod();
    }
  }

  /// فترة افتراضية مؤقتة لأرشيف الوارد ووارد بدون إحاطة (يومين).
  static const int _secondaryDefaultDays = 2;

  dp.DatePeriod buildDefaultDatePeriod() {
    final now = DateTime.now();
    final to = DateTime(now.year, now.month, now.day);
    final from = to.subtract(const Duration(days: _secondaryDefaultDays));
    return dp.DatePeriod(from, to);
  }

  void _applyDefaultDatePeriod() {
    _activeDatePeriod = buildDefaultDatePeriod();
    selectedPeriod.value = _activeDatePeriod;
  }

  /// سحب للتحديث: الفترة الافتراضية حتى اليوم.
  Future<void> refreshFromServer() async {
    if (isRefreshing.value) return;
    isRefreshing.value = true;
    try {
      _applyDefaultDatePeriod();
      final period = _activeDatePeriod;
      if (period == null) return;
      await refreshWithDateRange(period);
    } finally {
      isRefreshing.value = false;
    }
  }

  void resetDateFilter() {
    selectedPeriod.value = null;
    _activeDatePeriod = null;
  }

  Future<void> resetDateFilterAndReload() async {
    resetDateFilter();
    ensureDefaultDatePeriod();
    if (_isOnline && _activeDatePeriod != null) {
      isLoading.value = true;
      try {
        await _syncFromApi(
          fromDate: RealApiMapper.formatPathDate(_activeDatePeriod!.start),
          toDate: RealApiMapper.formatPathDate(_activeDatePeriod!.end),
          replaceAll: true,
        );
      } finally {
        isLoading.value = false;
      }
    }
    await _loadFromDb();
  }

  Future<void> filterDocumentsByDate(dp.DatePeriod? period) async {
    if (period == null) {
      await resetDateFilterAndReload();
      return;
    }
    await refreshWithDateRange(period);
  }

  Future<void> loadDocuments() async {
    isLoading.value = true;
    try {
      ensureDefaultDatePeriod();
      final empty = await _isTableEmpty();
      if (empty && _isOnline && _activeDatePeriod != null) {
        await _syncFromApi(
          fromDate: RealApiMapper.formatPathDate(_activeDatePeriod!.start),
          toDate: RealApiMapper.formatPathDate(_activeDatePeriod!.end),
          replaceAll: true,
        );
      }
      await _loadFromDb();
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> refreshWithDateRange(dp.DatePeriod period) async {
    if (!_isOnline) {
      _activeDatePeriod = period;
      selectedPeriod.value = period;
      await _loadFromDb();
      return;
    }
    isLoading.value = true;
    try {
      await _syncFromApi(
        fromDate: RealApiMapper.formatPathDate(period.start),
        toDate: RealApiMapper.formatPathDate(period.end),
        replaceAll: true,
      );
      _activeDatePeriod = period;
      selectedPeriod.value = period;
      await _loadFromDb();
    } finally {
      isLoading.value = false;
    }
  }

  void setAmanahOnly(bool value) {
    amanahOnly.value = value;
    _loadFromDb();
  }

  void searchDocuments(String query) {
    _searchQuery = query.trim().toLowerCase();
    _loadFromDb();
  }

  void setSortOptions(String field, String order) {
    sortField.value = field;
    sortOrder.value = order;
    _loadFromDb();
  }

  List<DocumentModel> _sortDocuments(
      List<DocumentModel> docList, String field, String order) {
    final descending = order != 'asc';
    docList.sort((a, b) {
      if (field == 'last_modified') {
        try {
          if (a.lastModified == null || a.lastModified!.isEmpty) return 1;
          if (b.lastModified == null || b.lastModified!.isEmpty) return -1;
          final dateA = DateTime.parse(a.lastModified!);
          final dateB = DateTime.parse(b.lastModified!);
          final cmp = dateA.compareTo(dateB);
          return descending ? -cmp : cmp;
        } catch (_) {
          return 0;
        }
      }
      return DocumentDateTime.compare(
        dateA: a.documentDate,
        timeA: a.documentTime,
        dateB: b.documentDate,
        timeB: b.documentTime,
        descending: descending,
      );
    });
    return docList;
  }

  List<DocumentModel> _filterByDatePeriod(List<DocumentModel> docList) {
    if (_activeDatePeriod == null) return docList;

    final start = _activeDatePeriod!.start;
    final end = _activeDatePeriod!.end;
    final normalizedStart = DateTime(start.year, start.month, start.day);
    final normalizedEnd = DateTime(end.year, end.month, end.day);

    return docList.where((doc) {
      // yyyy/MM/dd أو dd/MM/yyyy — نفس منطق أرشيف الصادر / DocumentDateTime
      final parsed = DocumentDateTime.parse(doc.documentDate);
      if (parsed == null) return false;
      final normalizedDocDate =
          DateTime(parsed.year, parsed.month, parsed.day);
      return normalizedDocDate.isAtSameMomentAs(normalizedStart) ||
          normalizedDocDate.isAtSameMomentAs(normalizedEnd) ||
          (normalizedDocDate.isAfter(normalizedStart) &&
              normalizedDocDate.isBefore(normalizedEnd));
    }).toList();
  }

  Future<bool> _isTableEmpty() async {
    final rows = await _db.readData('SELECT COUNT(*) as c FROM $tableName');
    final count = rows.first['c'];
    if (count is num) return count.toInt() == 0;
    return int.tryParse(count?.toString() ?? '') == 0;
  }

  Future<void> _syncFromApi({
    required String fromDate,
    required String toDate,
    required bool replaceAll,
  }) async {
    if (!Get.isRegistered<DocumentSyncOrchestrator>()) return;
    await Get.find<DocumentSyncOrchestrator>().syncWaredIsolatedInbox(
      tableName: tableName,
      fromDate: fromDate,
      toDate: toDate,
      replaceAll: replaceAll,
    );
  }

  Future<void> _loadFromDb() async {
    var docs = await _db.readData('SELECT * FROM $tableName');
    var docList =
        docs.map((doc) => DocumentModel.fromMap(doc as Map<String, dynamic>)).toList();

    // أرشيض: لا تعرض مكاتبة ما زالت موجودة في الوارد حديثًا.
    if (tableName == WaredInboxTables.archive) {
      docList = await _excludeDocsPresentInRecentInbox(docList);
    }

    if (!_isOnline) {
      docList = _filterByDatePeriod(docList);
    }

    onPreFilterDocumentsLoaded(docList);

    docList = filterExtraDocuments(docList);

    if (amanahOnly.value) {
      docList = docList
          .where((doc) => AmanahFilter.matches(doc.fromDep))
          .toList();
    }

    if (_searchQuery.isNotEmpty) {
      docList = docList
          .where((doc) =>
              doc.documentTitle.toLowerCase().contains(_searchQuery) ||
              doc.fromDep.toLowerCase().contains(_searchQuery) ||
              (doc.docInNo ?? '').toLowerCase().contains(_searchQuery))
          .toList();
    }

    docList = _sortDocuments(docList, sortField.value, sortOrder.value);

    documents.value = docList;
    onAfterDocumentsLoaded();
  }

  /// يُستدعى بعد جلب المكاتبات وقبل تطبيق فلتر التبويب الفرعي (لحساب عدّادات القائمة الجانبية).
  void onPreFilterDocumentsLoaded(List<DocumentModel> docList) {}

  /// يُستدعى بعد تحديث [documents] مباشرة.
  void onAfterDocumentsLoaded() {}

  /// فلترة إضافية اختيارية للصناديق الفرعية (مثل موقف التوزيع أوفلاين).
  List<DocumentModel> filterExtraDocuments(List<DocumentModel> docList) =>
      docList;

  Future<List<DocumentModel>> _excludeDocsPresentInRecentInbox(
    List<DocumentModel> docList,
  ) async {
    if (docList.isEmpty) return docList;
    final recentRows = await _db.readData('SELECT document_id FROM documents');
    final recentIds = <String>{};
    for (final row in recentRows) {
      final id = row['document_id']?.toString().trim() ?? '';
      if (id.isNotEmpty) recentIds.add(id);
    }
    if (recentIds.isEmpty) return docList;
    return docList
        .where((d) => !recentIds.contains(d.documentId.trim()))
        .toList();
  }
}

class InboxControllerWaredNoBriefing extends InboxControllerWaredSecondary {
  InboxControllerWaredNoBriefing()
      : super(tableName: WaredInboxTables.noBriefing);

  /// فلتر «أمانة بدون إحاطة» — يجلب من endpoint منفصل وجدول معزول.
  final RxBool amanaInbox = false.obs;

  @override
  String get tableName => amanaInbox.value
      ? WaredInboxTables.noBriefingAmana
      : super.tableName;

  Future<void> setAmanaInbox(bool value) async {
    if (amanaInbox.value == value) return;
    amanaInbox.value = value;
    final period = _activeDatePeriod;
    if (period != null) {
      await refreshWithDateRange(period);
      return;
    }
    await loadDocuments();
  }
}

class InboxControllerWaredArchive extends InboxControllerWaredSecondary {
  InboxControllerWaredArchive() : super(tableName: WaredInboxTables.archive);
}

/// صندوق «وارد اتجاه/الفرع» — نفس سلوك وفترة «الوارد حديثاً» بجدول وendpoint معزولين (`etgahfaraa`).
class InboxControllerWaredDirectionBranch extends InboxControllerWaredSecondary {
  static const String filterNewWared = 'وارد جديد';
  static const String filterDistributed = 'تم التوزيع';
  static const String filterAll = 'كل المكاتبات';

  InboxControllerWaredDirectionBranch()
      : super(tableName: WaredInboxTables.directionBranch);

  final RxString isDistributedFilter = filterNewWared.obs;
  final RxInt newWaredCount = 0.obs;
  bool _hasSyncedThisSession = false;

  /// حساب عدد المكاتبات التي في حالة «وارد جديد» فقط (غير موزّعة وغير معدّلة محلياً).
  static int countNewWaredDocuments(Iterable<DocumentModel> docs) {
    return docs
        .where(
          (d) =>
              d.isDistributed != 1 &&
              !MainPageController.isLocallyChanged(d.isChanged),
        )
        .length;
  }

  @override
  void onPreFilterDocumentsLoaded(List<DocumentModel> docList) {
    newWaredCount.value = countNewWaredDocuments(docList);
  }

  @override
  void onAfterDocumentsLoaded() {
    if (Get.isRegistered<MainPageController>()) {
      Get.find<MainPageController>().updateInboxBadgeCounts();
    }
  }

  @override
  void onInit() {
    super.onInit();
    isDistributedFilter.value = filterNewWared;
    ever(_conn.currentMode, (_) {
      _loadFromDb();
    });
  }

  @override
  dp.DatePeriod buildDefaultDatePeriod() {
    final range = RealApiMapper.defaultWaredWeekRange();
    return dp.DatePeriod(range.from, range.to);
  }

  @override
  void resetDateFilter() {
    _hasSyncedThisSession = false;
    super.resetDateFilter();
  }

  @override
  Future<void> loadDocuments() async {
    isLoading.value = true;
    try {
      ensureDefaultDatePeriod();
      final empty = await _isTableEmpty();
      if ((empty || !_hasSyncedThisSession) &&
          _isOnline &&
          _activeDatePeriod != null) {
        await _syncFromApi(
          fromDate: RealApiMapper.formatPathDate(_activeDatePeriod!.start),
          toDate: RealApiMapper.formatPathDate(_activeDatePeriod!.end),
          replaceAll: true,
        );
        _hasSyncedThisSession = true;
      }
      await _loadFromDb();
    } finally {
      isLoading.value = false;
    }
  }

  @override
  Future<void> refreshWithDateRange(dp.DatePeriod period) async {
    await super.refreshWithDateRange(period);
    if (_isOnline) {
      _hasSyncedThisSession = true;
    }
  }

  @override
  void setAmanahOnly(bool value) {
    // شاشة «وارد اتجاه/الفرع» لا تستخدم فلتر الأمانة.
    amanahOnly.value = false;
  }

  void filterDocumentsByDistribution(String filter) {
    amanahOnly.value = false;
    isDistributedFilter.value = filter;
    _loadFromDb();
  }

  @override
  List<DocumentModel> filterExtraDocuments(List<DocumentModel> docList) {
    final filter = isDistributedFilter.value;
    if (filter == filterDistributed) {
      return docList
          .where(
            (d) =>
                d.isDistributed == 1 ||
                MainPageController.isLocallyChanged(d.isChanged),
          )
          .toList();
    }
    if (filter == filterNewWared || filter == 'لم يتم التوزيع') {
      return docList
          .where(
            (d) =>
                d.isDistributed != 1 &&
                !MainPageController.isLocallyChanged(d.isChanged),
          )
          .toList();
    }
    return docList;
  }
}
