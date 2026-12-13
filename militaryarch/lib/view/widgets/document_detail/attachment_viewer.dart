import 'dart:io';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/view/widgets/file_metadata_dialog.dart';
import 'package:open_filex/open_filex.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

String normalizeAttachmentExtension(String? value, [String? filePath]) {
  var ext = (value ?? '').trim().toLowerCase();
  if (ext.startsWith('.')) {
    ext = ext.substring(1);
  }
  if (ext.isNotEmpty) return ext;

  final path = filePath?.trim() ?? '';
  if (!path.contains('.')) return '';
  return path.split('.').last.toLowerCase();
}

String resolveAttachmentExtension({
  String? storedExt,
  required String filePath,
}) {
  final fromStored = normalizeAttachmentExtension(storedExt);
  if (fromStored.isNotEmpty) return fromStored;
  return normalizeAttachmentExtension(null, filePath);
}

String attachmentDisplayName({
  String? fileName,
  required String filePath,
}) {
  final name = fileName?.trim() ?? '';
  if (name.isNotEmpty) return name;
  final parts = filePath.split(Platform.pathSeparator);
  return parts.isNotEmpty ? parts.last : filePath;
}

bool isWordExtension(String ext) => ext == 'doc' || ext == 'docx';

bool isExcelExtension(String ext) => ext == 'xls' || ext == 'xlsx';

bool isPowerPointExtension(String ext) => ext == 'ppt' || ext == 'pptx';

bool isOfficeExtension(String ext) =>
    isWordExtension(ext) || isExcelExtension(ext) || isPowerPointExtension(ext);

String? officeMimeType(String ext) {
  switch (ext) {
    case 'doc':
      return 'application/msword';
    case 'docx':
      return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
    case 'xls':
      return 'application/vnd.ms-excel';
    case 'xlsx':
      return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
    case 'ppt':
      return 'application/vnd.ms-powerpoint';
    case 'pptx':
      return 'application/vnd.openxmlformats-officedocument.presentationml.presentation';
    default:
      return null;
  }
}

String getLeadingImage(String pathOrExt) {
  final ext = pathOrExt.contains('.') || pathOrExt.contains(Platform.pathSeparator)
      ? normalizeAttachmentExtension(null, pathOrExt)
      : normalizeAttachmentExtension(pathOrExt);

  if (isWordExtension(ext)) return 'assets/icons/word_icon.png';
  if (isExcelExtension(ext)) return 'assets/icons/excel_icon.png';
  if (isPowerPointExtension(ext)) return 'assets/icons/powerpoint_icon.png';
  if (ext == 'pdf') return 'assets/icons/pdf_icon.png';
  if (ext == 'jpg' || ext == 'jpeg' || ext == 'png') {
    return 'assets/icons/image_icon.png';
  }
  return 'assets/icons/file.jpg';
}

Future<void> openFileWithSystemEditor(String filePath) async {
  try {
    final file = File(filePath);
    if (!await file.exists()) {
      Get.snackbar(
        'خطأ',
        'الملف غير موجود',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.red,
        colorText: Colors.white,
      );
      return;
    }

    final ext = resolveAttachmentExtension(filePath: filePath);
    final mime = officeMimeType(ext);
    final result = mime != null
        ? await OpenFilex.open(filePath, type: mime)
        : await OpenFilex.open(filePath);

    if (result.type != ResultType.done) {
      Get.snackbar(
        'تنبيه',
        'تعذر فتح الملف تلقائياً. تأكد من وجود تطبيق يدعم .$ext',
        snackPosition: SnackPosition.BOTTOM,
        backgroundColor: Colors.orange,
        colorText: Colors.white,
      );
    }
  } catch (e) {
    Get.snackbar(
      'خطأ',
      'حدث خطأ أثناء فتح الملف: $e',
      snackPosition: SnackPosition.BOTTOM,
      backgroundColor: Colors.red,
      colorText: Colors.white,
    );
  }
}

