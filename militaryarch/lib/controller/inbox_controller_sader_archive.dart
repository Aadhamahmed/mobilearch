import 'dart:async';

import 'package:flutter_date_pickers/flutter_date_pickers.dart' as dp;
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_sader.dart';
import 'package:newmsdcarcheive/core/api/app_mode.dart';
import 'package:newmsdcarcheive/core/api/real_api_mapper.dart';
import 'package:newmsdcarcheive/core/constant/amanah_filter.dart';
import 'package:newmsdcarcheive/core/database/db_handler.dart';
import 'package:newmsdcarcheive/core/database/sader_inbox_scope.dart';
import 'package:newmsdcarcheive/core/services/connection_service.dart';
import 'package:newmsdcarcheive/core/sync/document_download_queue.dart';
import 'package:newmsdcarcheive/core/sync/document_sync_orchestrator.dart';
import 'package:newmsdcarcheive/core/utils/document_datetime.dart';
import 'package:newmsdcarcheive/model/document_model._sader.dart';

/// أرشيف الصادر — للقراءة فقط، وكل سيرش بيستبدل محتوى الجدول من السيرفر.
class InboxControllerSaderArchive extends GetxController {
  final SaderInboxScope scope = SaderInboxScope.archive;
  final SqlDb _db = SqlDb();
  final ConnectionService _conn = Get.find<ConnectionService>();

  final RxBool isLoading = false.obs;
  final RxBool isRefreshing = false.obs;
  final RxList<DocumentModelSader> documents = <DocumentModelSader>[].obs;
  final Rx<dp.DatePeriod?> selectedPeriod = Rx<dp.DatePeriod?>(null);
  final RxBool amanahOnly = false.obs;
  RxString? sortField = 'documentDate'.obs;
  RxString? sortOrder = 'desc'.obs;

  RxString get safeSortField => sortField ??= 'documentDate'.obs;
  RxString get safeSortOrder => sortOrder ??= 'desc'.obs;

  dp.DatePeriod? _activeDatePeriod;
  String _searchQuery = '';

  void setSortOptions(String field, String order) {
    safeSortField.value = field;
    safeSortOrder.value = order;
    _loadFromDb();
  }

  bool get _isOnline => _conn.currentMode.value != AppMode.offline;

  /// فترة افتراضية مؤقتة لأرشيف الصادر (يومين) — زي أرشيف الوارد.
  static const int _archiveDefaultDays = 2;

  @override
  void onInit() {
    super.onInit();
    ensureDefaultDatePeriod();
  }

  void ensureDefaultDatePeriod() {
    if (_activeDatePeriod == null) {
      _applyDefaultDatePeriod();
    }
  }

  void _applyDefaultDatePeriod() {
    final now = DateTime.now();
    final to = DateTime(now.year, now.month, now.day);
    final from = to.subtract(const Duration(days: _archiveDefaultDays));
    _activeDatePeriod = dp.DatePeriod(from, to);
    selectedPeriod.value = _activeDatePeriod;
  }

  Future<void> _enqueueVisibleMissing({bool retryFailed = false}) async {
    if (!_isOnline) return;
    if (!Get.isRegistered<DocumentDownloadQueue>()) return;
    if (documents.isEmpty) return;
    await Get.find<DocumentDownloadQueue>().enqueueMissing(
      scope.inboxKind,
      documents.map((d) => d.documentId),
      retryFailed: retryFailed,
    );
  }

  /// سحب للتحديث: آخر يومين لحد النهارده، حتى لو الفترة اتسجلت امبارح.
  Future<void> refreshFromServer() async {
    if (isRefreshing.value) return;
    _applyDefaultDatePeriod();
    final period = _activeDatePeriod;
    if (period == null) return;
    if (!_isOnline) {
      await _loadFromDb();
      return;
    }
    isRefreshing.value = true;
    isLoading.value = true;
    try {
      await _syncFromApi(period);
      await _loadFromDb();
      unawaited(_enqueueVisibleMissing(retryFailed: true));
    } finally {
      isLoading.value = false;
      isRefreshing.value = false;
    }
  }

  void resetDateFilter() {
    selectedPeriod.value = null;
    _activeDatePeriod = null;
  }

