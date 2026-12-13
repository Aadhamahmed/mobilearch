import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/import_export_controller_sader.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/model/exported_logs_model.dart';
import 'package:newmsdcarcheive/view/widgets/office/export_dialog_sader.dart';
import 'package:newmsdcarcheive/view/widgets/office/search_field_widget.dart';
import 'package:newmsdcarcheive/view/widgets/office/action_button_widget.dart';
import 'package:newmsdcarcheive/view/widgets/office/pagination_widget.dart';
import 'package:newmsdcarcheive/view/widgets/office/exported_logs_data_table.dart';

class ExportLogsPageSader extends StatefulWidget {
  const ExportLogsPageSader({super.key});

  @override
  State<ExportLogsPageSader> createState() => _ExportLogsPageSaderState();
}

class _ExportLogsPageSaderState extends State<ExportLogsPageSader> {
  final ImportExportControllerSader importExportController =
      Get.find<ImportExportControllerSader>();

  int _currentPage = 0;
  int _rowsPerPage = 8;
  final TextEditingController _searchController = TextEditingController();

  List<ExportedLogsModel> get _filteredLogs {
    final query = _searchController.text.toLowerCase();
    if (query.isEmpty) {
      return importExportController.exportedLogs;
    }
    return importExportController.exportedLogs.where((log) {
      return log.exportDate.toLowerCase().contains(query) ||
          log.exportedDataCount.toString().toLowerCase().contains(query);
    }).toList();
  }

  List<ExportedLogsModel> get _paginatedLogs {
    final start = _currentPage * _rowsPerPage;
    return _filteredLogs.skip(start).take(_rowsPerPage).toList();
  }

  void _onSelectionChanged(int index, bool selected) {}

  void _onSearchSubmitted() {
    setState(() {
      _currentPage = 0; // Reset to first page when searching
    });
  }

  void _showExportDialog() async {
    await showDialog(
      context: context,
      builder: (BuildContext context) {
        return ExportDialogSader(controller: importExportController);
      },
    ).then((_) async {
      // Refresh data after dialog closes
      await importExportController.loadImportedAndExportedData();
      setState(() {});
    });
  }

  @override
  void initState() {
    super.initState();
    importExportController.loadImportedAndExportedData();
    _searchController.addListener(() {
      setState(() {});
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(24.0),
            child: Row(
              mainAxisAlignment: importExportController.exportedLogs.isNotEmpty
                  ? MainAxisAlignment.spaceBetween
                  : MainAxisAlignment.end,
              children: [
                if(importExportController.exportedLogs.isNotEmpty)
                SearchFieldWidget(
                  controller: _searchController,
                  onSubmitted: _onSearchSubmitted,
                  hintText: 'ابحث...',
                ),
                ActionButtonWidget(
                  onPressed: _showExportDialog,
                  text: "تصدير المكاتبات الصادرة",
                  icon: Icons.upload,
                  backgroundColor: AppColor.primaryColor,
                  textColor: Colors.white,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Expanded(
            child: Obx(() {
              if (importExportController.isLoading.value) {
                return const Center(child: CircularProgressIndicator());
              } else if (importExportController.exportedLogs.isEmpty) {
                return Opacity(
                    opacity: 0.5,
                    child: Image.asset(
                      "assets/icons/empty_attachment.png",
                      width: Get.width ,
                      height: Get.width * 0.5,
                    ));
              } else {
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24.0),
                  child: ExportedLogsDataTable(
                    logs: _paginatedLogs,
                    currentPage: _currentPage,
                    rowsPerPage: _rowsPerPage,
                    selected: const [], // Remove selection functionality
                    onSelectionChanged: _onSelectionChanged,
                  ),
                );
              }
            }),
          ),
          PaginationWidget(
            currentPage: _currentPage,
            rowsPerPage: _rowsPerPage,
            totalItems: _filteredLogs.length,
            onRowsPerPageChanged: (value) {
              setState(() {
                _rowsPerPage = value;
                _currentPage = 0;
              });
            },
            onPreviousPage: _currentPage > 0
                ? () {
                    setState(() {
                      _currentPage--;
                    });
                  }
                : null,
            onNextPage: (_currentPage + 1) * _rowsPerPage < _filteredLogs.length
                ? () {
                    setState(() {
                      _currentPage++;
                    });
                  }
                : null,
          ),
        ],
      ),
    );
  }
}
