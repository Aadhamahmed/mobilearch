import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/utils/file_metadata_extractor.dart';

class FileMetadataDialog extends StatefulWidget {
  final String filePath;
  final String fileName;

  const FileMetadataDialog({
    super.key,
    required this.filePath,
    required this.fileName,
  });

  static Future<void> show({
    required String filePath,
    required String fileName,
  }) {
    return Get.dialog(
      FileMetadataDialog(
        filePath: filePath,
        fileName: fileName,
      ),
      barrierDismissible: true,
    );
  }

  @override
  State<FileMetadataDialog> createState() => _FileMetadataDialogState();
}

class _FileMetadataDialogState extends State<FileMetadataDialog> {
  FileMetadata? metadata;
  bool isLoading = true;
  String? errorMessage;

  @override
  void initState() {
    super.initState();
    _loadMetadata();
  }

  Future<void> _loadMetadata() async {
    try {
      final extractedMetadata =
          await FileMetadataExtractor.extractMetadata(widget.filePath);
      if (!mounted) return;
      setState(() {
        metadata = extractedMetadata;
        isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        errorMessage = 'خطأ في تحميل البيانات الوصفية: $e';
        isLoading = false;
      });
    }
  }

  void _closeDialog() {
    final nav = Navigator.of(context, rootNavigator: true);
    if (nav.canPop()) {
      nav.pop();
      return;
    }
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      return;
    }
    if (Get.isDialogOpen ?? false) {
      Get.back();
    }
  }

  Future<void> _printToConsole() async {
    if (metadata == null) return;
    await FileMetadataExtractor.printDetailedMetadata(widget.filePath);
    if (!mounted) return;
    Get.snackbar(
      'تم الطباعة',
      'تم طباعة تفاصيل الملف في وحدة التحكم',
      backgroundColor: AppColor.primaryColor,
      colorText: Colors.white,
      snackPosition: SnackPosition.BOTTOM,
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _closeDialog();
        }
      },
      child: Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        clipBehavior: Clip.antiAlias,
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: Get.width * 0.92,
              maxHeight: Get.height * 0.82,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildHeader(),
                Expanded(child: _buildBody()),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 16, 8, 16),
      color: AppColor.primaryColor,
      child: Row(
        children: [
          const Icon(Icons.info_outline, color: Colors.white, size: 26),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'تفاصيل الملف',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.fileName,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 14,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: _closeDialog,
            tooltip: 'إغلاق',
            icon: const Icon(Icons.close, color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (isLoading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: CircularProgressIndicator(color: AppColor.primaryColor),
        ),
      );
    }

    if (errorMessage != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 56, color: Colors.red[300]),
              const SizedBox(height: 16),
              Text(
                errorMessage!,
                style: const TextStyle(fontSize: 15, color: Colors.red),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSection(
            'المعلومات الأساسية',
            Icons.description,
            [
              _buildInfoRow('اسم الملف', metadata!.fileName),
              _buildInfoRow(
                  'نوع الملف', metadata!.fileExtension.toUpperCase()),
              _buildInfoRow('حجم الملف', metadata!.fileSizeFormatted),
              _buildInfoRow(
                  'تاريخ الإنشاء', _formatDateTime(metadata!.created)),
              _buildInfoRow(
                  'تاريخ التعديل', _formatDateTime(metadata!.lastModified)),
              _buildInfoRow('نوع MIME', metadata!.mimeType),
            ],
          ),
          if (metadata!.pageCount != null) ...[
            const SizedBox(height: 16),
            _buildSection(
              'معلومات PDF',
              Icons.picture_as_pdf,
              [
                _buildInfoRow(
                    'عدد الصفحات', metadata!.pageCount.toString()),
                if (metadata!.pdfTitle != null)
                  _buildInfoRow('العنوان', metadata!.pdfTitle!),
                if (metadata!.pdfAuthor != null)
                  _buildInfoRow('المؤلف', metadata!.pdfAuthor!),
                if (metadata!.pdfSubject != null)
                  _buildInfoRow('الموضوع', metadata!.pdfSubject!),
                if (metadata!.pdfCreator != null)
                  _buildInfoRow('المنشئ', metadata!.pdfCreator!),
                if (metadata!.pdfProducer != null)
                  _buildInfoRow('المنتج', metadata!.pdfProducer!),
                if (metadata!.pdfCreationDate != null)
                  _buildInfoRow('تاريخ إنشاء PDF',
                      _formatDateTime(metadata!.pdfCreationDate!)),
                if (metadata!.pdfModificationDate != null)
                  _buildInfoRow('تاريخ تعديل PDF',
                      _formatDateTime(metadata!.pdfModificationDate!)),
                if (metadata!.pdfKeywords != null)
                  _buildInfoRow(
                      'الكلمات المفتاحية', metadata!.pdfKeywords!),
              ],
            ),
          ],
          if (metadata!.imageWidth != null && metadata!.imageHeight != null) ...[
            const SizedBox(height: 16),
            _buildSection(
              'معلومات الصورة',
              Icons.image,
              [
                _buildInfoRow('الأبعاد', metadata!.dimensions),
                _buildInfoRow('العرض', '${metadata!.imageWidth} بكسل'),
                _buildInfoRow('الارتفاع', '${metadata!.imageHeight} بكسل'),
                if (metadata!.imageFormat != null)
                  _buildInfoRow('تنسيق الصورة', metadata!.imageFormat!),
                if (metadata!.imageBitsPerPixel != null)
                  _buildInfoRow(
                      'البتات لكل بكسل', '${metadata!.imageBitsPerPixel}'),
                if (metadata!.imageColorSpace != null)
                  _buildInfoRow(
                      'مساحة الألوان', metadata!.imageColorSpace!),
              ],
            ),
            if (metadata!.exifData != null &&
                metadata!.exifData!.isNotEmpty) ...[
              const SizedBox(height: 16),
              _buildSection(
                'بيانات EXIF',
                Icons.camera_alt,
                metadata!.exifData!.entries
                    .map((entry) =>
                        _buildInfoRow(entry.key, entry.value.toString()))
                    .toList(),
              ),
            ],
          ],
          if (metadata!.officeTitle != null ||
              metadata!.officeAuthor != null) ...[
            const SizedBox(height: 16),
            _buildSection(
              'معلومات مستند Office',
              Icons.description,
              [
                if (metadata!.officeTitle != null)
                  _buildInfoRow('العنوان', metadata!.officeTitle!),
                if (metadata!.officeAuthor != null)
                  _buildInfoRow('المؤلف', metadata!.officeAuthor!),
                if (metadata!.officeSubject != null)
                  _buildInfoRow('الموضوع', metadata!.officeSubject!),
                if (metadata!.officeKeywords != null)
                  _buildInfoRow(
                      'الكلمات المفتاحية', metadata!.officeKeywords!),
                if (metadata!.officeCategory != null)
                  _buildInfoRow('الفئة', metadata!.officeCategory!),
                if (metadata!.officeComments != null)
                  _buildInfoRow('التعليقات', metadata!.officeComments!),
                if (metadata!.officeCreated != null)
                  _buildInfoRow('تاريخ الإنشاء',
                      _formatDateTime(metadata!.officeCreated!)),
                if (metadata!.officeModified != null)
                  _buildInfoRow('تاريخ التعديل',
                      _formatDateTime(metadata!.officeModified!)),
                if (metadata!.officeLastModifiedBy != null)
                  _buildInfoRow(
                      'آخر تعديل بواسطة', metadata!.officeLastModifiedBy!),
                if (metadata!.officeRevision != null)
                  _buildInfoRow('المراجعة', metadata!.officeRevision!),
                if (metadata!.officeVersion != null)
                  _buildInfoRow('الإصدار', metadata!.officeVersion!),
                if (metadata!.officePageCount != null)
                  _buildInfoRow(
                      'عدد الصفحات', metadata!.officePageCount.toString()),
                if (metadata!.officeWordCount != null)
                  _buildInfoRow(
                      'عدد الكلمات', metadata!.officeWordCount.toString()),
                if (metadata!.officeCharacterCount != null)
                  _buildInfoRow('عدد الأحرف',
                      metadata!.officeCharacterCount.toString()),
                if (metadata!.officeParagraphCount != null)
                  _buildInfoRow('عدد الفقرات',
                      metadata!.officeParagraphCount.toString()),
                if (metadata!.officeLineCount != null)
                  _buildInfoRow(
                      'عدد الأسطر', metadata!.officeLineCount.toString()),
              ],
            ),
          ],
        ],
      ),
    );
  }

 
  Widget _buildSection(String title, IconData icon, List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey[300]!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: AppColor.primaryColor.withValues(alpha: 0.08),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(12),
                topRight: Radius.circular(12),
              ),
            ),
            child: Row(
              children: [
                Icon(icon, color: AppColor.primaryColor, size: 20),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                    color: AppColor.primaryColor,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: children),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              '$label:',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                color: Colors.grey[700],
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 14, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  String _formatDateTime(DateTime dateTime) {
    return '${dateTime.day}/${dateTime.month}/${dateTime.year} ${dateTime.hour}:${dateTime.minute.toString().padLeft(2, '0')}';
  }
}
