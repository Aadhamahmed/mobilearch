import 'dart:async';

import 'package:get/get.dart';
import 'package:flutter_date_pickers/flutter_date_pickers.dart' as dp;
import 'package:newmsdcarcheive/core/api/app_mode.dart';
import 'package:newmsdcarcheive/core/api/real_api_mapper.dart';
import 'package:newmsdcarcheive/core/constant/amanah_filter.dart';
import 'package:newmsdcarcheive/core/database/db_handler.dart';
import 'package:newmsdcarcheive/core/services/connection_service.dart';
import 'package:newmsdcarcheive/model/document_model._sader.dart';
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/core/sync/document_download_queue.dart';
import 'package:newmsdcarcheive/core/sync/document_sync_orchestrator.dart';
import 'package:newmsdcarcheive/core/sync/file_download_status.dart';
import 'package:newmsdcarcheive/core/sync/pending_server_sync_service.dart';
import 'package:newmsdcarcheive/core/utils/document_datetime.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/date_range_picker.dart';

/// Returns whether a Sader row/document matches [rawQuery] across title,
/// document number, sender branch, or recipient department.
bool matchesSaderSearchFields({
  required String title,
  required String documentNumber,
  required String fromDep,
  required String toDep,
  required String rawQuery,
}) {
  final query = rawQuery.trim().toLowerCase();
  if (query.isEmpty) return true;
  return title.toLowerCase().contains(query) ||
      documentNumber.toLowerCase().contains(query) ||
      fromDep.toLowerCase().contains(query) ||
      toDep.toLowerCase().contains(query);
}

/// Returns whether [doc] matches the user's Sader inbox search [rawQuery].
bool matchesSaderDocumentSearch(DocumentModelSader doc, String rawQuery) =>
    matchesSaderSearchFields(
      title: doc.documentTitle,
      documentNumber: doc.documentNumber,
      fromDep: doc.fromDep,
      toDep: doc.toDep,
      rawQuery: rawQuery,
    );

class InboxControllerSader extends GetxController {
  final SqlDb _db = SqlDb();
  final ConnectionService _conn = Get.find<ConnectionService>();

  final RxBool isLoading = false.obs;
  final RxBool isRefreshing = false.obs;
  final RxList<DocumentModelSader> documents = <DocumentModelSader>[].obs;
  final RxList<DocumentModelSader> filteredDocuments =
      <DocumentModelSader>[].obs;
  final Rx<dp.DatePeriod?> selectedPeriod = Rx<dp.DatePeriod?>(null);
  RxString isConfirmedFilter = 'منتظر التصديق'.obs;
  final RxBool amanahOnly = false.obs;
  RxString? sortField = 'documentDate'.obs;
  RxString? sortOrder = 'desc'.obs;

  RxString get safeSortField => sortField ??= 'documentDate'.obs;
  RxString get safeSortOrder => sortOrder ??= 'desc'.obs;
  String _searchQuery = '';
  dp.DatePeriod? _activeDatePeriod;

  void setSortOptions(String field, String order) {
    safeSortField.value = field;
    safeSortOrder.value = order;
    applyAllFilters();
  }

  bool get _isOnline => _conn.currentMode.value != AppMode.offline;

  void _syncSharedDatePeriod(dp.DatePeriod? period) {
    if (Get.isRegistered<MainPageController>()) {
      Get.find<MainPageController>().sharedInboxDatePeriod.value = period;
    }
  }

  void restoreSharedDatePeriod() {
    if (!Get.isRegistered<MainPageController>()) return;
    final shared = Get.find<MainPageController>().sharedInboxDatePeriod.value;
    if (shared != null) {
      _activeDatePeriod = shared;
      selectedPeriod.value = shared;
    }
  }

  void ensureDefaultDatePeriod() {
    restoreSharedDatePeriod();
    if (_activeDatePeriod == null) {
      _applyDefaultDatePeriod();
    }
  }

  @override
  void onInit() {
    super.onInit();
    if (_isOnline) {
      isConfirmedFilter.value = 'الكل';
    } else {
      isConfirmedFilter.value = 'منتظر التصديق';
    }
    ensureDefaultDatePeriod();
    ever(_conn.currentMode, (mode) {
      if (mode == AppMode.online) {
        isConfirmedFilter.value = 'الكل';
        applyAllFilters();
      } else {
        if (isConfirmedFilter.value == 'الكل' || isConfirmedFilter.value == 'all') {
          isConfirmedFilter.value = 'منتظر التصديق';
        }
        applyAllFilters();
      }
    });
  }

  void _applyDefaultDatePeriod() {
    final range = RealApiMapper.defaultFilterDateRange();
    _activeDatePeriod = dp.DatePeriod(range.from, range.to);
    selectedPeriod.value = _activeDatePeriod;
    _syncSharedDatePeriod(_activeDatePeriod);
  }

