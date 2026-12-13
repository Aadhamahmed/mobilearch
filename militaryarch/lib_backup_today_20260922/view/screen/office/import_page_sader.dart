import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/import_export_controller_sader.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/model/imported_logs_model.dart';

class ImportLogsPageSader extends StatefulWidget {
  const ImportLogsPageSader({super.key});

  @override
  State<ImportLogsPageSader> createState() => _ImportLogsPageSaderState();
}

class _ImportLogsPageSaderState extends State<ImportLogsPageSader> {
  final ImportExportControllerSader importExportController =
      Get.find<ImportExportControllerSader>();

  int _currentPage = 0;
  int _rowsPerPage = 8;
  final TextEditingController _searchController = TextEditingController();

  List<ImportedLogsModel> get _filteredLogs {
    final query = _searchController.text.toLowerCase();
    if (query.isEmpty) {
      return importExportController.importedLogs;
    }
    return importExportController.importedLogs.where((log) {
      return log.importDate.toLowerCase().contains(query) ||
          log.importedFrom.toLowerCase().contains(query) ||
          log.importedTo.toLowerCase().contains(query);
    }).toList();
  }

  List<ImportedLogsModel> get _paginatedLogs {
    final start = _currentPage * _rowsPerPage;
    return _filteredLogs.skip(start).take(_rowsPerPage).toList();
  }