void showOpenOfficeFileDialog({
  required String filePath,
  required String fileName,
  required String fileExtension,
}) {
  final ext = normalizeAttachmentExtension(fileExtension, filePath);
  final ctx = Get.context;
  if (ctx == null) return;

  showDialog<void>(
    context: ctx,
    barrierDismissible: true,
    builder: (dialogContext) {
      return AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        contentPadding: const EdgeInsets.all(24),
        title: Row(
          children: [
            Image.asset(getLeadingImage(ext), width: 28, height: 28),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'فتح الملف',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ),
            IconButton(
              tooltip: 'إغلاق',
              onPressed: () => Navigator.of(dialogContext).pop(),
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              attachmentDisplayName(fileName: fileName, filePath: filePath),
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
            ),
            const SizedBox(height: 8),
            Center(child: _extensionBadge(ext)),
            const SizedBox(height: 12),
            const Text(
              'لا يمكن عرض هذا النوع داخل التطبيق. هل تريد فتحه في تطبيق خارجي؟',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 15),
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ElevatedButton(
                  onPressed: () {
                    Navigator.of(dialogContext).pop();
                    openFileWithSystemEditor(filePath);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColor.primaryColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  child: const Text(
                    'فتح',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('إلغاء', style: TextStyle(fontSize: 16)),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
}

Widget _extensionBadge(String ext) {
  final label = ext.isEmpty ? 'ملف' : ext.toUpperCase();
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: AppColor.primaryColor.withOpacity(0.1),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColor.primaryColor.withOpacity(0.35)),
    ),
    child: Text(
      '.$label',
      style: TextStyle(
        color: AppColor.primaryColor,
        fontWeight: FontWeight.bold,
        fontSize: 13,
      ),
    ),
  );
}

Widget buildAttachmentListTile({
  required Map file,
  required bool isSelected,
  required VoidCallback onTap,
  String? displayLabel,
}) {
  final filePath = file['file_path']?.toString() ?? '';
  final fileName = displayLabel ??
      attachmentDisplayName(
        fileName: file['file_name']?.toString(),
        filePath: filePath,
      );
  final ext = resolveAttachmentExtension(
    storedExt: file['file_extention']?.toString(),
    filePath: filePath,
  );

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
      leading: filePath.isEmpty
          ? const Icon(Icons.file_copy_sharp)
          : Image.asset(
              getLeadingImage(filePath.isNotEmpty ? filePath : ext),
              width: 35,
              height: 35,
            ),
      title: Text(
        fileName,
        overflow: TextOverflow.ellipsis,
        maxLines: 2,
      ),
      subtitle: ext.isEmpty ? null : _extensionBadge(ext),
      selected: isSelected,
      onTap: onTap,
    ),
  );
}

Widget buildAttachmentViewer(
  String path,
  String ext, {
  String? fileName,
  bool showFileInfo = false,
}) {
  if (path.trim().isEmpty) {
    return _emptyViewer();
  }

  final normalizedExt = resolveAttachmentExtension(
    storedExt: ext,
    filePath: path,
  );
  final displayName = attachmentDisplayName(fileName: fileName, filePath: path);

  switch (normalizedExt) {
    case 'pdf':
      return Stack(
        children: [
          Container(
            width: Get.width,
            height: Get.height,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Get.isDarkMode ? const Color(0xFF002B46) : Colors.grey.shade100,
              border: Border.all(
                color: Get.isDarkMode ? Colors.white24 : AppColor.primaryColor,
                width: 1,
              ),
              borderRadius: BorderRadius.circular(10),
            ),
            child: SfPdfViewer.file(File(path)),
          ),
          if (showFileInfo)
            Positioned(
              top: 16,
              right: 16,
              child: FloatingActionButton.small(
                onPressed: () {
                  FileMetadataDialog.show(
                    filePath: path,
                    fileName: displayName,
                  );
                },
                backgroundColor: AppColor.primaryColor,
                child: const Icon(Icons.info_outline, color: Colors.white),
              ),
            ),
        ],
      );
    case 'png':
    case 'jpg':
    case 'jpeg':
      return Stack(
        children: [
          Container(
            width: Get.width,
            height: Get.height,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border.all(color: AppColor.primaryColor, width: 1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Image.file(File(path), fit: BoxFit.contain),
          ),
          if (showFileInfo)
            Positioned(
              top: 16,
              right: 16,
              child: FloatingActionButton.small(
                onPressed: () {
                  FileMetadataDialog.show(
                    filePath: path,
                    fileName: displayName,
                  );
                },
                backgroundColor: AppColor.primaryColor,
                child: const Icon(Icons.info_outline, color: Colors.white),
              ),
            ),
        ],
      );
    default:
      if (isOfficeExtension(normalizedExt)) {
        return _officeAttachmentPlaceholder(
          path: path,
          ext: normalizedExt,
          fileName: displayName,
        );
      }
      return _unsupportedAttachmentPlaceholder(
        path: path,
        ext: normalizedExt,
        fileName: displayName,
      );
  }
}

Widget _officeAttachmentPlaceholder({
  required String path,
  required String ext,
  required String fileName,
}) {
  return Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset(
            getLeadingImage(ext),
            width: Get.width * 0.08,
            height: Get.width * 0.08,
            fit: BoxFit.contain,
          ),
          SizedBox(height: Get.height * 0.02),
          Text(
            fileName,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          _extensionBadge(ext),
          SizedBox(height: Get.height * 0.02),
          Text(
            'لا يمكن عرض ملفات .$ext داخل التطبيق.\nيمكنك فتحه في تطبيق Word/Office المناسب.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16),
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColor.primaryColor,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () => openFileWithSystemEditor(path),
            child: const Text(
              'فتح الملف',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

Widget _unsupportedAttachmentPlaceholder({
  required String path,
  required String ext,
  required String fileName,
}) {
  return Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset('assets/icons/file.jpg', width: 56, height: 56),
          const SizedBox(height: 12),
          Text(
            fileName,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          if (ext.isNotEmpty) ...[
            const SizedBox(height: 8),
            _extensionBadge(ext),
          ],
          const SizedBox(height: 12),
          const Text(
            'نوع الملف غير مدعوم للعرض المباشر.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: () => openFileWithSystemEditor(path),
            child: const Text('محاولة الفتح'),
          ),
        ],
      ),
    ),
  );
}

Widget _emptyViewer() {
  return Container(
    width: Get.width,
    height: Get.height,
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      border: Border.all(color: AppColor.primaryColor, width: 1),
      borderRadius: BorderRadius.circular(10),
    ),
    child: Center(child: Image.asset('assets/icons/empty_state.png')),
  );
}
