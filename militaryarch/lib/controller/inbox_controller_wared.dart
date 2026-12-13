import 'dart:io';
import 'package:get/get.dart';
import 'package:flutter_date_pickers/flutter_date_pickers.dart' as dp;
import 'package:newmsdcarcheive/core/api/app_mode.dart';
import 'package:newmsdcarcheive/core/api/real_api_mapper.dart';
import 'package:newmsdcarcheive/core/constant/amanah_filter.dart';
import 'package:newmsdcarcheive/core/database/db_handler.dart';
import 'package:newmsdcarcheive/core/services/connection_service.dart';
import 'package:newmsdcarcheive/model/document_model.dart';
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/core/sync/document_sync_orchestrator.dart';
import 'package:newmsdcarcheive/core/sync/pending_server_sync_service.dart';
import 'package:newmsdcarcheive/core/utils/document_datetime.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/date_range_picker.dart';

class InboxControllerWared extends GetxController {
  final SqlDb _db = SqlDb();
  final ConnectionService _conn = Get.find<ConnectionService>();

  final RxBool isLoading = false.obs;
  final RxBool isRefreshing = false.obs;
  final RxList<DocumentModel> documents = <DocumentModel>[].obs;
  final RxList<DocumentModel> filteredDocuments = <DocumentModel>[].obs;
  final Rx<dp.DatePeriod?> selectedPeriod = Rx<dp.DatePeriod?>(null);
  RxString isDistributedFilter = 'لم يتم التوزيع'.obs;
  final RxBool amanahOnly = false.obs;
  String _searchQuery = '';
  dp.DatePeriod? _activeDatePeriod;

  // Sort functionality — newest document date+time first.
  RxString sortField = 'documentDate'.obs;
  RxString sortOrder = 'desc'.obs;

  bool get _isOnline => _conn.currentMode.value != AppMode.offline;

  bool get isOnline => _isOnline;

  void ensureDefaultDatePeriod() {
    if (_activeDatePeriod == null) {
      _applyDefaultDatePeriod();
    }
  }

  @override
  void onInit() {
    super.onInit();
    if (_isOnline) {
      isDistributedFilter.value = 'الكل';
    } else {
      isDistributedFilter.value = 'لم يتم التوزيع';
    }
    ensureDefaultDatePeriod();
    ever(_conn.currentMode, (mode) {
      if (mode == AppMode.online) {
        isDistributedFilter.value = 'الكل';
        applyAllFilters();
      } else {
        if (isDistributedFilter.value == 'الكل' || isDistributedFilter.value.isEmpty) {
          isDistributedFilter.value = 'لم يتم التوزيع';
        }
        applyAllFilters();
      }
    });
  }

  void _applyDefaultDatePeriod() {
    final range = RealApiMapper.defaultWaredWeekRange();
    _activeDatePeriod = dp.DatePeriod(range.from, range.to);
    selectedPeriod.value = _activeDatePeriod;
  }

  /// تحديث / سحب: أسبوع شامل النهاردة، حتى لو الفترة اتسجلت امبارح.
  void resetToDefaultThroughToday() => _applyDefaultDatePeriod();