  /// تحديث: آخر 7 أيام لحد النهارده، حتى لو الفترة المشتركة لسه بتاريخ امبارح.
  void resetToDefaultThroughToday() => _applyDefaultDatePeriod();

  Future<void> enqueueVisibleMissing({bool retryFailed = false}) async {
    if (!_isOnline) return;
    if (!Get.isRegistered<DocumentDownloadQueue>()) return;
    if (documents.isEmpty) return;
    await Get.find<DocumentDownloadQueue>().enqueueMissing(
      DocumentInboxKind.sader,
      documents.map((d) => d.documentId),
      prioritize: true,
      retryFailed: retryFailed,
    );
  }

  Future<void> loadDocuments() async {
    isLoading.value = true;
    ensureDefaultDatePeriod();

    try {
      await _loadFromDb();
      unawaited(enqueueVisibleMissing(retryFailed: true));
    } finally {
      isLoading.value = false;
    }
  }

  // ── تحميل من API → مزامنة دلتا → SQLite ───────────────────────
  Future<void> _loadFromApi({String? fromDate, String? toDate}) async {
    if (!Get.isRegistered<DocumentSyncOrchestrator>()) {
      await _loadFromDb();
      return;
    }

    await _runReconnectStyleRefresh(fromDate: fromDate, toDate: toDate);
    await reloadFromDbAfterSync();
  }

  Future<void> _runReconnectStyleRefresh({
    String? fromDate,
    String? toDate,
  }) async {
    if (Get.isRegistered<PendingServerSyncService>()) {
      final pending = Get.find<PendingServerSyncService>();
      await pending.refreshPendingCount();
      if (pending.pendingCount.value > 0) {
        await pending.syncAllPending();
      }
    }
    if (!Get.isRegistered<DocumentSyncOrchestrator>()) {
      throw InboxSyncException('تعذّر الاتصال بالسيرفر — فشل التحديث');
    }
    await Get.find<DocumentSyncOrchestrator>().refreshInboxesFromServer(
      fromDate: fromDate,
      toDate: toDate,
    );
  }

  Future<void> reloadFromDbAfterSync() async {
    ensureDefaultDatePeriod();
    await _loadFromDb();
  }

  DateTime? _parseDocumentDate(String? raw) {
    return DocumentDateTime.parse(raw);
  }

  List<DocumentModelSader> _sortByDocumentDate(
    List<DocumentModelSader> docList, {
    bool descending = true,
  }) {
    final sorted = List<DocumentModelSader>.from(docList);
    sorted.sort((a, b) => DocumentDateTime.compare(
          dateA: a.documentDate,
          timeA: a.documentTime,
          dateB: b.documentDate,
          timeB: b.documentTime,
          descending: descending,
        ));
    return sorted;
  }

  List<DocumentModelSader> _mapSaderRows(List<dynamic> rows) {
    return rows
        .map(
          (doc) => DocumentModelSader.fromMap(doc as Map<String, dynamic>),
        )
        .toList();
  }

  Future<List<Map<String, dynamic>>> _readSaderDocumentsWithBranchNames() async {
    final rows = await _db.readData('''
      SELECT d.*, COALESCE(b.branch_name, d.from_dep_code) AS from_dep_display
      FROM documentsSader d
      LEFT JOIN branches b ON b.branch_code = d.from_dep_code
    ''');
    return rows.map((row) => Map<String, dynamic>.from(row)).toList();
  }

  // ── تحميل من SQLite ─────────────────────────────────────────────
  Future<void> _loadFromDb() async {
    await applyAllFilters();
  }

  // ── باقي الـ methods ───────────────────────────────────────────

  void pickDateRange() async {
    final result = await Get.to(() => const DateRangePicker());
    if (result != null && result is dp.DatePeriod) {
      selectedPeriod.value = result;
    }
  }

  final RxList<String> allColumns = <String>[
    'اسم المكاتبة',
    'التاريخ',
    'الجهة',
    'الموضوع',
    'درجة السرية'
  ].obs;
  RxList<String> selectedColumns = <String>[].obs;

  void toggleColumn(String columnName, bool isSelected) {
    if (isSelected) {
      selectedColumns.add(columnName);
    } else {
      selectedColumns.remove(columnName);
    }
  }

  bool isSelected(String columnName) => selectedColumns.contains(columnName);

  Future<void> filterDocumentsByDate(dp.DatePeriod? period) async {
    _activeDatePeriod = period;
    selectedPeriod.value = period;
    _syncSharedDatePeriod(period);
    if (_isOnline && period != null) {
      isLoading.value = true;
      try {
        await _loadFromApi(
          fromDate: RealApiMapper.formatPathDate(period.start),
          toDate: RealApiMapper.formatPathDate(period.end),
        );
        unawaited(enqueueVisibleMissing(retryFailed: true));
      } on InboxSyncException catch (e) {
        await applyAllFilters();
        showStatusSnackbar('خطأ', e.message, isSuccess: false);
      } catch (_) {
        await applyAllFilters();
        showStatusSnackbar(
          'خطأ',
          'تعذّر الاتصال بالسيرفر — فشل التحديث',
          isSuccess: false,
        );
      } finally {
        isLoading.value = false;
      }
      return;
    }
    await applyAllFilters();
  }

