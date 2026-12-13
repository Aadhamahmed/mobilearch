import 'dart:async'; // <-- Required for StreamSubscription
import 'package:flutter/material.dart';
import 'package:flutter_date_pickers/flutter_date_pickers.dart' as dp;
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_sader.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_sader.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_sader_archive.dart';
import 'package:newmsdcarcheive/core/database/sader_inbox_scope.dart';
import 'package:newmsdcarcheive/model/document_model._sader.dart';
import 'package:newmsdcarcheive/view/screen/document_details_page_sader.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/FilterSwitchOption.dart';
import 'package:newmsdcarcheive/core/sync/file_download_status.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/document_download_status_icon.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/sader/data_cell_subject_sader.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/date_range_picker.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/inbox_toolbar_controls.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/sader/search_bar_inbox_sader.dart';
import 'package:newmsdcarcheive/core/api/app_mode.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/constant/inbox_toolbar.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/core/services/connection_service.dart';
import 'package:newmsdcarcheive/core/services/document_file_service.dart';
import 'package:newmsdcarcheive/core/sync/document_download_queue.dart';
import 'package:newmsdcarcheive/core/sync/document_sync_orchestrator.dart';
import 'package:newmsdcarcheive/core/services/workflow_tour_service.dart';
import 'package:newmsdcarcheive/view/widgets/common/anchored_int_dropdown.dart';
import 'package:newmsdcarcheive/view/widgets/common/document_table_shimmer.dart';
import '../../controller/main_page_controller.dart';

class InboxPageSader extends StatefulWidget {
  const InboxPageSader({
    super.key,
    this.source = SaderInboxSource.recent,
  });

  final SaderInboxSource source;

  @override
  State<InboxPageSader> createState() => _InboxPageSaderState();
}

class _InboxPageSaderState extends State<InboxPageSader> {
  WorkflowTourService get tourService => Get.isRegistered<WorkflowTourService>()
      ? Get.find<WorkflowTourService>()
      : Get.put(WorkflowTourService());
  final List<bool> _selected = [];
  MainPageController mainPageController = Get.find();
  final List<Map<String, dynamic>> _data = [];
  final List<Map<String, dynamic>> _filteredData = [];
  final TextEditingController _searchController = TextEditingController();
  final DocumentDetailsControllerSader documentDetailsController =
      Get.find<DocumentDetailsControllerSader>();

  late final SaderInboxScope _scope = SaderInboxScope.fromSource(widget.source);
  bool get _isArchive => _scope.source == SaderInboxSource.archive;

  InboxControllerSader get _recentController =>
      Get.find<InboxControllerSader>();
  InboxControllerSaderArchive get _archiveController =>
      Get.find<InboxControllerSaderArchive>();

  bool get _isOnline =>
      Get.find<ConnectionService>().currentMode.value != AppMode.offline;

  late final Worker _modeWorker;

  RxList<DocumentModelSader> get _documents =>
      _isArchive ? _archiveController.documents : _recentController.documents;
  RxBool get _isLoading =>
      _isArchive ? _archiveController.isLoading : _recentController.isLoading;
  Rx<dp.DatePeriod?> get _selectedPeriodRx => _isArchive
      ? _archiveController.selectedPeriod
      : _recentController.selectedPeriod;

  void _searchInController(String query) {
    if (_isArchive) {
      _archiveController.searchDocuments(query);
    } else {
      _recentController.searchDocuments(query);
    }
  }

  Future<void> _filterByDate(dp.DatePeriod period) async {
    if (_isArchive) {
      await _archiveController.filterDocumentsByDate(period);
    } else {
      await _recentController.filterDocumentsByDate(period);
    }
  }

  Future<void> _refreshAfterDetails() async {
    if (_isArchive) {
      await _archiveController.reloadFromDbAfterSync();
    } else {
      await _recentController.applyAllFilters();
    }
  }

  late final StreamSubscription _docListener; // ✅ Subscription for cleanup

  /// بعد ضغط مطوّل: تجاهل فتح الصف اللي بيحصل مع رفع الإصبع.
  bool _suppressNextRowOpen = false;

  int _rowsPerPage = 10;
  int _currentPage = 0;

  List<Map<String, dynamic>> get _tableRows {
    if (_filteredData.isNotEmpty || _searchController.text.trim().isNotEmpty) {
      return _filteredData;
    }
    return _mapDocuments(_documents.toList());
  }

  List<Map<String, dynamic>> get _paginatedData {
    final rows = _tableRows;
    final start = _currentPage * _rowsPerPage;
    final end = start + _rowsPerPage;
    return rows.sublist(
      start,
      end > rows.length ? rows.length : end,
    );
  }