  Future<void> loadDocuments() async {
    isLoading.value = true;
    ensureDefaultDatePeriod();

    try {
      await _loadFromDb();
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
    await applyAllFilters();
  }

  // ── تحميل من SQLite (Offline) ─────────────────────────────────
  Future<void> _loadFromDb() async {
    await applyAllFilters();
  }

  void pickDateRange() async {
    final result = await Get.to(() => const DateRangePicker());
    if (result != null && result is dp.DatePeriod) {
      selectedPeriod.value = result;
    }
  }

  final RxList<String> allColumns = <String>[
    'اسم المكاتبة',
    'تاريخ المكاتبة',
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
    if (_isOnline && period != null) {
      isLoading.value = true;
      try {
        await _loadFromApi(
          fromDate: RealApiMapper.formatPathDate(period.start),
          toDate: RealApiMapper.formatPathDate(period.end),
        );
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

  void setSortOptions(String field, String order) {
    sortField.value = field;
    sortOrder.value = order;
    applyAllFilters();
  }

  List<DocumentModel> _sortDocuments(
      List<DocumentModel> docList, String sortField, String sortOrder) {
    final descending = sortOrder != 'asc';
    docList.sort((a, b) {
      if (sortField == 'last_modified') {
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

  Future<void> filterDocumentsByDistribution(String filter) async {
    amanahOnly.value = false;
    if (_isOnline) {
      isDistributedFilter.value = 'الكل';
    } else {
      isDistributedFilter.value = filter;
    }
    applyAllFilters();
  }

  void setAmanahOnly(bool value) {
    if (amanahOnly.value == value) return;
    amanahOnly.value = value;
    if (value) {
      isDistributedFilter.value = 'الكل';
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
    final allDocs = await _db.readData('SELECT * FROM documents');
      var docList =
          allDocs.map((doc) => DocumentModel.fromMap(doc)).toList();

      if (amanahOnly.value) {
        docList = docList
            .where((doc) => AmanahFilter.matches(doc.fromDep))
            .toList();
      } else if (!_isOnline) {
        if (isDistributedFilter.value == 'تم التوزيع') {
          docList = docList.where((doc) => doc.isDistributed == 1).toList();
        } else if (isDistributedFilter.value == 'لم يتم التوزيع') {
          docList = docList.where((doc) => doc.isDistributed == 0).toList();
        }
      } else {
        isDistributedFilter.value = 'الكل';
      }

      if (_activeDatePeriod != null) {
        final start = _activeDatePeriod!.start;
        final end = _activeDatePeriod!.end;
        docList = docList.where((doc) {
          try {
            final docDate = DocumentDateTime.parse(doc.documentDate);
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

      if (_searchQuery.isNotEmpty) {
        docList = docList
            .where((doc) =>
                doc.documentTitle
                    .toLowerCase()
                    .contains(_searchQuery.toLowerCase()) ||
                doc.fromDep
                    .toLowerCase()
                    .contains(_searchQuery.toLowerCase()) ||
                (doc.docInNo ?? '')
                    .toLowerCase()
                    .contains(_searchQuery.toLowerCase()))
            .toList();
      }

      docList = _sortDocuments(docList, sortField.value, sortOrder.value);
      documents.value = docList;
      _refreshSidebarBadges();
  }

  void _refreshSidebarBadges() {
    if (Get.isRegistered<MainPageController>()) {
      Get.find<MainPageController>().updateInboxBadgeCounts();
    }
  }

  String getCurrentFilterState() {
    return 'Distribution: ${isDistributedFilter.value}, Period: ${selectedPeriod.value}, Search: $_searchQuery';
  }

  void clearAllFilters() async {
    selectedPeriod.value = null;
    isDistributedFilter.value = 'الكل';
    amanahOnly.value = false;
    _searchQuery = '';
    _activeDatePeriod = null;
    sortField.value = 'documentDate';
    sortOrder.value = 'desc';
    await loadDocuments();
  }

  void resetDateFilter() {
    selectedPeriod.value = null;
    _activeDatePeriod = null;
  }

  // ── حذف (يعمل على SQLite المحلي فقط — لا يُحذف من الـ API) ───
  Future<bool> deleteDocument(String documentId) async {
    try {
      isLoading.value = true;
      await _deleteSingleDocument(documentId);
      await applyAllFilters();
      return true;
    } catch (e) {
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> _deleteSingleDocument(String documentId) async {
    final sanitizedId = documentId.replaceAll("'", "''");

    await _db
        .deleteData("DELETE FROM distributions WHERE document_id = '$sanitizedId'");
    await _db.deleteData(
        "DELETE FROM relatedDocuments WHERE parent_document_id = '$sanitizedId'");
    await _db.deleteData(
        "DELETE FROM relatedDocuments WHERE document_id = '$sanitizedId'");

    final files = await _db.readData(
        "SELECT file_path FROM documentFiles WHERE document_id = '$sanitizedId'");

    for (var file in files) {
      try {
        final filePath = file['file_path'];
        if (filePath is String) {
          final fileToDelete = File(filePath);
          if (await fileToDelete.exists()) await fileToDelete.delete();
        }
      } catch (_) {}
    }

    await _db
        .deleteData("DELETE FROM documentFiles WHERE document_id = '$sanitizedId'");
    await _db
        .deleteData("DELETE FROM documents WHERE document_id = '$sanitizedId'");
  }

  Future<bool> deleteAllDocuments() async {
    try {
      isLoading.value = true;
      final docs = await _db
          .readData("SELECT DISTINCT document_id FROM documents WHERE 1=1");
      for (final rawDoc in docs) {
        final documentId = rawDoc['document_id']?.toString();
        if (documentId == null) continue;
        await _deleteSingleDocument(documentId);
      }
      await applyAllFilters();
      return true;
    } catch (e) {
      return false;
    } finally {
      isLoading.value = false;
    }
  }

  Future<bool> deleteDocuments(List<String> documentIds) async {
    if (documentIds.isEmpty) return false;
    try {
      isLoading.value = true;
      for (final documentId in documentIds) {
        await _deleteSingleDocument(documentId);
      }
      await applyAllFilters();
      return true;
    } catch (e) {
      return false;
    } finally {
      isLoading.value = false;
    }
  }
}
