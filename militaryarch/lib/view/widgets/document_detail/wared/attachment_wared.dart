import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/attachment_viewer.dart';

class AttachmentWared extends StatelessWidget {
  const AttachmentWared({
    super.key,
    required this.controller,
    required this.selectedFilePath,
    required this.selectedFileExtention,
  });

  final DocumentDetailsControllerWared controller;
  final RxString selectedFilePath;
  final RxString selectedFileExtention;

  String _labelForPath(String path) {
    final list = controller.relatedAttachments;
    for (var i = 0; i < list.length; i++) {
      if (list[i]['file_path']?.toString() == path) {
        return 'مرفق ${i + 1}';
      }
    }
    return 'مرفق';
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
      child: Obx(() => controller.relatedAttachments.isEmpty
          ? Center(child: Image.asset('assets/icons/empty_attachment.png'))
          : Row(
              children: [
                SizedBox(
                  width: Get.width * 0.15,
                  child: ListView.builder(
                    itemCount: controller.relatedAttachments.length,
                    itemBuilder: (context, index) {
                      final file = controller.relatedAttachments[index];
                      final filePath = file['file_path']?.toString() ?? '';
                      final isSelected = selectedFilePath.value == filePath;
                      final label = 'مرفق ${index + 1}';

                      return buildAttachmentListTile(
                        file: file is Map ? file : Map.from(file as Map),
                        isSelected: isSelected,
                        displayLabel: label,
                        onTap: () {
                          if (filePath.isEmpty) return;
                          selectedFilePath.value = filePath;
                          selectedFileExtention.value =
                              resolveAttachmentExtension(
                            storedExt: file['file_extention']?.toString(),
                            filePath: filePath,
                          );
                        },
                      );
                    },
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: VerticalDivider(width: 1),
                ),
                Expanded(
                  child: buildAttachmentViewer(
                    selectedFilePath.value,
                    selectedFileExtention.value,
                    fileName: _labelForPath(selectedFilePath.value),
                    showFileInfo: false,
                  ),
                ),
              ],
            )),
    );
  }
}
