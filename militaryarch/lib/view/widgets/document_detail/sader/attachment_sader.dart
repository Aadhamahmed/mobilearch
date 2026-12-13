import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_sader.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/attachment_viewer.dart';

class AttachmentSader extends StatelessWidget {
  const AttachmentSader({
    super.key,
    required this.controller,
    required this.selectedFilePath,
    required this.selectedFileExtention,
    this.files,
    this.loading,
    this.itemLabel = 'مرفق',
  });

  final DocumentDetailsControllerSader controller;
  final RxString selectedFilePath;
  final RxString selectedFileExtention;
  final RxList? files;
  final RxBool? loading;
  final String itemLabel;

  RxList get _files => files ?? controller.relatedAttachments;

  String _labelForPath(String path) {
    final list = _files;
    for (var i = 0; i < list.length; i++) {
      if (list[i]['file_path']?.toString() == path) {
        return '$itemLabel ${i + 1}';
      }
    }
    return itemLabel;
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
        final list = _files;
        if ((loading?.value ?? false) && list.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        if (list.isEmpty) {
          return Center(child: Image.asset('assets/icons/empty_attachment.png'));
        }
        return Row(
              children: [
                SizedBox(
                  width: Get.width * 0.15,
                  child: ListView.builder(
                    itemCount: list.length,
                    itemBuilder: (context, index) {
                      final file = list[index];
                      final filePath = file['file_path']?.toString() ?? '';
                      final isSelected = selectedFilePath.value == filePath;
                      final label = '$itemLabel ${index + 1}';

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
            );
      }),
    );
  }
}
