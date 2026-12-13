import 'dart:async'; // <-- Required for StreamSubscription
import 'package:flutter/material.dart';
import 'package:flutter_date_pickers/flutter_date_pickers.dart' as dp;
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_wared.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_wared_secondary.dart';
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/core/api/app_mode.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/constant/inbox_toolbar.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/core/services/connection_service.dart';
import 'package:newmsdcarcheive/core/services/document_file_service.dart';
import 'package:newmsdcarcheive/model/document_model.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/FilterSwitchOption.dart';
import 'package:newmsdcarcheive/core/database/wared_inbox_scope.dart';
import 'package:newmsdcarcheive/core/sync/document_download_queue.dart';
import 'package:newmsdcarcheive/core/sync/document_sync_orchestrator.dart';
import 'package:newmsdcarcheive/core/sync/file_download_status.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/document_download_status_icon.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/wared/data_cell_subject_wared.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/date_range_picker.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/inbox_toolbar_controls.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/wared/search_bar_inbox_wared.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/column_settings_dialog.dart';
import 'package:newmsdcarcheive/view/widgets/common/anchored_int_dropdown.dart';
import 'package:newmsdcarcheive/view/widgets/common/document_table_shimmer.dart';
import 'package:newmsdcarcheive/core/services/workflow_tour_service.dart';
import 'document_details_page_wared.dart';

class InboxPageWared extends StatefulWidget {
  final WaredInboxSource source;

  const InboxPageWared({
    super.key,
    this.source = WaredInboxSource.recent,
  });

  @override
  State<InboxPageWared> createState() => _InboxPageWaredState();
}

class _InboxPageWaredState extends State<InboxPageWared> {
  WorkflowTourService get tourService => Get.isRegistered<WorkflowTourService>()
      ? Get.find<WorkflowTourService>()
      : Get.put(WorkflowTourService());
  final List<bool> _selected = [];
  bool _isAllSelected = false;
  MainPageController mainPageController = Get.find();
  final List<Map<String, dynamic>> _data = [];
  final List<Map<String, dynamic>> _filteredData = [];
  final TextEditingController _searchController = TextEditingController();
  final InboxControllerWared inboxController = Get.find<InboxControllerWared>();
  final DocumentDetailsControllerWared documentDetailsController =
      Get.find<DocumentDetailsControllerWared>();

  late final StreamSubscription _docListener; // ✅ Subscription for cleanup
  late final Worker _modeWorker; // ✅ Auto-rebuild on online/offline mode toggle

  int _rowsPerPage = 10;
  int _currentPage = 0;

  List<Map<String, dynamic>> get _paginatedData {
    final start = _currentPage * _rowsPerPage;
    final end = start + _rowsPerPage;
    return _filteredData.sublist(
      start,
      end > _filteredData.length ? _filteredData.length : end,
    );
  }

  dp.DatePeriod? selectedPeriod;
  FilterOption selectedOption = FilterOption.option1;

  bool get _isSecondary => widget.source != WaredInboxSource.recent;
  bool get _isArchive => widget.source == WaredInboxSource.archive;
  bool get _isDirectionBranch =>
      widget.source == WaredInboxSource.directionBranch;

  bool get _isOnline =>
      Get.find<ConnectionService>().currentMode.value != AppMode.offline;

  bool get _shouldShowDistributionColumn {
    if (columnVisibility['distribution'] != true) return false;
    // في الوارد حديثاً ووارد اتجاه/الفرع: نخفيه في الـ online ونظهره في الـ offline
    if ((!_isSecondary || _isDirectionBranch) && _isOnline) return false;
    return true;
  }

  WaredInboxScope get _scope => WaredInboxScope.fromSource(widget.source);

  DocumentInboxKind get _downloadKind => _scope.inboxKind;

  InboxControllerWaredSecondary? get _secondaryController {
    switch (widget.source) {
      case WaredInboxSource.noBriefing:
      case WaredInboxSource.noBriefingAmana:
        return Get.find<InboxControllerWaredNoBriefing>();
      case WaredInboxSource.archive:
        return Get.find<InboxControllerWaredArchive>();
      case WaredInboxSource.directionBranch:
        return Get.find<InboxControllerWaredDirectionBranch>();
      case WaredInboxSource.recent:
        return null;
    }
  }

  void _searchDocuments(String query) {
    if (_isSecondary) {
      _secondaryController!.searchDocuments(query);
    } else {
      inboxController.searchDocuments(query);
    }
  }

  void _setSortOptions(String field, String order) {
    if (_isSecondary) {
      _secondaryController!.setSortOptions(field, order);
    } else {
      inboxController.setSortOptions(field, order);
    }
  }

  String get _activeSortOrder => _isSecondary
      ? _secondaryController!.sortOrder.value
      : inboxController.sortOrder.value;

  String get _activeSortField => _isSecondary
      ? _secondaryController!.sortField.value
      : inboxController.sortField.value;

  List<DocumentModel> get _activeDocumentsList => _isSecondary
      ? _secondaryController!.documents
      : inboxController.documents;

  // Column visibility management
  static const String _columnPrefsKey = 'wared_visible_columns_v2';
  static const String _legacyColumnPrefsKey = 'wared_visible_columns';
  static const int _maxVisibleColumns = 8;

  Map<String, bool> columnVisibility = {
    'number': true, // الرقم
    'subject': true, // الشأن
    'docInNo': false, // رقم الأرشيف
    'documentDate': true, // تاريخ التوزيع
    'lastModified': false, // تاريخ آخر تعديل
    'fromDep': true, // الجهة
    'topic': true, // الموضوع
    'distribution': true, // موقف التوزيع
    'fromDistDep': false, // الفرع المختص
    'security': false, // السرية
    // 'selection': true, // عمود الحذف — مُعطَّل (الحذف عبر long-press على #)
  };

  // static const double _selectionColumnWidth = 36; // عمود الحذف مُعطَّل
  static const double _serialColumnWidth = 40;
  static const double _downloadColumnWidth = 28;