  dp.DatePeriod? selectedPeriod;
  FilterOption selectedOption = FilterOption.option1;
  
  String formatDateOnly(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year.toString().padLeft(4, '0')}';
  }

  int get _totalPages => (_tableRows.length / _rowsPerPage).ceil();

  static const double _serialColumnWidth = 40;
  static const double _downloadColumnWidth = 28;
  static const double _dateColumnWidth = 78;
  static const double _docNoColumnWidth = 68;
  static const double _confirmColumnWidth = 58;

  Map<String, double> _calculateColumnWidths(double totalWidth) {
    const serialW = _serialColumnWidth;
    const downloadW = _downloadColumnWidth;
    const dateW = _dateColumnWidth;
    const docNoW = _docNoColumnWidth;
    const topicW = 88.0;
    const confirmW = _confirmColumnWidth;

    double fixedTotal = serialW + downloadW + dateW + docNoW + topicW;
    if (!_isOnline) {
      fixedTotal += confirmW;
    }

    const baseSubject = 285.0;
    const baseToDep = 115.0;
    const baseFromDep = 110.0;

    final totalNeeded = fixedTotal + baseSubject + baseToDep + baseFromDep;
    final availableWidth = totalWidth - 10.0;

    final Map<String, double> widths = {
      'serial': serialW,
      'download': downloadW,
      'date': dateW,
      'docNo': docNoW,
      'topic': topicW,
    };
    if (!_isOnline) {
      widths['confirm'] = confirmW;
    }

    if (availableWidth >= totalNeeded) {
      final extra = availableWidth - totalNeeded;
      widths['subject'] = baseSubject + (extra * 0.65);
      widths['toDep'] = baseToDep + (extra * 0.15);
      widths['fromDep'] = baseFromDep + (extra * 0.20);
    } else {
      final contentAvailable =
          (availableWidth - fixedTotal).clamp(100.0, double.infinity);
      final contentNeeded = baseSubject + baseToDep + baseFromDep;
      final scale =
          contentNeeded > 0 ? (contentAvailable / contentNeeded) : 1.0;
      widths['subject'] = baseSubject * scale;
      widths['toDep'] = baseToDep * scale;
      widths['fromDep'] = baseFromDep * scale;
    }

    return widths;
  }

  Widget _buildColumnHeader(
    String title,
    double width, {
    TextAlign textAlign = TextAlign.start,
    bool singleLine = false,
  }) {
    return SizedBox(
      width: width,
      child: Text(
        title,
        textAlign: textAlign,
        maxLines: singleLine ? 1 : 2,
        softWrap: !singleLine,
        overflow: TextOverflow.visible,
        style: const TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 12,
          height: 1.25,
        ),
      ),
    );
  }

  Widget _buildEllipsisTooltipText(
    String? text, {
    required double width,
    TextAlign textAlign = TextAlign.start,
    int maxLines = 1,
    TextStyle? style,
  }) {
    final display = (text ?? '').toString().trim();
    if (display.isEmpty) {
      return Text('-', textAlign: textAlign, style: style);
    }

    final textWidget = Text(
      display,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      softWrap: false,
      style: style,
    );

    return Tooltip(
      message: display,
      preferBelow: false,
      waitDuration: const Duration(milliseconds: 350),
      child: SizedBox(width: width, child: textWidget),
    );
  }

  List<DataColumn> _buildColumns(double w) {
    final colWidths = _calculateColumnWidths(w);
    return [
      DataColumn(
        label: SizedBox(
          width: colWidths['serial'],
          child: const Text('#', textAlign: TextAlign.center),
        ),
      ),
      DataColumn(
        label: SizedBox(
          width: colWidths['subject'],
          child: const Text('الشأن'),
        ),
      ),
      DataColumn(
        label: _buildColumnHeader('التاريخ', colWidths['date']!),
      ),
      DataColumn(
        label: _buildColumnHeader('صادر الى', colWidths['toDep']!),
      ),
      DataColumn(
        label: _buildColumnHeader(
          'رقم',
          colWidths['docNo']!,
          textAlign: TextAlign.center,
          singleLine: true,
        ),
      ),
      DataColumn(
        label: _buildColumnHeader('المختص', colWidths['fromDep']!),
      ),
      DataColumn(
        label: _buildColumnHeader(
          'الموضوع',
          colWidths['topic']!,
          textAlign: TextAlign.center,
          singleLine: true,
        ),
      ),
      if (!_isOnline)
        DataColumn(
          label: _buildColumnHeader(
            'التصديق',
            colWidths['confirm']!,
            textAlign: TextAlign.center,
            singleLine: true,
          ),
        ),
      // عمود حالة التحميل — آخر عمود
      DataColumn(
        label: SizedBox(
          width: colWidths['download'],
          child: const Center(
            child: Icon(Icons.download_outlined, size: 18),
          ),
        ),
      ),
    ];
  }

  List<DataCell> _buildCells({
    required BuildContext context,
    required Map<String, dynamic> rowData,
    required DocumentModelSader row,
    required int index,
    required double w,
    required String toDepRaw,
    required List<String> toDepList,
  }) {
    final colWidths = _calculateColumnWidths(w);
    return [
      DataCell(
        SizedBox(
          width: colWidths['serial'],
          child: GestureDetector(
            onLongPress: () {
              _suppressNextRowOpen = true;
              _showClearFileCacheDialog(row);
            },
            child: Align(
              alignment: Alignment.center,
              child: Text(
                (_currentPage * _rowsPerPage + index + 1).toString(),
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                softWrap: false,
              ),
            ),
          ),
        ),
      ),
      DataCell(
        _buildEllipsisTooltipText(
          rowData['name']?.toString(),
          width: colWidths['subject']!,
          maxLines: 2,
        ),
      ),
      DataCell(
        SizedBox(
          width: colWidths['date'],
          child: Text(
            rowData['date']?.toString() ?? '-',
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.clip,
            style: const TextStyle(fontSize: 12),
          ),
        ),
      ),
      DataCell(
        SizedBox(
          width: colWidths['toDep'],
          child: _buildToDepCell(
            toDepRaw,
            hasMore: toDepList.length > 1,
          ),
        ),
        onTap: toDepList.length > 1
            ? () => _showRemainingToDepDialog(
                  context,
                  destinations: toDepList,
                  documentTitle: rowData['name']?.toString() ?? '',
                  documentNumber: rowData['doc_no']?.toString(),
                  documentDate: rowData['date']?.toString(),
                )
            : null,
      ),
      DataCell(
        _buildEllipsisTooltipText(
          rowData['doc_no']?.toString(),
          width: colWidths['docNo']!,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12),
        ),
      ),
      DataCell(
        _buildEllipsisTooltipText(
          rowData['fromDep']?.toString(),
          width: colWidths['fromDep']!,
        ),
      ),
      DataCell(
        SizedBox(
          width: colWidths['topic'],
          child: Align(
            alignment: Alignment.center,
            child: DataCellSubjectSader(row: row),
          ),
        ),
      ),
      if (!_isOnline)
        DataCell(
          SizedBox(
            width: colWidths['confirm'],
            child: Align(
              alignment: Alignment.center,
              child: Icon(
                row.isConfirmed == 0
                    ? Icons.hourglass_top_sharp
                    : row.isConfirmed == 1
                        ? Icons.close_outlined
                        : Icons.done,
                color: row.isConfirmed == 0
                    ? Colors.orange
                    : row.isConfirmed == 1
                        ? Colors.red
                        : Colors.green,
                size: 28,
              ),
            ),
          ),
        ),
      // خلية حالة التحميل — آخر عمود
      DataCell(
        SizedBox(
          width: colWidths['download'],
          child: Center(
            child: DocumentDownloadStatusIcon(
              kind: _scope.inboxKind,
              documentId: row.documentId,
            ),
          ),
        ),
      ),
    ];
  }

  void _resetAmanahScope() {
    selectedOption = FilterOption.option1;
    if (_isArchive) {
      _archiveController.setAmanahOnly(false);
    } else {
      _recentController.setAmanahOnly(false);
    }
  }

  List<Map<String, dynamic>> _mapDocuments(
    List<DocumentModelSader> documents,
  ) {
    return documents
        .map(
          (doc) => <String, dynamic>{
            'id': doc.id,
            'document': doc,
            'doc_no': doc.documentNumber,
            'name': doc.documentTitle,
            'date': doc.documentDate,
            'toDep': doc.toDep,
            'fromDep': doc.fromDep,
            'security': doc.security,
          },
        )
        .toList();
  }

  void _applyDocumentsToTable(List<DocumentModelSader> documents) {
    _data
      ..clear()
      ..addAll(_mapDocuments(documents));
    _filteredData
      ..clear()
      ..addAll(_data);
    _currentPage = 0;
    _selected
      ..clear()
      ..addAll(List<bool>.generate(_filteredData.length, (_) => false));
  }

  @override
  void initState() {
    super.initState();
    _resetAmanahScope();
    if (_isArchive) {
      _archiveController.ensureDefaultDatePeriod();
      selectedPeriod = _archiveController.selectedPeriod.value;
      _archiveController.loadDocuments();
    } else {
      // Only set to 'all' if not already set (first open)
      if (_recentController.isConfirmedFilter.value.isEmpty) {
        _recentController.isConfirmedFilter.value = 'all';
      }
      _recentController.ensureDefaultDatePeriod();
      selectedPeriod = _recentController.selectedPeriod.value;
      _recentController.loadDocuments();
    }
    _searchController.addListener(_onSearchChanged);

    _applyDocumentsToTable(_documents.toList());
    _docListener = _documents.listen((documents) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _applyDocumentsToTable(documents));
      });
    });
    _modeWorker = ever(Get.find<ConnectionService>().currentMode, (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _resetAmanahScope();
    documentDetailsController.documents.value = List.from(_documents);
    _searchController.removeListener(_onSearchChanged);
    _searchController.dispose();
    _docListener.cancel(); // ✅ Cancel subscription to prevent memory leaks
    _modeWorker.dispose(); // ✅ Cancel mode toggle listener

    super.dispose();
  }

  void _onSearchChanged() {
    final query = _searchController.text.trim().toLowerCase();
    setState(() {
      // Always reset to the first page when filtering
      _currentPage = 0;

      if (query.isEmpty) {
        _filteredData.clear();
        _filteredData.addAll(_data);
      } else {
        _filteredData.clear();
        _filteredData.addAll(_data.where((item) => matchesSaderSearchFields(
              title: (item["name"] ?? '').toString(),
              documentNumber: (item["doc_no"] ?? '').toString(),
              fromDep: (item["fromDep"] ?? '').toString(),
              toDep: (item["toDep"] ?? '').toString(),
              rawQuery: query,
            )));
      }

      // Reset selection state after filtering
      _selected.clear();
      _selected.addAll(List<bool>.generate(_filteredData.length, (_) => false));
    });
  }

  List<String> _parseToDepList(String raw) {
    return raw
        .split(',')
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList();
  }

  Widget _buildToDepDialogMetaRow({
    required IconData icon,
    required String label,
    required String value,
    int maxLines = 2,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Colors.white.withValues(alpha: 0.92), size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: RichText(
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              text: TextSpan(
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.92),
                  fontSize: 13,
                  height: 1.45,
                ),
                children: [
                  TextSpan(text: '$label: '),
                  TextSpan(
                    text: value,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showRemainingToDepDialog(
    BuildContext context, {
    required List<String> destinations,
    required String documentTitle,
    String? documentNumber,
    String? documentDate,
  }) {
    if (destinations.length <= 1) return;

    final dialogHeight = (Get.height * 0.78).clamp(360.0, Get.height * 0.85);

    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        clipBehavior: Clip.antiAlias,
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: SizedBox(
            width: Get.width * 0.42,
            height: dialogHeight,
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(20, 16, 8, 16),
                  color: AppColor.primaryColor,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(Icons.send_outlined,
                            color: Colors.white, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'صادر الى',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            if (documentTitle.trim().isNotEmpty)
                              _buildToDepDialogMetaRow(
                                icon: Icons.article_outlined,
                                label: 'الشأن',
                                value: documentTitle.trim(),
                              ),
                            if ((documentNumber ?? '').isNotEmpty ||
                                (documentDate ?? '').isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Row(
                                  children: [
                                    if ((documentNumber ?? '').isNotEmpty) ...[
                                      Icon(
                                        Icons.tag_outlined,
                                        color: Colors.white
                                            .withValues(alpha: 0.92),
                                        size: 18,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: RichText(
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          text: TextSpan(
                                            style: TextStyle(
                                              color: Colors.white
                                                  .withValues(alpha: 0.92),
                                              fontSize: 13,
                                              height: 1.45,
                                            ),
                                            children: [
                                              const TextSpan(text: 'الرقم: '),
                                              TextSpan(
                                                text: documentNumber!.trim(),
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                    if ((documentNumber ?? '').isNotEmpty &&
                                        (documentDate ?? '').isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10),
                                        child: Text(
                                          '·',
                                          style: TextStyle(
                                            color: Colors.white
                                                .withValues(alpha: 0.75),
                                            fontSize: 14,
                                          ),
                                        ),
                                      ),
                                    if ((documentDate ?? '').isNotEmpty) ...[
                                      Icon(
                                        Icons.calendar_today_outlined,
                                        color: Colors.white
                                            .withValues(alpha: 0.92),
                                        size: 18,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: RichText(
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          text: TextSpan(
                                            style: TextStyle(
                                              color: Colors.white
                                                  .withValues(alpha: 0.92),
                                              fontSize: 13,
                                              height: 1.45,
                                            ),
                                            children: [
                                              const TextSpan(text: 'التاريخ: '),
                                              TextSpan(
                                                text: documentDate!.trim(),
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(dialogContext).pop(),
                        tooltip: 'إغلاق',
                        icon: const Icon(Icons.close, color: Colors.white),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    itemCount: destinations.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final destination = destinations[index];
                      return Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 26,
                              height: 26,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: AppColor.primaryColor
                                    .withValues(alpha: 0.12),
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                '${index + 1}',
                                style: const TextStyle(
                                  color: AppColor.primaryColor,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                destination,
                                style: const TextStyle(fontSize: 14),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColor.primaryColor,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text('إغلاق'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildToDepCell(String toDep, {required bool hasMore}) {
    final destinations = _parseToDepList(toDep);
    final firstDestination =
        destinations.isNotEmpty ? destinations.first : toDep;
    final remainingCount = destinations.length > 1 ? destinations.length - 1 : 0;

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(
          child: Text(
            firstDestination,
            overflow: TextOverflow.ellipsis,
            softWrap: false,
            maxLines: 1,
          ),
        ),
        if (remainingCount > 0) ...[
          const SizedBox(width: 2),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
            decoration: BoxDecoration(
              color: AppColor.primaryColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '+$remainingCount',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 11,
                color: AppColor.primaryColor,
              ),
            ),
          ),
        ],
      ],
    );

    if (!hasMore) return content;

    return Tooltip(
      message: 'عرض جميع الجهات',
      child: content,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final subtleSurface =
        isDark ? const Color(0xFF243B4D) : const Color(0xffECEFF5);
    final dialogSurface =
        isDark ? const Color(0xFF1E3A4A) : Colors.white;
    final primaryText = isDark ? Colors.white : Colors.black;
    final screenW = MediaQuery.sizeOf(context).width;
    final barH = InboxToolbarMetrics.heightFor(screenW);
    final barFont = InboxToolbarMetrics.fontSizeFor(screenW);
    final barIcon = InboxToolbarMetrics.iconSizeFor(screenW);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        body: Column(
          children: [
            KeyedSubtree(
              key: tourService.saderToolbarKey,
              child: InboxToolbarBar(
                search: KeyedSubtree(
                  key: tourService.saderSearchKey,
                  child: SearchBarInboxSader(
                    searchController: _searchController,
                    onSearch: _searchInController,
                  ),
                ),
                actions: [
                  KeyedSubtree(
                    key: tourService.saderFilterActionsKey,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!_isArchive)
                          Obx(() {
                            final isOnline =
                                Get.find<ConnectionService>().currentMode.value ==
                                    AppMode.online;
                            final amanahOn = _recentController.amanahOnly.value;
                            final confirmed = _recentController.isConfirmedFilter.value;
                            final groupValue = amanahOn
                                ? FilterOption.amanah
                                : !isOnline && confirmed == 'منتظر التصديق'
                                    ? FilterOption.option2
                                    : !isOnline && confirmed == 'تم التصديق'
                                        ? FilterOption.option3
                                        : !isOnline && confirmed == 'لم يتم التصديق'
                                            ? FilterOption.option4
                                            : FilterOption.option1;
                            return Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FilterSwitchOption(
                                  label: isOnline ? 'كل المكاتبات' : 'الكل',
                                  value: FilterOption.option1,
                                  groupValue: groupValue,
                                  onChanged: (_) {
                                    setState(() {
                                      selectedOption = FilterOption.option1;
                                    });
                                    _recentController
                                        .filterDocumentsByConfirmation('الكل');
                                  },
                                ),
                                if (!isOnline) ...[
                                  const SizedBox(width: 6),
                                  FilterSwitchOption(
                                    label: 'منتظر التصديق',
                                    value: FilterOption.option2,
                                    groupValue: groupValue,
                                    onChanged: (_) {
                                      setState(() {
                                        selectedOption = FilterOption.option2;
                                      });
                                      _recentController.filterDocumentsByConfirmation(
                                          'منتظر التصديق');
                                    },
                                  ),
                                  const SizedBox(width: 6),
                                  FilterSwitchOption(
                                    label: 'تم التصديق',
                                    value: FilterOption.option3,
                                    groupValue: groupValue,
                                    onChanged: (_) {
                                      setState(() {
                                        selectedOption = FilterOption.option3;
                                      });
                                      _recentController.filterDocumentsByConfirmation(
                                          'تم التصديق');
                                    },
                                  ),
                                  const SizedBox(width: 6),
                                  FilterSwitchOption(
                                    label: 'لم يتم التصديق',
                                    value: FilterOption.option4,
                                    groupValue: groupValue,
                                    onChanged: (_) {
                                      setState(() {
                                        selectedOption = FilterOption.option4;
                                      });
                                      _recentController.filterDocumentsByConfirmation(
                                          'لم يتم التصديق');
                                    },
                                  ),
                                ],
                                const SizedBox(width: 6),
                                FilterSwitchOption(
                                  label: 'الأمانة',
                                  value: FilterOption.amanah,
                                  groupValue: groupValue,
                                  onChanged: (_) {
                                    setState(() {
                                      selectedOption = FilterOption.amanah;
                                    });
                                    _recentController.setAmanahOnly(true);
                                  },
                                ),
                                const SizedBox(width: 6),
                              ],
                            );
                          }),
                        if (_isArchive)
                          Obx(() {
                            final scopeValue = _archiveController.amanahOnly.value
                                ? FilterOption.amanah
                                : FilterOption.option1;
                            return Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FilterSwitchOption(
                                  label: 'كل المكاتبات',
                                  value: FilterOption.option1,
                                  groupValue: scopeValue,
                                  onChanged: (_) {
                                    _archiveController.setAmanahOnly(false);
                                  },
                                ),
                                const SizedBox(width: 6),
                                FilterSwitchOption(
                                  label: 'الأمانة',
                                  value: FilterOption.amanah,
                                  groupValue: scopeValue,
                                  onChanged: (_) {
                                    _archiveController.setAmanahOnly(true);
                                  },
                                ),
                                const SizedBox(width: 6),
                              ],
                            );
                          }),
                      ],
                    ),
                  ),
                ],
                dateFilter: KeyedSubtree(
                  key: tourService.saderDateFilterKey,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      minimumSize: Size(0, barH),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      backgroundColor: subtleSurface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Obx(() {
                          final period = _selectedPeriodRx.value;
                          return Text(
                            period == null
                                ? 'تحديد فترة'
                                : '${formatDateOnly(period.start)} - ${formatDateOnly(period.end)}',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: primaryText,
                              fontSize: barFont,
                            ),
                          );
                        }),
                        const SizedBox(width: 6),
                        Icon(
                          Icons.calendar_month,
                          size: barIcon,
                          color: isDark ? Colors.white : Colors.blue,
                        ),
                      ],
                    ),
                    onPressed: () async {
                      final dp.DatePeriod? picked =
                          await Get.dialog<dp.DatePeriod>(
                        Dialog(
                          backgroundColor: dialogSurface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: SizedBox(
                            width: Get.width * 0.3,
                            height: Get.height * 0.62,
                            child: Column(
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 15),
                                  child: Text(
                                    'تحديد فترة',
                                    style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.bold,
                                      color: primaryText,
                                    ),
                                  ),
                                ),
                                const Expanded(child: DateRangePicker()),
                              ],
                            ),
                          ),
                        ),
                      );
                      if (picked != null) {
                        setState(() {
                          selectedPeriod = picked;
                        });
                        await _filterByDate(picked);
                      }
                    },
                  ),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Obx(() {
                      final isOnline =
                          Get.find<ConnectionService>().currentMode.value ==
                              AppMode.online;
                      if (!isOnline) return const SizedBox.shrink();
                      final button = InboxRefreshButton(
                        isBusy: _isArchive
                            ? _archiveController.isRefreshing.value
                            : _recentController.isRefreshing.value,
                        onPressed: () {
                          if (_isArchive) {
                            _archiveController.refreshFromServer();
                          } else {
                            _recentController.refreshFromServer();
                          }
                        },
                      );
                      if (_isArchive) return button;
                      return KeyedSubtree(
                        key: tourService.saderRefreshKey,
                        child: button,
                      );
                    }),
                    const SizedBox(width: 6),
                    KeyedSubtree(
                      key: tourService.saderHelpButtonKey,
                      child: InboxTourButton(
                        showLabel: false,
                        onPressed: () {
                          tourService.showTour(context, force: true, isSader: true);
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: KeyedSubtree(
                key: tourService.saderTableKey,
                child: RefreshIndicator(
                  color: AppColor.primaryColor,
                  backgroundColor:
                      isDark ? const Color(0xFF1E3A4A) : Colors.white,
                  onRefresh: () async {
                    if (_isArchive) {
                      await _archiveController.refreshFromServer();
                    } else {
                      await _recentController.refreshFromServer();
                    }
                  },
                  child: Obx(() {
              final bootstrapping =
                  Get.isRegistered<DocumentSyncOrchestrator>() &&
                      Get.find<DocumentSyncOrchestrator>()
                          .isInitialLoginSync
                          .value;
              final docs = _documents.toList();
              if (bootstrapping || _isLoading.value) {
                return const DocumentTableShimmer(isSader: true);
              } else if (docs.isEmpty) {
                return LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: SizedBox(
                      height: constraints.maxHeight,
                      child: Opacity(
                        opacity: 0.5,
                        child: Image.asset(
                          "assets/icons/empty_attachment.png",
                          width: Get.width,
                          height: Get.width * 0.5,
                        ),
                      ),
                    ),
                  ),
                );
              } else {
                return Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      SingleChildScrollView(
                        scrollDirection: Axis.vertical,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final w = constraints.maxWidth;
                            return ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: w),
                          child: DataTable(
                            showCheckboxColumn: false,
                            dataRowMaxHeight: 60,
                            horizontalMargin: 4,
                            columnSpacing: 0,
                            headingRowColor: WidgetStateProperty.all(
                              isDark
                                  ? const Color(0xFF243B4D)
                                  : const Color(0xFFF7F8FA),
                            ),
                            headingTextStyle: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: primaryText,
                            ),
                            dataTextStyle: TextStyle(color: primaryText),
                            columns: _buildColumns(w),
                            rows: List<DataRow>.generate(
                              _paginatedData.length,
                              (index) {
                                final rowData = _paginatedData[index];
                                final mapped = rowData["document"];
                                if (mapped is! DocumentModelSader) {
                                  return DataRow(
                                    cells: _buildColumns(w)
                                        .map((_) => const DataCell(
                                            SizedBox.shrink()))
                                        .toList(),
                                  );
                                }
                                final row = mapped;
                                final globalIndex =
                                    _currentPage * _rowsPerPage + index;
                                final toDepRaw =
                                    rowData["toDep"]?.toString() ?? '';
                                final toDepList = _parseToDepList(toDepRaw);

                                return DataRow(
                                  color:
                                      WidgetStateProperty.resolveWith((states) {
                                    if (_selected.length > globalIndex &&
                                        _selected[globalIndex]) {
                                      return Colors.transparent;
                                    }
                                    return Colors.transparent;
                                  }),
                                  selected: _selected.length > globalIndex
                                      ? _selected[globalIndex]
                                      : false,
                                  onSelectChanged: (v) {
                                    if (_suppressNextRowOpen) {
                                      _suppressNextRowOpen = false;
                                      return;
                                    }
                                    setState(() {
                                      _selected[globalIndex] = v ?? false;
                                    });
                                    documentDetailsController.documents.value =
                                        _documents;

                                    Get.to(() => DocumentDetailsPageSader(
                                          document: row,
                                          documentList: _documents.toList(),
                                          source: _scope.source,
                                        ))?.then((_) {
                                      _refreshAfterDetails();
                                    });
                                  },
                                  cells: _buildCells(
                                    context: context,
                                    rowData: rowData,
                                    row: row,
                                    index: index,
                                    w: w,
                                    toDepRaw: toDepRaw,
                                    toDepList: toDepList,
                                  ),
                                );
                              },
                            ),
                          ),
                        );
                          },
                        ),
                      ),
                    ],
                  ),
                );
              }
            })))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  // 1. يمين (RTL): أزرار التنقل بين الصفحات
                  GestureDetector(
                    onTap: _currentPage > 0
                        ? () {
                            setState(() {
                              _currentPage--;
                            });
                          }
                        : null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: _currentPage > 0
                            ? subtleSurface
                            : (isDark
                                ? const Color(0xFF1E3A4A)
                                : Colors.white),
                        border: Border.all(
                          color: Colors.grey,
                          width: 1.5,
                        ),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Icon(
                        Icons.chevron_left,
                        color: _currentPage == 0
                            ? Colors.grey
                            : primaryText,
                        size: 24,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Text(
                      "${_currentPage + 1} / ${_totalPages == 0 ? 1 : _totalPages}",
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.bold,
                        color: primaryText,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: _currentPage < _totalPages - 1
                        ? () {
                            setState(() {
                              _currentPage++;
                            });
                          }
                        : null,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: _currentPage < _totalPages - 1
                            ? subtleSurface
                            : (isDark
                                ? const Color(0xFF1E3A4A)
                                : Colors.white),
                        border: Border.all(
                          color: Colors.grey,
                          width: 1.5,
                        ),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Icon(
                        Icons.chevron_right,
                        color: _currentPage < _totalPages - 1
                            ? primaryText
                            : Colors.grey,
                        size: 24,
                      ),
                    ),
                  ),

                  const Spacer(),

                  // 2. المنتصف: إجمالي المكاتبات مع إطار حول العدد
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        "إجمالي المكاتبات: ",
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: primaryText,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: subtleSurface,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: isDark
                                ? Colors.white38
                                : Colors.grey.shade400,
                            width: 1.5,
                          ),
                        ),
                        child: Text(
                          "${_tableRows.length}",
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: primaryText,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const Spacer(),

                  // 3. يسار: عدد المكاتبات بالصفحة
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        "عدد المكاتبات بالصفحة:",
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: primaryText,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          color: subtleSurface,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: isDark
                                ? Colors.white38
                                : Colors.grey.shade400,
                            width: 1.5,
                          ),
                        ),
                        child: AnchoredIntDropdown(
                          value: _rowsPerPage,
                          items: const [10, 15, 20, 30, 50],
                          textColor: primaryText,
                          menuColor: isDark
                              ? const Color(0xFF1E3A4A)
                              : Colors.white,
                          onChanged: (value) {
                            setState(() {
                              _rowsPerPage = value;
                              _currentPage = 0;
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// ضغط مطوّل على رقم المسلسل — إعادة تحميل الملف من السيرفر (أونلاين فقط).
  Future<void> _showClearFileCacheDialog(DocumentModelSader document) async {
    if (!mounted) return;

    final online = Get.isRegistered<ConnectionService>() &&
        Get.find<ConnectionService>().currentMode.value == AppMode.online;
    if (!online) {
      showStatusSnackbar(
        'غير متصل',
        'إعادة تحميل الملف من السيرفر متاحة أثناء الاتصال فقط',
        isSuccess: false,
      );
      return;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final result = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: true,
      builder: (dialogContext) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            backgroundColor:
                isDark ? const Color(0xFF1E3A4A) : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            title: const Row(
              children: [
                Icon(Icons.cloud_download_outlined,
                    color: Colors.orange, size: 28),
                SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'إعادة تحميل الملف من السيرفر',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: MediaQuery.sizeOf(dialogContext).width * 0.4,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'هيتعاد تحميل ملف PDF لهذه المكاتبة من السيرفر واستبدال النسخة المحلية.\n'
                    'التوقيعات والإعدادات مش هتتأثر.',
                    style: TextStyle(fontSize: 15, height: 1.4),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white10 : Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      document.documentTitle,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColor.primaryColor,
                  foregroundColor: Colors.white,
                ),
                child: const Text('إعادة التحميل'),
              ),
            ],
          ),
        );
      },
    );

    if (!mounted || result != true) return;
    await _clearDocumentFileCacheAndReload(
      documentId: document.documentId,
      kind: _scope.inboxKind,
    );
  }

  Future<void> _clearDocumentFileCacheAndReload({
    required String documentId,
    required DocumentInboxKind kind,
  }) async {
    if (!mounted) return;

    final online = Get.isRegistered<ConnectionService>() &&
        Get.find<ConnectionService>().currentMode.value == AppMode.online;
    if (!online) {
      showStatusSnackbar(
        'غير متصل',
        'إعادة تحميل الملف من السيرفر متاحة أثناء الاتصال فقط',
        isSuccess: false,
      );
      return;
    }

    showDialog<void>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (dialogContext) {
        return const PopScope(
          canPop: false,
          child: Center(
            child: Card(
              child: Padding(
                padding: EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text('جاري إعادة تحميل الملف من السيرفر...'),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );

    try {
      final cleared = await DocumentFileService.instance.clearDocumentFileCache(
        docId: documentId,
        filesTable: kind.filesTable,
        storagePrefKey: kind.storagePrefKey,
      );

      if (Get.isRegistered<DocumentDownloadQueue>()) {
        Get.find<DocumentDownloadQueue>().markCacheCleared(kind, documentId);
      }

      var redownloaded = false;
      if (cleared && Get.isRegistered<DocumentDownloadQueue>()) {
        redownloaded = await Get.find<DocumentDownloadQueue>().downloadNow(
          kind,
          documentId,
          forceRefresh: true,
        );
      }

      if (mounted) Navigator.of(context, rootNavigator: true).pop();

      if (!cleared) {
        showStatusSnackbar(
          'خطأ',
          'تعذر إعادة تحميل الملف من السيرفر',
          isSuccess: false,
        );
        return;
      }
      if (redownloaded) {
        showStatusSnackbar(
          'تم',
          'تم إعادة تحميل الملف من السيرفر بنجاح',
          isSuccess: true,
        );
      } else {
        showStatusSnackbar(
          'تنبيه',
          'تم تجهيز إعادة التحميل — أعد فتح المكاتبة إن لم يتحدّث الملف',
          isSuccess: false,
        );
      }
    } catch (e) {
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
      showStatusSnackbar(
        'خطأ',
        'فشل إعادة تحميل الملف من السيرفر',
        isSuccess: false,
      );
    }
  }
}