  Future<void> loadDocuments() async {
    isLoading.value = true;
    try {
      ensureDefaultDatePeriod();
      final empty = await _isTableEmpty();
      if (empty && _isOnline && _activeDatePeriod != null) {
        await _syncFromApi(_activeDatePeriod!);
      }
      await _loadFromDb();
      unawaited(_enqueueVisibleMissing(retryFailed: true));
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> filterDocumentsByDate(dp.DatePeriod? period) async {
    if (period == null) {
      resetDateFilter();
      ensureDefaultDatePeriod();
      if (_isOnline && _activeDatePeriod != null) {
        isLoading.value = true;
        try {
          await _syncFromApi(_activeDatePeriod!);
        } finally {
          isLoading.value = false;
        }
      }
      await _loadFromDb();
      unawaited(_enqueueVisibleMissing(retryFailed: true));
      return;
    }

    if (!_isOnline) {
      _activeDatePeriod = period;
      selectedPeriod.value = period;
      await _loadFromDb();
      return;
    }

    isLoading.value = true;
    try {
      await _syncFromApi(period);
      _activeDatePeriod = period;
      selectedPeriod.value = period;
      await _loadFromDb();
      unawaited(_enqueueVisibleMissing(retryFailed: true));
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

  Future<void> reloadFromDbAfterSync() async {
    ensureDefaultDatePeriod();
    await _loadFromDb();
  }

  Future<bool> _isTableEmpty() async {
    final rows = await _db.readData(
      'SELECT COUNT(*) as c FROM ${scope.documentsTable}',
    );
    final count = rows.first['c'];
    if (count is num) return count.toInt() == 0;
    return int.tryParse(count?.toString() ?? '') == 0;
  }

  Future<void> _syncFromApi(dp.DatePeriod period) async {
    if (!Get.isRegistered<DocumentSyncOrchestrator>()) return;
    await Get.find<DocumentSyncOrchestrator>().syncSaderIsolatedInbox(
      scope: scope,
      fromDate: RealApiMapper.formatPathDate(period.start),
      toDate: RealApiMapper.formatPathDate(period.end),
      replaceAll: true,
    );
  }

  Future<void> _loadFromDb() async {
    final rows = await _db.readData('''
      SELECT d.*, COALESCE(b.branch_name, d.from_dep_code) AS from_dep_display
      FROM ${scope.documentsTable} d
      LEFT JOIN branches b ON b.branch_code = d.from_dep_code
    ''');

    var docList = rows
        .map((row) => DocumentModelSader.fromMap(Map<String, dynamic>.from(row)))
        .toList();

    docList = await _excludeDocsPresentInRecentInbox(docList);

    if (!_isOnline) {
      docList = _filterByDatePeriod(docList);
    }

    if (amanahOnly.value) {
      docList = docList
          .where((doc) => AmanahFilter.matches(doc.toDep))
          .toList();
    }

    if (_searchQuery.trim().isNotEmpty) {
      docList = docList
          .where((doc) => matchesSaderDocumentSearch(doc, _searchQuery))
          .toList();
    }

    documents.value = _sortByDocumentDate(
      docList,
      descending: safeSortOrder.value != 'asc',
    );
  }

  Future<List<DocumentModelSader>> _excludeDocsPresentInRecentInbox(
    List<DocumentModelSader> docList,
  ) async {
    if (docList.isEmpty) return docList;
    final recentRows = await _db.readData(
      'SELECT document_id FROM ${SaderInboxScope.recent.documentsTable}',
    );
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

  List<DocumentModelSader> _filterByDatePeriod(
    List<DocumentModelSader> docList,
  ) {
    if (_activeDatePeriod == null) return docList;
    final start = _activeDatePeriod!.start;
    final end = _activeDatePeriod!.end;
    return docList.where((doc) {
      final docDate = _parseDocumentDate(doc.documentDate);
      if (docDate == null) return false;
      final normalizedStart = DateTime(start.year, start.month, start.day);
      final normalizedEnd = DateTime(end.year, end.month, end.day);
      final normalized = DateTime(docDate.year, docDate.month, docDate.day);
      return normalized.isAtSameMomentAs(normalizedStart) ||
          normalized.isAtSameMomentAs(normalizedEnd) ||
          (normalized.isAfter(normalizedStart) &&
              normalized.isBefore(normalizedEnd));
    }).toList();
  }

  DateTime? _parseDocumentDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final parts = raw.trim().split('/');
    if (parts.length != 3) return null;
    final a = int.tryParse(parts[0]);
    final b = int.tryParse(parts[1]);
    final c = int.tryParse(parts[2]);
    if (a == null || b == null || c == null) return null;
    if (a > 31) return DateTime(a, b, c);
    return DateTime(c, b, a);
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
}