  void searchDocuments(String query) {
    _searchQuery = query;
    applyAllFilters();
  }

  Future<void> filterDocumentsByConfirmation(String filter) async {
    amanahOnly.value = false;
    if (_isOnline) {
      isConfirmedFilter.value = 'الكل';
    } else {
      isConfirmedFilter.value = filter;
    }
    applyAllFilters();
  }

  void setAmanahOnly(bool value) {
    if (amanahOnly.value == value) return;
    amanahOnly.value = value;
    if (value) {
      isConfirmedFilter.value = 'الكل';
    }
    applyAllFilters();
  }

  Future<void> refreshFromServer() async {
    if (isRefreshing.value) return;
    resetToDefaultThroughToday();
    if (!_isOnline) {
      await applyAllFilters();
      showStatusSnackbar(
        'خطأ',
        'لا يمكن التحديث في الوضع غير متصل',
        isSuccess: false,
      );
      return;
    }
    final period = _activeDatePeriod;
    isRefreshing.value = true;
    try {
      await _runReconnectStyleRefresh(
        fromDate: period == null
            ? null
            : RealApiMapper.formatPathDate(period.start),
        toDate:
            period == null ? null : RealApiMapper.formatPathDate(period.end),
      );
      await applyAllFilters();
      unawaited(enqueueVisibleMissing(retryFailed: true));
      showStatusSnackbar('تم التحديث', 'تم تحديث البيانات بنجاح');
    } on InboxSyncException catch (e) {
      await applyAllFilters();
      showStatusSnackbar('خطأ', e.message, isSuccess: false);
    } catch (_) {
      await applyAllFilters();
      showStatusSnackbar(
        'خطأ',
        'تعذّر الاتصال بالسيرفر — فشل التحديث',
        isSuccess: false,
      );
    } finally {
      isRefreshing.value = false;
    }
  }

  Future<void> applyAllFilters() async {
    final allDocs = await _readSaderDocumentsWithBranchNames();
    var docList = _mapSaderRows(allDocs);

    if (amanahOnly.value) {
      docList = docList
          .where((doc) => AmanahFilter.matches(doc.toDep))
          .toList();
    } else if (!_isOnline) {
      if (isConfirmedFilter.value == 'تم التصديق') {
        docList = docList.where((doc) => doc.isConfirmed == 2).toList();
      } else if (isConfirmedFilter.value == 'لم يتم التصديق') {
        docList = docList.where((doc) => doc.isConfirmed == 1).toList();
      } else if (isConfirmedFilter.value == 'منتظر التصديق') {
        docList = docList.where((doc) => doc.isConfirmed == 0).toList();
      }
    } else {
      isConfirmedFilter.value = 'الكل';
    }

      // Filter by date
      if (_activeDatePeriod != null) {
        final start = _activeDatePeriod!.start;
        final end = _activeDatePeriod!.end;
        docList = docList.where((doc) {
          try {
            final docDate = _parseDocumentDate(doc.documentDate);
            if (docDate == null) return false;
            final normalizedStart =
                DateTime(start.year, start.month, start.day);
            final normalizedEnd = DateTime(end.year, end.month, end.day);
            final normalizedDocDate =
                DateTime(docDate.year, docDate.month, docDate.day);
            return normalizedDocDate.isAtSameMomentAs(normalizedStart) ||
                normalizedDocDate.isAtSameMomentAs(normalizedEnd) ||
                (normalizedDocDate.isAfter(normalizedStart) &&
                    normalizedDocDate.isBefore(normalizedEnd));
          } catch (_) {
            return false;
          }
        }).toList();
      }

      // Filter by search
      if (_searchQuery.trim().isNotEmpty) {
        docList = docList
            .where((doc) => matchesSaderDocumentSearch(doc, _searchQuery))
            .toList();
      }

      documents.value = _sortByDocumentDate(
        docList,
        descending: safeSortOrder.value != 'asc',
      );
      _refreshSidebarBadges();
  }

  void _refreshSidebarBadges() {
    if (Get.isRegistered<MainPageController>()) {
      Get.find<MainPageController>().updateInboxBadgeCounts();
    }
  }

  void clearAllFilters() async {
    selectedPeriod.value = null;
    isConfirmedFilter.value = 'الكل';
    amanahOnly.value = false;
    _searchQuery = '';
    _activeDatePeriod = null;
    _syncSharedDatePeriod(null);
    await loadDocuments();
  }

  void resetDateFilter() {
    selectedPeriod.value = null;
    _activeDatePeriod = null;
    _syncSharedDatePeriod(null);
  }
}
