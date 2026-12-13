import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/import_export_controller_wared.dart';
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/database/db_handler.dart';

class ExportDialogWared extends StatelessWidget {
  final ImportExportControllerWared controller;

  const ExportDialogWared({
    super.key,
    required this.controller,
  });

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, String>>(
      future: _getExportData(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const AlertDialog(
            content: SizedBox(
              height: 100,
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }

        final data = snapshot.data ?? {};
        final lastExportedDate =
            data['lastExportedDate'] ?? "لم يتم التصدير من قبل";
        final unexportedData = data['unexportedData'] ?? "0";

        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          title: Stack(
            children: [
              Positioned(
                top: -10,
                left: -10,
                child: IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(
                    Icons.close,
                    color: Colors.red,
                  ),
                ),
              ),
              const Center(
                child: Text("تصدير المكاتبات",
                    textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          content: SizedBox(
            width: Get.width * 0.5,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      "تاريخ آخر تصدير:",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      lastExportedDate,
                      style: const TextStyle(
                        color: Colors.black,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      "عدد المكاتبات التي لم تُصدّر:",
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      unexportedData,
                      style: const TextStyle(
                        color: Colors.black,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 28),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    ElevatedButton(
                      onPressed: () async {
                        try {
                          await controller.exportData();
                          // Refresh badge counts after export
                          try {
                            final mainPageController =
                                Get.find<MainPageController>();
                            await mainPageController.refreshBadgeCounts();
                            } catch (e) {
                            }
                        } catch (e) {
                          // Show error message to user
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('حدث خطأ أثناء التصدير: $e'),
                              backgroundColor: Colors.red,
                            ),
                          );
                        } finally {
                          Navigator.of(context).pop();
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColor.primaryColor,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.upload,
                            size: 20,
                            color: Colors.white,
                          ),
                          SizedBox(width: 8),
                          Text(
                            "تصدير الملف",
                            style: TextStyle(
                              fontSize: 16,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ElevatedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.grey.shade200,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.cancel,
                            size: 20,
                            color: Colors.red,
                          ),
                          SizedBox(width: 8),
                          Text("إلغاء",
                              style:
                                  TextStyle(fontSize: 16, color: Colors.black)),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<Map<String, String>> _getExportData() async {
    try {
      final SqlDb db = SqlDb();
      // Get last export date directly from database without updating observables
      final lastExportLogs = await db.readData(
        "SELECT export_date FROM exportLogs ORDER BY export_date DESC LIMIT 1",
      );
      final lastExportedDate = lastExportLogs.isNotEmpty
          ? lastExportLogs.first['export_date'].toString().split(' ')[0]
          : "لم يتم التصدير من قبل";

      // Get count of unexported documents from database
      final unexportedCount = await db.readData(
        "SELECT COUNT(*) as count FROM documents WHERE exported_date IS NULL AND (is_distributed = 1 OR is_changed = 1)",
      );
      final unexportedData = unexportedCount.isNotEmpty
          ? unexportedCount.first['count'].toString()
          : "0";

      return {
        'lastExportedDate': lastExportedDate,
        'unexportedData': unexportedData,
      };
    } catch (e) {
      return {
        'lastExportedDate': "خطأ في التحميل",
        'unexportedData': "0",
      };
    }
  }
}