  /// نص مقصوص مع Tooltip يعرض المحتوى كاملاً عند التمرير.
  Widget _buildEllipsisTooltipText(
    String? text, {
    double? width,
    TextAlign textAlign = TextAlign.start,
    int maxLines = 1,
    TextStyle? style,
  }) {
    final display = (text ?? '').toString().trim();
    if (display.isEmpty) {
      return Text(
        '-',
        textAlign: textAlign,
        style: style,
      );
    }

    final textWidget = Text(
      display,
      textAlign: textAlign,
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      softWrap: false,
      style: style,
    );

    final child =
        width != null ? SizedBox(width: width, child: textWidget) : textWidget;

    return Tooltip(
      message: display,
      preferBelow: false,
      waitDuration: const Duration(milliseconds: 350),
      child: child,
    );
  }

  // Widget _buildSelectionCheckbox — مُعطَّل مع عمود الحذف
  // Widget _buildHeaderSelectAllControl — مُعطَّل مع عمود الحذف

  String formatDateOnly(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year.toString().padLeft(4, '0')}';
  }

  void _toggleDocumentSort(String field) {
    final newOrder = (_activeSortField == field && _activeSortOrder == 'desc')
        ? 'asc'
        : 'desc';
    _setSortOptions(field, newOrder);
  }

  Future<void> _saveColumnPreferences() async {
    _sanitizeColumnVisibilityInPlace();
    final prefs = await SharedPreferences.getInstance();
    final visibleColumns = columnVisibility.entries
        .where((entry) => entry.value == true && entry.key != 'selection')
        .map((entry) => entry.key)
        .toList();
    await prefs.setStringList(_columnPrefsKey, visibleColumns);
  }

  /// يطبّق حد الأعمدة ويتجاهل المفاتيح القديمة (مثل selection).
  void _sanitizeColumnVisibilityInPlace() {
    columnVisibility.remove('selection');

    var visibleCount =
        columnVisibility.values.where((visible) => visible).length;
    if (visibleCount <= _maxVisibleColumns) return;

    var kept = 0;
    for (final key in columnVisibility.keys.toList()) {
      if (columnVisibility[key] != true) continue;
      if (kept < _maxVisibleColumns) {
        kept++;
        continue;
      }
      columnVisibility[key] = false;
    }
  }

  Future<void> _loadColumnPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    var savedColumns = prefs.getStringList(_columnPrefsKey);
    final migratedFromLegacy = savedColumns == null || savedColumns.isEmpty;

    if (migratedFromLegacy) {
      savedColumns = prefs.getStringList(_legacyColumnPrefsKey);
    }

    if (savedColumns != null && savedColumns.isNotEmpty) {
      for (final key in columnVisibility.keys) {
        columnVisibility[key] = false;
      }

      var enabled = 0;
      for (final column in savedColumns) {
        if (column == 'selection') continue;
        if (!columnVisibility.containsKey(column)) continue;
        if (enabled >= _maxVisibleColumns) break;
        columnVisibility[column] = true;
        enabled++;
      }

      if (columnVisibility.values.every((visible) => !visible)) {
        _setDefaultColumns();
      }
    } else {
      _setDefaultColumns();
    }

    _sanitizeColumnVisibilityInPlace();

    // احفظ الإعدادات المنظّفة تحت المفتاح الجديد (يصلّح أجهزة MDM تلقائياً).
    if (migratedFromLegacy || savedColumns != null) {
      final visibleColumns = columnVisibility.entries
          .where((e) => e.value == true && e.key != 'selection')
          .map((e) => e.key)
          .toList();
      await prefs.setStringList(_columnPrefsKey, visibleColumns);
    }

    if (mounted) setState(() {});
  }

  void _setDefaultColumns() {
    // Reset all columns to false first
    for (String key in columnVisibility.keys) {
      columnVisibility[key] = false;
    }

    // Set the default columns to display on load
    List<String> defaultColumns = [
      'number', // الرقم
      'subject', // الشأن
      'documentDate', // تاريخ التوزيع
      'fromDep', // الجهة
      'topic', // الموضوع
      'distribution', // موقف التوزيع
    ];

    for (String column in defaultColumns) {
      if (columnVisibility.containsKey(column)) {
        columnVisibility[column] = true;
      }
    }
  }

  Map<String, double> _calculateColumnWidths(double totalWidth) {
    final showDistribution = _shouldShowDistributionColumn;

    // Fixed widths
    const serialW = _serialColumnWidth;
    const downloadW = _downloadColumnWidth;

    double fixedTotal = downloadW;
    if (columnVisibility['number'] == true) {
      fixedTotal += serialW;
    }

    // Base widths ensuring all header titles and contents fit comfortably
    final Map<String, double> baseWidths = {
      'docInNo': 95.0, // "رقم الأرشيف"
      'documentDate': 98.0, // "التاريخ" + sort icon
      'lastModified': 116.0, // "تاريخ آخر تعديل" + sort icon
      'topic': 88.0, // "الموضوع"
      'fromDistDep': 98.0, // "الفرع المختص"
      'security': 82.0, // "السرية"
    };
    if (showDistribution) {
      baseWidths['distribution'] = 88.0; // "التوزيع"
    }

    double activeBaseTotal = 0.0;
    for (final entry in baseWidths.entries) {
      if (entry.key == 'distribution') {
        if (showDistribution) activeBaseTotal += entry.value;
      } else if (columnVisibility[entry.key] == true) {
        activeBaseTotal += entry.value;
      }
    }

    final hasSubject = columnVisibility['subject'] == true;
    final hasFromDep = columnVisibility['fromDep'] == true;

    final baseSubject = hasSubject ? 200.0 : 0.0;
    final baseFromDep = hasFromDep ? 140.0 : 0.0;

    final totalNeeded =
        fixedTotal + activeBaseTotal + baseSubject + baseFromDep;
    // Account for DataTable's horizontalMargin (4 on each side = 8)
    final availableWidth = totalWidth - 10.0;

    final Map<String, double> widths = {};
    widths['number'] = serialW;
    widths['download'] = downloadW;

    if (availableWidth >= totalNeeded) {
      final extra = availableWidth - totalNeeded;
      for (final entry in baseWidths.entries) {
        if (entry.key == 'distribution') {
          if (showDistribution) widths['distribution'] = entry.value;
        } else if (columnVisibility[entry.key] == true) {
          widths[entry.key] = entry.value;
        }
      }

      if (hasSubject && hasFromDep) {
        widths['subject'] = baseSubject + (extra * 0.65);
        widths['fromDep'] = baseFromDep + (extra * 0.35);
      } else if (hasSubject) {
        widths['subject'] = baseSubject + extra;
      } else if (hasFromDep) {
        widths['fromDep'] = baseFromDep + extra;
      }
    } else {
      final contentAvailable =
          (availableWidth - fixedTotal).clamp(100.0, double.infinity);
      final contentNeeded = activeBaseTotal + baseSubject + baseFromDep;
      final scale =
          contentNeeded > 0 ? (contentAvailable / contentNeeded) : 1.0;

      for (final entry in baseWidths.entries) {
        if (entry.key == 'distribution') {
          if (showDistribution) widths['distribution'] = entry.value * scale;
        } else if (columnVisibility[entry.key] == true) {
          widths[entry.key] = entry.value * scale;
        }
      }
      if (hasSubject) widths['subject'] = baseSubject * scale;
      if (hasFromDep) widths['fromDep'] = baseFromDep * scale;
    }

    return widths;
  }

  Widget _buildHeaderTitle(
    String title, {
    TextAlign textAlign = TextAlign.start,
    Alignment alignment = Alignment.centerRight,
  }) {
    return Align(
      alignment: alignment,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          title,
          textAlign: textAlign,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
      ),
    );
  }

  List<DataColumn> _buildColumns(double w) {
    final colWidths = _calculateColumnWidths(w);
    List<DataColumn> columns = [];

    if (columnVisibility['number'] == true) {
      columns.add(const DataColumn(
        label: SizedBox(
          width: _serialColumnWidth,
          child: Text(
            '#',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
        ),
      ));
    }

    final showDistribution = _shouldShowDistributionColumn;

    if (columnVisibility['subject'] == true) {
      columns.add(DataColumn(
        label: SizedBox(
          width: colWidths['subject'],
          child: _buildHeaderTitle('الشأن'),
        ),
      ));
    }

    if (columnVisibility['docInNo'] == true) {
      columns.add(DataColumn(
        label: SizedBox(
          width: colWidths['docInNo'],
          child: _buildHeaderTitle(
            'رقم الأرشيف',
            alignment: Alignment.center,
            textAlign: TextAlign.center,
          ),
        ),
      ));
    }

    if (columnVisibility['documentDate'] == true) {
      columns.add(DataColumn(
        label: GestureDetector(
          onTap: () => _toggleDocumentSort('documentDate'),
          child: SizedBox(
            width: colWidths['documentDate'],
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'التاريخ',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Obx(() {
                  final field = _isSecondary
                      ? _secondaryController!.sortField.value
                      : inboxController.sortField.value;
                  final order = _isSecondary
                      ? _secondaryController!.sortOrder.value
                      : inboxController.sortOrder.value;
                  final isCurrent = field == 'documentDate';
                  return Tooltip(
                    message: isCurrent
                        ? (order == 'asc'
                            ? 'ترتيب تصاعدي (أقدم لأحدث)'
                            : 'ترتيب تنازلي (أحدث لأقدم)')
                        : 'ترتيب حسب التاريخ',
                    child: Icon(
                      Icons.sort_rounded,
                      size: 18,
                      color: isCurrent ? Colors.blue : Colors.grey.shade400,
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
      ));
    }

    if (columnVisibility['lastModified'] == true) {
      columns.add(DataColumn(
        label: GestureDetector(
          onTap: () => _toggleDocumentSort('last_modified'),
          child: SizedBox(
            width: colWidths['lastModified'],
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      'تاريخ آخر تعديل',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Obx(() {
                  final field = _isSecondary
                      ? _secondaryController!.sortField.value
                      : inboxController.sortField.value;
                  final order = _isSecondary
                      ? _secondaryController!.sortOrder.value
                      : inboxController.sortOrder.value;
                  final isCurrent = field == 'last_modified';
                  return Tooltip(
                    message: isCurrent
                        ? (order == 'asc' ? 'ترتيب تصاعدي' : 'ترتيب تنازلي')
                        : 'ترتيب حسب تاريخ آخر تعديل',
                    child: Icon(
                      Icons.sort_rounded,
                      size: 18,
                      color: isCurrent ? Colors.blue : Colors.grey.shade400,
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
      ));
    }

    if (columnVisibility['fromDep'] == true) {
      columns.add(DataColumn(
        label: SizedBox(
          width: colWidths['fromDep'],
          child: _buildHeaderTitle('الجهة'),
        ),
      ));
    }

    if (columnVisibility['topic'] == true) {
      columns.add(DataColumn(
        label: SizedBox(
          width: colWidths['topic'],
          child: _buildHeaderTitle(
            'الموضوع',
            alignment: Alignment.center,
            textAlign: TextAlign.center,
          ),
        ),
      ));
    }

    if (showDistribution) {
      columns.add(DataColumn(
        label: SizedBox(
          width: colWidths['distribution'],
          child: _buildHeaderTitle(
            'التوزيع',
            alignment: Alignment.center,
            textAlign: TextAlign.center,
          ),
        ),
      ));
    }

    if (columnVisibility['fromDistDep'] == true) {
      columns.add(DataColumn(
        label: SizedBox(
          width: colWidths['fromDistDep'],
          child: _buildHeaderTitle('الفرع المختص'),
        ),
      ));
    }

    if (columnVisibility['security'] == true) {
      columns.add(DataColumn(
        label: SizedBox(
          width: colWidths['security'],
          child: _buildHeaderTitle(
            'السرية',
            alignment: Alignment.center,
            textAlign: TextAlign.center,
          ),
        ),
      ));
    }

    // عمود حالة التحميل — آخر عمود
    columns.add(const DataColumn(
      label: SizedBox(
        width: _downloadColumnWidth,
        child: Center(
          child: Icon(Icons.download_outlined, size: 18),
        ),
      ),
    ));

    return columns;
  }

  List<DataCell> _buildCells(
    Map<String, dynamic> rowData,
    DocumentModel row,
    int index,
    double w,
  ) {
    final colWidths = _calculateColumnWidths(w);
    List<DataCell> cells = [];

    if (columnVisibility['number'] == true) {
      cells.add(_openDocumentCell(
        row,
        SizedBox(
          width: _serialColumnWidth,
          child: GestureDetector(
            onLongPress: () {
              _showClearFileCacheConfirmationDialog(row);
            },
            child: Align(
              alignment: Alignment.center,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: () {
                      bool isOne(dynamic value) {
                        if (value == null) return false;
                        String strValue = value.toString();
                        return strValue == '1' || strValue == '1.0';
                      }

                      if (documentDetailsController.managerLevel.value == '2' &&
                          isOne(rowData['fromManager'])) {
                        return Colors.red;
                      }
                      if (documentDetailsController.managerLevel.value == '1' &&
                          isOne(rowData['fromDeputy'])) {
                        return Colors.green;
                      }
                      return Colors.transparent;
                    }(),
                    width: 1.5,
                  ),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  (_currentPage * _rowsPerPage + index + 1).toString(),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? Colors.white
                        : Colors.black,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        ),
      ));
    }

    final showDistribution = _shouldShowDistributionColumn;

    if (columnVisibility['subject'] == true) {
      cells.add(_openDocumentCell(
        row,
        _buildEllipsisTooltipText(
          rowData['name']?.toString(),
          width: colWidths['subject'],
          maxLines: 2,
        ),
      ));
    }

    if (columnVisibility['docInNo'] == true) {
      cells.add(_openDocumentCell(
        row,
        _buildEllipsisTooltipText(
          rowData['docInNo']?.toString(),
          width: colWidths['docInNo'],
          textAlign: TextAlign.center,
        ),
      ));
    }

    if (columnVisibility['documentDate'] == true) {
      cells.add(_openDocumentCell(
        row,
        _buildEllipsisTooltipText(
          rowData['date']?.toString(),
          width: colWidths['documentDate'],
          textAlign: TextAlign.center,
        ),
      ));
    }

    if (columnVisibility['lastModified'] == true) {
      final lastModified = rowData['lastModified'] != null &&
              rowData['lastModified'].toString().isNotEmpty
          ? rowData['lastModified']
              .toString()
              .split(' ')
              .first
              .replaceAll('-', '/')
          : '-';
      cells.add(_openDocumentCell(
        row,
        _buildEllipsisTooltipText(
          lastModified,
          width: colWidths['lastModified'],
          textAlign: TextAlign.center,
        ),
      ));
    }

    if (columnVisibility['fromDep'] == true) {
      cells.add(_openDocumentCell(
        row,
        _buildEllipsisTooltipText(
          rowData['fromDep']?.toString(),
          width: colWidths['fromDep'],
        ),
      ));
    }

    if (columnVisibility['topic'] == true) {
      cells.add(_openDocumentCell(
        row,
        SizedBox(
          width: colWidths['topic'],
          child: DataCellSubjectWared(row: row),
        ),
      ));
    }

    if (showDistribution) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      cells.add(_openDocumentCell(
        row,
        SizedBox(
          width: colWidths['distribution'],
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              row.isDistributed == 1
                  ? Icon(
                      Icons.account_tree,
                      color: isDark
                          ? AppColor.secondaryColor
                          : AppColor.primaryColor,
                    )
                  : Icon(
                      Icons.account_tree_outlined,
                      color: isDark ? Colors.redAccent : Colors.red,
                    ),
              if (rowData['exportedDate'] != null) ...[
                const SizedBox(width: 4),
                Transform.rotate(
                  angle: -90,
                  child: const Icon(Icons.arrow_outward_outlined,
                      color: Colors.green, size: 18),
                ),
              ],
            ],
          ),
        ),
      ));
    }

    if (columnVisibility['fromDistDep'] == true) {
      cells.add(_openDocumentCell(
        row,
        _buildEllipsisTooltipText(
          rowData['fromDistDep']?.toString(),
          width: colWidths['fromDistDep'],
        ),
      ));
    }

    if (columnVisibility['security'] == true) {
      cells.add(_openDocumentCell(
        row,
        _buildEllipsisTooltipText(
          rowData['security']?.toString(),
          width: colWidths['security'],
          textAlign: TextAlign.center,
        ),
      ));
    }

    // خلية حالة التحميل — آخر عمود
    cells.add(DataCell(
      SizedBox(
        width: _downloadColumnWidth,
        child: Center(
          child: DocumentDownloadStatusIcon(
            kind: _downloadKind,
            documentId: row.documentId,
          ),
        ),
      ),
    ));

    // عمود الحذف/التحديد مُعطَّل
    // if (columnVisibility['selection'] == true) { ... }

    return cells;
  }

  DataCell _openDocumentCell(DocumentModel row, Widget child) {
    return DataCell(
      child,
      onTap: () => _openDocument(row),
    );
  }

  int get _totalPages => (_filteredData.length / _rowsPerPage).ceil();

  void _resetAmanahScope() {
    selectedOption = FilterOption.option1;
    if (_isArchive || _isDirectionBranch) {
      if (_secondaryController?.amanahOnly.value == true) {
        _secondaryController?.setAmanahOnly(false);
      }
    } else if (!_isSecondary) {
      if (inboxController.amanahOnly.value == true) {
        inboxController.setAmanahOnly(false);
      }
    }
  }

  void _saveCurrentFilterState() {
    inboxController.isDistributedFilter.value =
        selectedOption == FilterOption.option2
            ? 'تم التوزيع'
            : selectedOption == FilterOption.option3
                ? 'لم يتم التوزيع'
                : 'الكل';
    inboxController.selectedPeriod.value = selectedPeriod;
  }

  void _restoreFilterState() {
    selectedOption = inboxController.isDistributedFilter.value == 'تم التوزيع'
        ? FilterOption.option2
        : inboxController.isDistributedFilter.value == 'لم يتم التوزيع'
            ? FilterOption.option3
            : FilterOption.option1;
    selectedPeriod = inboxController.selectedPeriod.value;
  }

  Future<void> _showDeleteConfirmationDialog(DocumentModel document) async {
    final result = await Get.dialog<bool>(
      Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor:
              Get.isDarkMode ? const Color(0xFF1E3A4A) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 32),
              SizedBox(width: 12),
              Text(
                'تأكيد الحذف',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: Get.width * 0.4,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'هل أنت متأكد من حذف هذه المكاتبة؟',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.grey[100],
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.grey[300]!),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.numbers,
                            color: AppColor.primaryColor,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'رقم الارشيف:',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              document.docInNo ?? '-',
                              style: const TextStyle(fontSize: 14),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.date_range,
                            color: AppColor.primaryColor,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'التاريخ:',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              document.documentDate,
                              style: const TextStyle(fontSize: 14),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.description,
                            color: AppColor.primaryColor,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          const Text(
                            'الشأن:',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              document.documentTitle,
                              style: const TextStyle(fontSize: 14),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red[50],
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red[200]!),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline, color: Colors.red, size: 20),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'سيتم حذف جميع الملفات والتوزيعات المرتبطة بهذه المكاتبة ولن يمكن استرجاعها',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.red,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Get.back(result: false),
              style: TextButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
              child: const Text(
                'إلغاء',
                style: TextStyle(fontSize: 16),
              ),
            ),
            ElevatedButton(
              onPressed: () => Get.back(result: true),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text(
                'حذف',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );

    if (result == true) {
      // Show loading indicator
      Get.dialog(
        const Center(
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(20.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('جاري الحذف...'),
                ],
              ),
            ),
          ),
        ),
        barrierDismissible: false,
      );

      final success = await inboxController.deleteDocument(document.documentId);

      // Close loading dialog
      Get.back();

      if (success) {
        Get.snackbar(
          'تم الحذف',
          'تم حذف المكاتبة بنجاح',
          backgroundColor: Colors.green,
          colorText: Colors.white,
          snackPosition: SnackPosition.BOTTOM,
          duration: const Duration(seconds: 2),
          margin: const EdgeInsets.all(16),
        );

        // Refresh badge counts
        try {
          await mainPageController.refreshBadgeCounts();
        } catch (e) {
          print('Failed to refresh badge counts: $e');
        }
      } else {
        Get.snackbar(
          'خطأ',
          'فشل حذف المكاتبة، يرجى المحاولة مرة أخرى',
          backgroundColor: Colors.red,
          colorText: Colors.white,
          snackPosition: SnackPosition.BOTTOM,
          duration: const Duration(seconds: 3),
          margin: const EdgeInsets.all(16),
        );
      }
    }
  }

  Future<void> _showDeleteSelectedConfirmationDialog() async {
    final selectedDocs = _getSelectedDocuments();
    final totalSelected = selectedDocs.length;
    if (totalSelected == 0) return;

    final result = await Get.dialog<bool>(
      Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor:
              Get.isDarkMode ? const Color(0xFF1E3A4A) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 32),
              SizedBox(width: 12),
              Text(
                'تأكيد الحذف',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: Get.width * 0.4,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'هل أنت متأكد من حذف ${totalSelected == 1 ? "هذه المكاتبة" : "المكاتبات المحددة"}؟',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.red[50],
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red[200]!),
                  ),
                  child: Text(
                    'عدد المكاتبات المحددة: $totalSelected\nسيتم حذف جميع الملفات والتوزيعات المرتبطة ولن يمكن استرجاعها.',
                    style: const TextStyle(
                      fontSize: 13,
                      color: Colors.red,
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Get.back(result: false),
              style: TextButton.styleFrom(
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              ),
              child: const Text(
                'إلغاء',
                style: TextStyle(fontSize: 16),
              ),
            ),
            ElevatedButton(
              onPressed: () => Get.back(result: true),
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
              child: const Text(
                'حذف',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
    );

    if (result == true) {
      Get.dialog(
        const Center(
          child: Card(
            child: Padding(
              padding: EdgeInsets.all(20.0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircularProgressIndicator(),
                  SizedBox(height: 16),
                  Text('جاري الحذف...'),
                ],
              ),
            ),
          ),
        ),
        barrierDismissible: false,
      );

      final documentIds =
          selectedDocs.map((document) => document.documentId).toList();
      final success = await inboxController.deleteDocuments(documentIds);

      Get.back();

      if (success) {
        _clearSelection();
        try {
          await mainPageController.refreshBadgeCounts();
        } catch (e) {
          print('Failed to refresh badge counts: $e');
        }
        Get.snackbar(
          'تم الحذف',
          'تم حذف المكاتبات المحددة بنجاح',
          backgroundColor: Colors.green,
          colorText: Colors.white,
          snackPosition: SnackPosition.BOTTOM,
          duration: const Duration(seconds: 2),
          margin: const EdgeInsets.all(16),
        );
      } else {
        Get.snackbar(
          'خطأ',
          'فشل حذف المكاتبات المحددة، يرجى المحاولة مرة أخرى',
          backgroundColor: Colors.red,
          colorText: Colors.white,
          snackPosition: SnackPosition.BOTTOM,
          duration: const Duration(seconds: 3),
          margin: const EdgeInsets.all(16),
        );
      }
    }
  }

  WaredInboxSource get _detailsSource {
    if (widget.source == WaredInboxSource.noBriefing &&
        (_secondaryController as InboxControllerWaredNoBriefing)
            .amanaInbox
            .value) {
      return WaredInboxSource.noBriefingAmana;
    }
    return widget.source;
  }

  @override
  void initState() {
    super.initState();
    if (widget.source == WaredInboxSource.noBriefing) {
      (_secondaryController as InboxControllerWaredNoBriefing)
          .amanaInbox
          .value = false;
    }
    _resetAmanahScope();
    if (_isSecondary) {
      _secondaryController!.ensureDefaultDatePeriod();
      selectedPeriod = _secondaryController!.selectedPeriod.value;
    } else {
      inboxController.ensureDefaultDatePeriod();
      if (!_isOnline) {
        if (inboxController.isDistributedFilter.value.isEmpty ||
            inboxController.isDistributedFilter.value == 'الكل') {
          inboxController.isDistributedFilter.value = 'لم يتم التوزيع';
        }
      }
      _restoreFilterState();
      // بعد الاستعادة: نطاق الأمانة يبدأ دائمًا على كل المكاتبات
      _resetAmanahScope();
      selectedPeriod = inboxController.selectedPeriod.value;
    }
    // Load column preferences
    _loadColumnPreferences();
    final documentsStream = _isSecondary
        ? _secondaryController!.documents
        : inboxController.documents;
    _docListener = documentsStream.listen((documents) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() {
          _data.clear();
          _data.addAll(documents.map((doc) => {
                "id": doc.id,
                "documentId": doc.documentId,
                "document": doc,
                "doc_no": doc.documentNumber,
                "name": doc.documentTitle,
                "date": doc.documentDate,
                "lastModified": doc.lastModified,
                "fromDep": doc.fromDep,
                "security": doc.security,
                "exportedDate": doc.exportedDate,
                "fromManager": doc.fromManager,
                "fromDeputy": doc.fromDeputy,
                "fromDistDep": doc.fromDistDep,
                "docInNo": doc.docInNo,
              }));
          _filteredData.clear();
          _filteredData.addAll(_data);
          _currentPage = 0;
          _selected.clear();
          _selected
              .addAll(List<bool>.generate(_filteredData.length, (_) => false));
          _isAllSelected = false;
        });
      });
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await documentDetailsController.getManagerLevel();
      if (_isSecondary) {
        await _secondaryController!.loadDocuments();
      } else {
        await inboxController.loadDocuments();
      }
      if (mounted) {
        tourService.showTour(context, force: false, isSader: false);
      }
    });
    _modeWorker = ever(Get.find<ConnectionService>().currentMode, (_) {
      if (mounted) {
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _modeWorker.dispose();
    _searchController.dispose();
    _docListener.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final subtleSurface =
        isDark ? const Color(0xFF243B4D) : const Color(0xffECEFF5);
    final dialogSurface = isDark ? const Color(0xFF1E3A4A) : Colors.white;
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
              key: tourService.toolbarKey,
              child: InboxToolbarBar(
                search: KeyedSubtree(
                  key: tourService.searchKey,
                  child: SearchBarInboxWared(
                    searchController: _searchController,
                    onChanged: _searchDocuments,
                  ),
                ),
                afterSearch: KeyedSubtree(
                  key: tourService.columnSettingsKey,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.all(8),
                      minimumSize: Size(barH, barH),
                      maximumSize: Size(barH, barH),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      backgroundColor: subtleSurface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    child: Icon(
                      Icons.filter_list,
                      color: isDark ? Colors.white : AppColor.primaryColor,
                      size: barIcon,
                    ),
                    onPressed: () async {
                      final result = await Get.dialog<Map<String, bool>>(
                        Dialog(
                          backgroundColor: dialogSurface,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              maxWidth: Get.width * 0.45,
                              maxHeight: Get.height * 0.75,
                            ),
                            child: ColumnSettingsDialog(
                              currentColumnVisibility: columnVisibility,
                              maxColumns: _maxVisibleColumns,
                            ),
                          ),
                        ),
                        barrierDismissible: false,
                      );
                      if (result != null) {
                        setState(() {
                          columnVisibility = result;
                          _sanitizeColumnVisibilityInPlace();
                        });
                        await _saveColumnPreferences();
                      }
                    },
                  ),
                ),
                actions: [
                  KeyedSubtree(
                    key: tourService.filterActionsKey,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!_isSecondary)
                          Obx(() {
                            final isOnline = Get.find<ConnectionService>()
                                    .currentMode
                                    .value ==
                                AppMode.online;
                            final amanahOn = inboxController.amanahOnly.value;
                            final dist =
                                inboxController.isDistributedFilter.value;
                            final groupValue = amanahOn
                                ? FilterOption.amanah
                                : FilterOption.option1;

                            void setDistribution(String val) {
                              inboxController
                                  .filterDocumentsByDistribution(val);
                            }

                            void setAmanah(bool val) {
                              inboxController.setAmanahOnly(val);
                            }

                            final waredFilterItems = [
                              InboxFilterItem<String>(
                                value: 'لم يتم التوزيع',
                                label: 'الوارد',
                                icon: Icons.move_to_inbox_rounded,
                                iconColor: isDark
                                    ? Colors.lightBlueAccent
                                    : const Color(0xFF0284C7),
                              ),
                              InboxFilterItem<String>(
                                value: 'تم التوزيع',
                                label: 'ما تم توزيعه',
                                icon: Icons.outbox_rounded,
                                iconColor: isDark
                                    ? Colors.lightGreenAccent
                                    : const Color(0xFF16A34A),
                              ),
                              InboxFilterItem<String>(
                                value: 'الكل',
                                label: 'الكل',
                                icon: Icons.list_alt_rounded,
                                iconColor: isDark
                                    ? Colors.grey.shade300
                                    : Colors.blueGrey,
                              ),
                            ];

                            return Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (isOnline)
                                  FilterSwitchOption(
                                    label: 'كل المكاتبات',
                                    value: FilterOption.option1,
                                    groupValue: groupValue,
                                    onChanged: (_) {
                                      setState(() {
                                        selectedOption = FilterOption.option1;
                                      });
                                      setDistribution('الكل');
                                    },
                                  )
                                else
                                  InboxFilterDropdown<String>(
                                    value: dist,
                                    items: waredFilterItems,
                                    tooltip: 'تصفية حسب موقف التوزيع',
                                    onChanged: (val) {
                                      if (val != null) {
                                        setState(() {
                                          selectedOption = val == 'تم التوزيع'
                                              ? FilterOption.option2
                                              : val == 'لم يتم التوزيع'
                                                  ? FilterOption.option3
                                                  : FilterOption.option1;
                                        });
                                        setDistribution(val);
                                      }
                                    },
                                  ),
                                const SizedBox(width: 6),
                                FilterSwitchOption(
                                  label: 'الأمانة',
                                  value: FilterOption.amanah,
                                  groupValue: groupValue,
                                  onChanged: (_) {
                                    if (amanahOn) {
                                      if (!isOnline) {
                                        setDistribution('لم يتم التوزيع');
                                      } else {
                                        setAmanah(false);
                                        setDistribution('الكل');
                                      }
                                    } else {
                                      setState(() {
                                        selectedOption = FilterOption.amanah;
                                      });
                                      setAmanah(true);
                                    }
                                  },
                                ),
                                const SizedBox(width: 6),
                              ],
                            );
                          }),
                        if (_isDirectionBranch)
                          Obx(() {
                            final dirCtrl = _secondaryController
                                as InboxControllerWaredDirectionBranch;
                            final currentFilter =
                                dirCtrl.isDistributedFilter.value;
                            final groupValue = currentFilter ==
                                    InboxControllerWaredDirectionBranch
                                        .filterDistributed
                                ? FilterOption.option2
                                : currentFilter ==
                                        InboxControllerWaredDirectionBranch
                                            .filterAll
                                    ? FilterOption.option1
                                    : FilterOption.option3;

                            return Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                FilterSwitchOption(
                                  label: InboxControllerWaredDirectionBranch
                                      .filterNewWared,
                                  value: FilterOption.option3,
                                  groupValue: groupValue,
                                  onChanged: (_) {
                                    setState(() {
                                      selectedOption = FilterOption.option3;
                                    });
                                    dirCtrl.filterDocumentsByDistribution(
                                      InboxControllerWaredDirectionBranch
                                          .filterNewWared,
                                    );
                                  },
                                ),
                                const SizedBox(width: 6),
                                FilterSwitchOption(
                                  label: InboxControllerWaredDirectionBranch
                                      .filterDistributed,
                                  value: FilterOption.option2,
                                  groupValue: groupValue,
                                  onChanged: (_) {
                                    setState(() {
                                      selectedOption = FilterOption.option2;
                                    });
                                    dirCtrl.filterDocumentsByDistribution(
                                      InboxControllerWaredDirectionBranch
                                          .filterDistributed,
                                    );
                                  },
                                ),
                                const SizedBox(width: 6),
                                FilterSwitchOption(
                                  label: InboxControllerWaredDirectionBranch
                                      .filterAll,
                                  value: FilterOption.option1,
                                  groupValue: groupValue,
                                  onChanged: (_) {
                                    setState(() {
                                      selectedOption = FilterOption.option1;
                                    });
                                    dirCtrl.filterDocumentsByDistribution(
                                      InboxControllerWaredDirectionBranch
                                          .filterAll,
                                    );
                                  },
                                ),
                                const SizedBox(width: 6),
                              ],
                            );
                          }),
                        if (_isArchive)
                          Obx(() {
                            final scopeValue =
                                _secondaryController!.amanahOnly.value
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
                                    _secondaryController!.setAmanahOnly(false);
                                  },
                                ),
                                const SizedBox(width: 6),
                                FilterSwitchOption(
                                  label: 'الأمانة',
                                  value: FilterOption.amanah,
                                  groupValue: scopeValue,
                                  onChanged: (_) {
                                    _secondaryController!.setAmanahOnly(true);
                                  },
                                ),
                                const SizedBox(width: 6),
                              ],
                            );
                          }),
                        if (widget.source == WaredInboxSource.noBriefing &&
                            mainPageController.canSeeWaredNoBriefingAmana)
                          Obx(() {
                            final noBriefing = _secondaryController
                                as InboxControllerWaredNoBriefing;
                            final scopeValue = noBriefing.amanaInbox.value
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
                                    noBriefing.setAmanaInbox(false);
                                  },
                                ),
                                const SizedBox(width: 6),
                                FilterSwitchOption(
                                  label: 'أمانة بدون إحاطة',
                                  value: FilterOption.amanah,
                                  groupValue: scopeValue,
                                  onChanged: (_) {
                                    noBriefing.setAmanaInbox(true);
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
                  key: tourService.dateFilterKey,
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
                          final period = _isSecondary
                              ? _secondaryController!.selectedPeriod.value
                              : inboxController.selectedPeriod.value;
                          return Text(
                            period == null
                                ? 'تحديد فترة'
                                : '${formatDateOnly(period.start)} - ${formatDateOnly(period.end)}',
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
                          color: isDark ? Colors.white : AppColor.primaryColor,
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
                        if (_isSecondary) {
                          await _secondaryController!
                              .filterDocumentsByDate(picked);
                        } else {
                          await inboxController.filterDocumentsByDate(picked);
                        }
                      }
                    },
                  ),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (!_isSecondary || _isDirectionBranch)
                      Obx(() {
                        final isOnline =
                            Get.find<ConnectionService>().currentMode.value ==
                                AppMode.online;
                        if (!isOnline) return const SizedBox.shrink();
                        final isBusy = _isDirectionBranch
                            ? _secondaryController!.isRefreshing.value
                            : inboxController.isRefreshing.value;
                        return KeyedSubtree(
                          key: _isDirectionBranch
                              ? null
                              : tourService.refreshKey,
                          child: InboxRefreshButton(
                            isBusy: isBusy,
                            onPressed: () {
                              if (_isDirectionBranch) {
                                _secondaryController!.refreshFromServer();
                              } else {
                                inboxController.refreshFromServer();
                              }
                            },
                          ),
                        );
                      }),
                    const SizedBox(width: 6),
                    KeyedSubtree(
                      key: tourService.helpButtonKey,
                      child: InboxTourButton(
                        showLabel: false,
                        onPressed: () {
                          tourService.showTour(context,
                              force: true, isSader: false);
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: KeyedSubtree(
                key: tourService.tableKey,
                child: RefreshIndicator(
                  color: AppColor.primaryColor,
                  backgroundColor:
                      isDark ? const Color(0xFF1E3A4A) : Colors.white,
                  onRefresh: () async {
                    if (!_isSecondary) {
                      await inboxController.refreshFromServer();
                    } else {
                      await _secondaryController?.refreshFromServer();
                    }
                  },
                  child: Obx(() {
                    final _ = Get.find<ConnectionService>().currentMode.value;
                    final bootstrapping =
                        Get.isRegistered<DocumentSyncOrchestrator>() &&
                            Get.find<DocumentSyncOrchestrator>()
                                .isInitialLoginSync
                                .value;
                    final isLoading = bootstrapping ||
                        (_isSecondary
                            ? _secondaryController!.isLoading.value
                            : inboxController.isLoading.value);
                    final isEmpty = _activeDocumentsList.isEmpty;

                    if (isLoading) {
                      return const DocumentTableShimmer(isSader: false);
                    } else if (isEmpty) {
                      return LayoutBuilder(
                        builder: (context, constraints) =>
                            SingleChildScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          child: Container(
                            constraints: BoxConstraints(
                                minHeight: constraints.maxHeight),
                            alignment: Alignment.center,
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
                                      sortAscending: false,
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
                                      dataTextStyle:
                                          TextStyle(color: primaryText),
                                      columns: _buildColumns(w),
                                      rows: List<DataRow>.generate(
                                        _paginatedData.length,
                                        (index) {
                                          // Get the paginated data item instead of directly using inboxController.documents
                                          final rowData = _paginatedData[index];
                                          final DocumentModel row =
                                              rowData["document"]
                                                  as DocumentModel;

                                          return DataRow(
                                            cells: _buildCells(
                                                rowData, row, index, w),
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
                  }),
                ),
              ),
            ),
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
                            : (isDark ? const Color(0xFF1E3A4A) : Colors.white),
                        border: Border.all(
                          color: Colors.grey,
                          width: 1.5,
                        ),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Icon(
                        Icons.chevron_left,
                        color: _currentPage == 0 ? Colors.grey : primaryText,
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
                            : (isDark ? const Color(0xFF1E3A4A) : Colors.white),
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
                            color:
                                isDark ? Colors.white38 : Colors.grey.shade400,
                            width: 1.5,
                          ),
                        ),
                        child: Text(
                          "${_filteredData.length}",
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
                            color:
                                isDark ? Colors.white38 : Colors.grey.shade400,
                            width: 1.5,
                          ),
                        ),
                        child: AnchoredIntDropdown(
                          value: _rowsPerPage,
                          items: const [10, 15, 20, 30, 50],
                          textColor: primaryText,
                          menuColor:
                              isDark ? const Color(0xFF1E3A4A) : Colors.white,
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
            )
          ],
        ),
      ),
    );
  }

  void _toggleSelectAll(bool selectAll) {
    setState(() {
      for (var i = 0; i < _selected.length; i++) {
        _selected[i] = selectAll;
      }
      _isAllSelected = selectAll;
    });
  }

  void _toggleRowSelection(int index, bool? value) {
    if (index < 0 || index >= _selected.length) return;
    setState(() {
      _selected[index] = value ?? false;
      _isAllSelected = _selected.isNotEmpty &&
          _selected.every((selected) => selected == true);
    });
  }

  void _openDocument(DocumentModel document) {
    documentDetailsController.documents.value = _activeDocumentsList.toList();
    Get.to(() => DocumentDetailsPageWared(
          document: document,
          documentList: _activeDocumentsList.toList(),
          source: _detailsSource,
        ))?.then((_) {
      if (_isSecondary) {
        _secondaryController!.loadDocuments();
      } else {
        inboxController.applyAllFilters();
      }
    });
  }

  /// ضغط مطوّل على رقم المسلسل — إعادة تحميل الملف من السيرفر (أونلاين فقط).
  Future<void> _showClearFileCacheConfirmationDialog(
      DocumentModel document) async {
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
            backgroundColor: isDark ? const Color(0xFF1E3A4A) : Colors.white,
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

    final stillOnline = Get.isRegistered<ConnectionService>() &&
        Get.find<ConnectionService>().currentMode.value == AppMode.online;
    if (!stillOnline) {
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
      final kind = _downloadKind;
      final cleared = await DocumentFileService.instance.clearDocumentFileCache(
        docId: document.documentId,
        filesTable: kind.filesTable,
        storagePrefKey: kind.storagePrefKey,
      );

      if (Get.isRegistered<DocumentDownloadQueue>()) {
        Get.find<DocumentDownloadQueue>()
            .markCacheCleared(kind, document.documentId);
      }

      var redownloaded = false;
      if (cleared && Get.isRegistered<DocumentDownloadQueue>()) {
        redownloaded = await Get.find<DocumentDownloadQueue>().downloadNow(
          kind,
          document.documentId,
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
    } catch (_) {
      if (mounted) Navigator.of(context, rootNavigator: true).pop();
      showStatusSnackbar(
        'خطأ',
        'فشل إعادة تحميل الملف من السيرفر',
        isSuccess: false,
      );
    }
  }

  List<DocumentModel> _getSelectedDocuments() {
    final selectedDocs = <DocumentModel>[];
    final length = _filteredData.length;
    for (int i = 0; i < _selected.length && i < length; i++) {
      if (_selected[i]) {
        final document = _filteredData[i]["document"];
        if (document is DocumentModel) {
          selectedDocs.add(document);
        }
      }
    }
    return selectedDocs;
  }

  void _clearSelection() {
    setState(() {
      for (int i = 0; i < _selected.length; i++) {
        _selected[i] = false;
      }
      _isAllSelected = false;
    });
  }
}
