import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_sader.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/attachment_viewer.dart';

class ReferredSader extends StatelessWidget {
  const ReferredSader({
    super.key,
    required this.controller,
    required this.selectedFilePath,
    required this.selectedFileExtention,
  });

  final DocumentDetailsControllerSader controller;
  final RxString selectedFilePath;
  final RxString selectedFileExtention;

  String formatDate(String? rawDate) {
    if (rawDate == null || rawDate.isEmpty) return '';
    final parts = rawDate.split('/');
    if (parts.length != 3) return rawDate;
    return '${parts[2]}/${parts[1]}/${parts[0]}'; // اليوم/الشهر/السنة
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final panelColor =
        isDark ? const Color(0xFF1E3A4A) : Colors.white;
    final panelBorder = isDark ? Colors.white24 : Colors.grey;

    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        shape: BoxShape.rectangle,
        border: Border.all(color: panelBorder, width: 1),
        color: panelColor,
      ),
      child: Obx(() {
        if (controller.relatedDocuments.isEmpty) {
          if (controller.relatedCount.value > 0) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }
          return Center(
            child: Image.asset(
              'assets/icons/empty_attachment.png',
            ),
          );
        }
        return Row(
              children: [
                SizedBox(
                  width: Get.width * 0.15,
                  child: ListView.builder(
                    itemCount: controller.relatedDocuments.length,
                    itemBuilder: (context, index) {
                      final related = controller.relatedDocuments[index];
                      selectedFilePath.value == related['file_path'];
                      final isSelected =
                          selectedFilePath.value == related['file_path'];
                      return Container(
                        margin: const EdgeInsets.only(right: 2, bottom: 6),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isSelected
                                ? AppColor.primaryColor
                                : AppColor.primaryColor.withOpacity(0.5),
                            width: 2,
                          ),
                        ),
                        child: ListTile(
                          selected: isSelected,
                          onTap: () {
                            final filePath = related['file_path']?.toString() ?? '';
                            if (filePath.isEmpty) return;
                            selectedFilePath.value = filePath;
                            selectedFileExtention.value = resolveAttachmentExtension(
                              storedExt: related['file_extention']?.toString(),
                              filePath: filePath,
                            );
                          },
                          title: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Text(
                                controller.relatedDocument[index]
                                            ['document_number']
                                        ?.toString() ??
                                    '',
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.red,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    formatDate(controller.relatedDocument[index]
                                        ['document_date']),
                                    overflow: TextOverflow.ellipsis,
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.calendar_month_rounded,
                                      color: AppColor.primaryColor, size: 16),
                                ],
                              ),
                            ],
                          ),
                          titleAlignment: ListTileTitleAlignment.center,
                        ),
                      );
                    },
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: VerticalDivider(
                    width: 1,
                  ),
                ),
                Expanded(
                  child: buildAttachmentViewer(
                    selectedFilePath.value,
                    selectedFileExtention.value,
                    showFileInfo: false,
                  ),
                ),
              ],
            );
      }),
    );
  }
}