  final List<bool> _selected = [];
  void _updateSelectedList() {
    final newSize = _paginatedLogs.length;
    if (_selected.length != newSize) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        setState(() {
          _selected
            ..clear()
            ..addAll(List<bool>.generate(newSize, (index) => false));
        });
      });
    }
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
              mainAxisAlignment: importExportController.importedLogs.isNotEmpty
                  ? MainAxisAlignment.spaceBetween
                  : MainAxisAlignment.end,
              children: [
                if (importExportController.importedLogs.isNotEmpty)
                  SizedBox(
                    width: Get.width * 0.25,
                    child: TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'ابحث...',
                        prefixIcon: const Icon(Icons.search),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: BorderSide.none,
                        ),
                        filled: true,
                        fillColor: Colors.grey[200],
                        contentPadding: const EdgeInsets.symmetric(vertical: 0),
                      ),
                      onSubmitted: (value) {
                        setState(() {});
                      },
                    ),
                  ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColor.primaryColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: () async {
                    var lastImportedDate = importExportController
                            .importedLogs.isNotEmpty
                        ? _formatImportTime(
                            importExportController.importedLogs.last.importDate)
                        : "لم يتم الاستيراد من قبل";

                    showDialog(
                      barrierDismissible: false,
                      context: context,
                      builder: (BuildContext context) {
                        return AlertDialog(
                          backgroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                          title: Stack(
                            children: [
                              const Center(
                                child: Text("استيراد المكاتبات",
                                    textAlign: TextAlign.center,
                                    style:
                                        TextStyle(fontWeight: FontWeight.bold)),
                              ),
                              Positioned(
                                left: -10,
                                top: -10,
                                child: IconButton(
                                  onPressed: () {
                                    Navigator.pop(context);
                                  },
                                  icon: const Icon(Icons.close_rounded,
                                      color: Colors.red, size: 30),
                                ),
                              )
                            ],
                          ),
                          content: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            width: Get.width * 0.5,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 28),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text("تاريخ اخر استيراد:",
                                        style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 16)),
                                    const SizedBox(height: 4),
                                    Text(lastImportedDate,
                                        style: const TextStyle(
                                            color: Colors.black, fontSize: 16)),
                                  ],
                                ),
                                const SizedBox(height: 40),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceEvenly,
                                  children: [
                                    Obx(() => importExportController
                                            .isLoading.value
                                        ? const SizedBox()
                                        : ElevatedButton(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor:
                                                  AppColor.primaryColor,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(8),
                                              ),
                                            ),
                                            onPressed: importExportController
                                                    .isLoading.value
                                                ? null
                                                : () async {
                                                    await importExportController
                                                        .pickAndExtractZipFile();
                                                    if (importExportController
                                                        .isSuccess.value) {
                                                      Navigator.pop(context);
                                                      // Show success state for 3 seconds before closing
                                                      await Future.microtask(
                                                          () => Future.delayed(
                                                                  const Duration(
                                                                      seconds:
                                                                          2),
                                                                  () {
                                                                importExportController
                                                                        .isLoading
                                                                        .value =
                                                                    false;
                                                              }));
                                                      setState(() {});
                                                      // Reload data to update the table
                                                      importExportController
                                                          .loadImportedAndExportedData();
                                                    } else {
                                                      setState(() {});
                                                    }
                                                  },
                                            child: importExportController
                                                    .isLoading.value
                                                ? const SizedBox(
                                                    width: 40,
                                                    height: 40,
                                                    child:
                                                        CircularProgressIndicator(
                                                      color: Colors.white,
                                                      strokeWidth: 2,
                                                    ),
                                                  )
                                                : const Row(
                                                    children: [
                                                      Icon(Icons.download,
                                                          size: 20,
                                                          color: Colors.white),
                                                      SizedBox(width: 8),
                                                      Text("استيراد الملف",
                                                          style: TextStyle(
                                                              color: Colors
                                                                  .white)),
                                                    ],
                                                  ),
                                          )),
                                    Obx(() => importExportController
                                            .isLoading.value
                                        ? const SizedBox(
                                            width: 20,
                                            height: 20,
                                            child: CircularProgressIndicator(
                                              color: AppColor.primaryColor,
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : const SizedBox()),
                                    Obx(
                                      () => importExportController
                                              .isLoading.value
                                          ? const SizedBox()
                                          : ElevatedButton(
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor:
                                                    Colors.grey[200],
                                                shape: RoundedRectangleBorder(
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                ),
                                              ),
                                              onPressed: () {
                                                Navigator.pop(context);
                                              },
                                              child: const Row(
                                                children: [
                                                  Icon(Icons.cancel,
                                                      size: 20,
                                                      color: Colors.red),
                                                  SizedBox(width: 8),
                                                  Text("إلغاء",
                                                      style: TextStyle(
                                                          color: Colors.black,
                                                          fontWeight:
                                                              FontWeight.bold)),
                                                ],
                                              ),
                                            ),
                                    )
                                  ],
                                ),
                                const SizedBox(height: 16),
                                Obx(() => Visibility(
                                      visible: importExportController
                                          .isLoading.value,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          LinearProgressIndicator(
                                            value: importExportController
                                                .downloadProgress.value,
                                            backgroundColor: Colors.grey[300],
                                            valueColor:
                                                const AlwaysStoppedAnimation<
                                                        Color>(
                                                    AppColor.primaryColor),
                                          ),
                                          const SizedBox(height: 8),
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Text(
                                                "الملفات: ${importExportController.extractedFilesCount}/${importExportController.totalFilesCount}",
                                                style: const TextStyle(
                                                    fontSize: 12),
                                              ),
                                              Text(
                                                importExportController
                                                    .getConciseStatusMessage(),
                                                style: const TextStyle(
                                                    fontSize: 12),
                                                overflow: TextOverflow.ellipsis,
                                                maxLines: 1,
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    )),
                              ],
                            ),
                          ),
                        );
                      },
                    ).then((_) {
                      // Reload data when dialog is dismissed
                      importExportController.loadImportedAndExportedData();
                    });
                  },
                  child: const Row(
                    children: [
                      Text("استيراد المكاتبات الصادرة",
                          style: TextStyle(color: Colors.white, fontSize: 16)),
                      SizedBox(width: 8),
                      Icon(Icons.download, size: 20, color: Colors.white),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Expanded(
            child: Obx(() {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _updateSelectedList();
              });

              if (importExportController.isLoading.value) {
                return const Center(child: CircularProgressIndicator());
              } else if (importExportController.importedLogs.isEmpty) {
                return Opacity(
                    opacity: 0.5,
                    child: Image.asset(
                      "assets/icons/empty_attachment.png",
                      width: Get.width,
                      height: Get.width * 0.5,
                    ));
              } else {
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24.0),
                  child: Container(
                    padding: const EdgeInsets.all(0),
                    width: double.infinity,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      color: Colors.grey[50],
                    ),
                    child: LayoutBuilder(builder: (context, constraints) {
                      double widgetWidth = constraints.maxWidth - 48;
                      return DataTable(
                        headingRowColor:
                            WidgetStateProperty.all(const Color(0xFFF7F8FA)),
                        headingTextStyle: TextStyle(
                          color: Colors.grey[800],
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                        showCheckboxColumn: false,
                        columnSpacing: 10,
                        columns: [
                          DataColumn(
                            label: SizedBox(
                              width: widgetWidth * 0.05,
                              child: const Text(
                                "#",
                              ),
                            ),
                          ),
                          DataColumn(
                            label: SizedBox(
                              width: widgetWidth * 0.3,
                              child: const Text(
                                "تاريخ الاستيراد",
                              ),
                            ),
                          ),
                          DataColumn(
                            label: SizedBox(
                              width: widgetWidth * 0.2,
                              child: const Text(
                                "عدد الوثائق",
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                          DataColumn(
                            label: SizedBox(
                              width: widgetWidth * 0.2,
                              child: const Text(
                                "من",
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                          DataColumn(
                            label: SizedBox(
                              width: widgetWidth * 0.2,
                              child: const Text(
                                "إلى",
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        ],
                        rows: List<DataRow>.generate(
                          _paginatedLogs.length,
                          (index) {
                            final log = _paginatedLogs[index];
                            return DataRow(
                              color:
                                  WidgetStateProperty.all(Colors.transparent),
                              selected: index < _selected.length
                                  ? _selected[index]
                                  : false,
                              onSelectChanged: (v) {
                                setState(() {
                                  _selected[index] = v ?? false;
                                });
                              },
                              cells: [
                                DataCell(
                                  Text(
                                    (index + 1 + _currentPage * _rowsPerPage)
                                        .toString(),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                                DataCell(
                                  SizedBox(
                                    width: widgetWidth * 0.3,
                                    child: Text(
                                      "( ${log.importDate.split(" ")[1].split(":")[0]}:${log.importDate.split(" ")[1].split(":")[1]} )  ${log.importDate.split(" ")[0]}  ",
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Container(
                                    alignment: Alignment.center,
                                    child: Text(
                                      log.importedDataCount.toString(),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Container(
                                    alignment: Alignment.center,
                                    child: Text(
                                      log.importedFrom,
                                      textAlign: TextAlign.center,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                                DataCell(
                                  Container(
                                    alignment: Alignment.center,
                                    child: Text(
                                      log.importedTo,
                                      textAlign: TextAlign.center,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      );
                    }),
                  ),
                );
              }
            }),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 8),
            child: Row(
              children: [
                const Text(
                  "عدد السجلات بالصفحة:",
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(width: 8),
                DropdownButton<int>(
                  value: _rowsPerPage,
                  items: [8, 20, 50]
                      .map((e) => DropdownMenuItem(value: e, child: Text("$e")))
                      .toList(),
                  onChanged: (v) {
                    setState(() {
                      _rowsPerPage = v ?? 8;
                      _currentPage = 0;
                    });
                  },
                ),
                const Spacer(),
                Obx(() => Text(
                      "${_currentPage * _rowsPerPage + 1}-${(_currentPage + 1) * _rowsPerPage > importExportController.importedLogs.length ? importExportController.importedLogs.length : (_currentPage + 1) * _rowsPerPage} من ${importExportController.importedLogs.length}",
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    )),
                IconButton(
                  icon: const Icon(Icons.arrow_back_ios),
                  onPressed: _currentPage > 0
                      ? () {
                          setState(() {
                            _currentPage--;
                          });
                        }
                      : null,
                ),
                IconButton(
                  icon: const Icon(Icons.arrow_forward_ios),
                  onPressed: (_currentPage + 1) * _rowsPerPage <
                          importExportController.importedLogs.length
                      ? () {
                          setState(() {
                            _currentPage++;
                          });
                        }
                      : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatImportTime(String importDate) {
    try {
      // Parse the import date string
      final parts = importDate.split(' ');
      if (parts.length >= 2) {
        final datePart = parts[0];
        final timePart = parts[1];
        final timeComponents = timePart.split(':');
        if (timeComponents.length >= 2) {
          final hours = timeComponents[0];
          final minutes = timeComponents[1];
          return '$datePart $hours:$minutes';
        }
      }
      // Fallback to original format if parsing fails
      return importDate;
    } catch (e) {
      // Return original format if any error occurs
      return importDate;
    }
  }
}
