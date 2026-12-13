import 'dart:io';
import 'package:image/image.dart' as img;
import 'package:syncfusion_flutter_pdf/pdf.dart' as pdf;
import 'package:path/path.dart' as path;

class FileMetadata {
  final String fileName;
  final String filePath;
  final String fileExtension;
  final int fileSizeBytes;
  final DateTime lastModified;
  final DateTime created;
  final String mimeType;
  
  // PDF specific metadata
  final int? pageCount;
  final String? pdfTitle;
  final String? pdfAuthor;
  final String? pdfSubject;
  final String? pdfCreator;
  final String? pdfProducer;
  final DateTime? pdfCreationDate;
  final DateTime? pdfModificationDate;
  final String? pdfKeywords;
  
  // Image specific metadata
  final int? imageWidth;
  final int? imageHeight;
  final String? imageFormat;
  final int? imageBitsPerPixel;
  final String? imageColorSpace;
  final Map<String, dynamic>? exifData;
  
  // Office document metadata
  final String? officeTitle;
  final String? officeAuthor;
  final String? officeSubject;
  final String? officeKeywords;
  final String? officeCategory;
  final String? officeComments;
  final DateTime? officeCreated;
  final DateTime? officeModified;
  final String? officeLastModifiedBy;
  final String? officeRevision;
  final String? officeVersion;
  final int? officePageCount;
  final int? officeWordCount;
  final int? officeCharacterCount;
  final int? officeParagraphCount;
  final int? officeLineCount;
  
  FileMetadata({
    required this.fileName,
    required this.filePath,
    required this.fileExtension,
    required this.fileSizeBytes,
    required this.lastModified,
    required this.created,
    required this.mimeType,
    this.pageCount,
    this.pdfTitle,
    this.pdfAuthor,
    this.pdfSubject,
    this.pdfCreator,
    this.pdfProducer,
    this.pdfCreationDate,
    this.pdfModificationDate,
    this.pdfKeywords,
    this.imageWidth,
    this.imageHeight,
    this.imageFormat,
    this.imageBitsPerPixel,
    this.imageColorSpace,
    this.exifData,
    this.officeTitle,
    this.officeAuthor,
    this.officeSubject,
    this.officeKeywords,
    this.officeCategory,
    this.officeComments,
    this.officeCreated,
    this.officeModified,
    this.officeLastModifiedBy,
    this.officeRevision,
    this.officeVersion,
    this.officePageCount,
    this.officeWordCount,
    this.officeCharacterCount,
    this.officeParagraphCount,
    this.officeLineCount,
  });

  String get fileSizeFormatted {
    if (fileSizeBytes < 1024) {
      return '$fileSizeBytes B';
    } else if (fileSizeBytes < 1024 * 1024) {
      return '${(fileSizeBytes / 1024).toStringAsFixed(2)} KB';
    } else if (fileSizeBytes < 1024 * 1024 * 1024) {
      return '${(fileSizeBytes / (1024 * 1024)).toStringAsFixed(2)} MB';
    } else {
      return '${(fileSizeBytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }
  }

  String get dimensions {
    if (imageWidth != null && imageHeight != null) {
      return '${imageWidth}x$imageHeight';
    }
    return 'غير متوفر';
  }

  Map<String, dynamic> toMap() {
    return {
      'fileName': fileName,
      'filePath': filePath,
      'fileExtension': fileExtension,
      'fileSizeBytes': fileSizeBytes,
      'fileSizeFormatted': fileSizeFormatted,
      'lastModified': lastModified.toIso8601String(),
      'created': created.toIso8601String(),
      'mimeType': mimeType,
      'pageCount': pageCount,
      'pdfTitle': pdfTitle,
      'pdfAuthor': pdfAuthor,
      'pdfSubject': pdfSubject,
      'pdfCreator': pdfCreator,
      'pdfProducer': pdfProducer,
      'pdfCreationDate': pdfCreationDate?.toIso8601String(),
      'pdfModificationDate': pdfModificationDate?.toIso8601String(),
      'pdfKeywords': pdfKeywords,
      'imageWidth': imageWidth,
      'imageHeight': imageHeight,
      'imageFormat': imageFormat,
      'imageBitsPerPixel': imageBitsPerPixel,
      'imageColorSpace': imageColorSpace,
      'exifData': exifData,
      'officeTitle': officeTitle,
      'officeAuthor': officeAuthor,
      'officeSubject': officeSubject,
      'officeKeywords': officeKeywords,
      'officeCategory': officeCategory,
      'officeComments': officeComments,
      'officeCreated': officeCreated?.toIso8601String(),
      'officeModified': officeModified?.toIso8601String(),
      'officeLastModifiedBy': officeLastModifiedBy,
      'officeRevision': officeRevision,
      'officeVersion': officeVersion,
      'officePageCount': officePageCount,
      'officeWordCount': officeWordCount,
      'officeCharacterCount': officeCharacterCount,
      'officeParagraphCount': officeParagraphCount,
      'officeLineCount': officeLineCount,
      'dimensions': dimensions,
    };
  }
}

class FileMetadataExtractor {
  static Future<FileMetadata> extractMetadata(String filePath) async {
    final file = File(filePath);
    final fileStat = await file.stat();
    final fileName = path.basename(filePath);
    final fileExtension = path.extension(filePath).toLowerCase().substring(1);
    
    // Basic file information
    final metadata = FileMetadata(
      fileName: fileName,
      filePath: filePath,
      fileExtension: fileExtension,
      fileSizeBytes: fileStat.size,
      lastModified: fileStat.modified,
      created: fileStat.changed,
      mimeType: _getMimeType(fileExtension),
    );

    // Extract specific metadata based on file type
    switch (fileExtension) {
      case 'pdf':
        return await _extractPdfMetadata(metadata);
      case 'png':
      case 'jpg':
      case 'jpeg':
      case 'gif':
      case 'bmp':
      case 'tiff':
      case 'webp':
        return await _extractImageMetadata(metadata);
      case 'docx':
      case 'xlsx':
      case 'pptx':
        return await _extractOfficeMetadata(metadata);
      default:
        return metadata;
    }
  }

  static String _getMimeType(String extension) {
    switch (extension) {
      case 'pdf':
        return 'application/pdf';
      case 'png':
        return 'image/png';
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'gif':
        return 'image/gif';
      case 'bmp':
        return 'image/bmp';
      case 'tiff':
        return 'image/tiff';
      case 'webp':
        return 'image/webp';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'xlsx':
        return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      case 'pptx':
        return 'application/vnd.openxmlformats-officedocument.presentationml.presentation';
      default:
        return 'application/octet-stream';
    }
  }

  static Future<FileMetadata> _extractPdfMetadata(FileMetadata baseMetadata) async {
    try {
      final file = File(baseMetadata.filePath);
      final bytes = await file.readAsBytes();
      final document = pdf.PdfDocument(inputBytes: bytes);
      
      return FileMetadata(
        fileName: baseMetadata.fileName,
        filePath: baseMetadata.filePath,
        fileExtension: baseMetadata.fileExtension,
        fileSizeBytes: baseMetadata.fileSizeBytes,
        lastModified: baseMetadata.lastModified,
        created: baseMetadata.created,
        mimeType: baseMetadata.mimeType,
        pageCount: document.pages.count,
        pdfTitle: document.documentInformation.title,
        pdfAuthor: document.documentInformation.author,
        pdfSubject: document.documentInformation.subject,
        pdfCreator: document.documentInformation.creator,
        pdfProducer: document.documentInformation.producer,
        pdfCreationDate: document.documentInformation.creationDate,
        pdfModificationDate: document.documentInformation.modificationDate,
        pdfKeywords: document.documentInformation.keywords,
      );
    } catch (e) {
      print('Error extracting PDF metadata: $e');
      return baseMetadata;
    }
  }

  static Future<FileMetadata> _extractImageMetadata(FileMetadata baseMetadata) async {
    try {
      final file = File(baseMetadata.filePath);
      final bytes = await file.readAsBytes();
      final image = img.decodeImage(bytes);
      
      if (image == null) {
        return baseMetadata;
      }

      // Extract EXIF data if available
      Map<String, dynamic>? exifData;
      // Note: EXIF extraction is temporarily disabled due to API changes
      // This can be re-enabled when the image package API is updated

      return FileMetadata(
        fileName: baseMetadata.fileName,
        filePath: baseMetadata.filePath,
        fileExtension: baseMetadata.fileExtension,
        fileSizeBytes: baseMetadata.fileSizeBytes,
        lastModified: baseMetadata.lastModified,
        created: baseMetadata.created,
        mimeType: baseMetadata.mimeType,
        imageWidth: image.width,
        imageHeight: image.height,
        imageFormat: image.format.toString(),
        imageBitsPerPixel: image.numChannels * 8, // Approximate bits per pixel
        imageColorSpace: image.format.toString(),
        exifData: exifData,
      );
    } catch (e) {
      print('Error extracting image metadata: $e');
      return baseMetadata;
    }
  }

  static Future<FileMetadata> _extractOfficeMetadata(FileMetadata baseMetadata) async {
    // For Office documents, we can only extract basic file information
    // Advanced metadata extraction would require additional libraries
    // that can parse Office document internals
    return baseMetadata;
  }

  static Future<void> printDetailedMetadata(String filePath) async {
    final metadata = await extractMetadata(filePath);
    
    print('=' * 80);
    print('تفاصيل الملف: ${metadata.fileName}');
    print('=' * 80);
    
    // Basic information
    print('المعلومات الأساسية:');
    print('  اسم الملف: ${metadata.fileName}');
    print('  مسار الملف: ${metadata.filePath}');
    print('  نوع الملف: ${metadata.fileExtension}');
    print('  حجم الملف: ${metadata.fileSizeFormatted}');
    print('  تاريخ الإنشاء: ${metadata.created}');
    print('  تاريخ التعديل: ${metadata.lastModified}');
    print('  نوع MIME: ${metadata.mimeType}');
    
    // PDF specific information
    if (metadata.pageCount != null) {
      print('\nمعلومات PDF:');
      print('  عدد الصفحات: ${metadata.pageCount}');
      if (metadata.pdfTitle != null) print('  العنوان: ${metadata.pdfTitle}');
      if (metadata.pdfAuthor != null) print('  المؤلف: ${metadata.pdfAuthor}');
      if (metadata.pdfSubject != null) print('  الموضوع: ${metadata.pdfSubject}');
      if (metadata.pdfCreator != null) print('  المنشئ: ${metadata.pdfCreator}');
      if (metadata.pdfProducer != null) print('  المنتج: ${metadata.pdfProducer}');
      if (metadata.pdfCreationDate != null) print('  تاريخ الإنشاء: ${metadata.pdfCreationDate}');
      if (metadata.pdfModificationDate != null) print('  تاريخ التعديل: ${metadata.pdfModificationDate}');
      if (metadata.pdfKeywords != null) print('  الكلمات المفتاحية: ${metadata.pdfKeywords}');
    }
    
    // Image specific information
    if (metadata.imageWidth != null && metadata.imageHeight != null) {
      print('\nمعلومات الصورة:');
      print('  الأبعاد: ${metadata.dimensions}');
      print('  العرض: ${metadata.imageWidth} بكسل');
      print('  الارتفاع: ${metadata.imageHeight} بكسل');
      if (metadata.imageFormat != null) print('  تنسيق الصورة: ${metadata.imageFormat}');
      if (metadata.imageBitsPerPixel != null) print('  البتات لكل بكسل: ${metadata.imageBitsPerPixel}');
      if (metadata.imageColorSpace != null) print('  مساحة الألوان: ${metadata.imageColorSpace}');
      
      if (metadata.exifData != null && metadata.exifData!.isNotEmpty) {
        print('  بيانات EXIF:');
        metadata.exifData!.forEach((key, value) {
          print('    $key: $value');
        });
      }
    }
    
    // Office document information
    if (metadata.officeTitle != null || metadata.officeAuthor != null) {
      print('\nمعلومات مستند Office:');
      if (metadata.officeTitle != null) print('  العنوان: ${metadata.officeTitle}');
      if (metadata.officeAuthor != null) print('  المؤلف: ${metadata.officeAuthor}');
      if (metadata.officeSubject != null) print('  الموضوع: ${metadata.officeSubject}');
      if (metadata.officeKeywords != null) print('  الكلمات المفتاحية: ${metadata.officeKeywords}');
      if (metadata.officeCategory != null) print('  الفئة: ${metadata.officeCategory}');
      if (metadata.officeComments != null) print('  التعليقات: ${metadata.officeComments}');
      if (metadata.officeCreated != null) print('  تاريخ الإنشاء: ${metadata.officeCreated}');
      if (metadata.officeModified != null) print('  تاريخ التعديل: ${metadata.officeModified}');
      if (metadata.officeLastModifiedBy != null) print('  آخر تعديل بواسطة: ${metadata.officeLastModifiedBy}');
      if (metadata.officeRevision != null) print('  المراجعة: ${metadata.officeRevision}');
      if (metadata.officeVersion != null) print('  الإصدار: ${metadata.officeVersion}');
      if (metadata.officePageCount != null) print('  عدد الصفحات: ${metadata.officePageCount}');
      if (metadata.officeWordCount != null) print('  عدد الكلمات: ${metadata.officeWordCount}');
      if (metadata.officeCharacterCount != null) print('  عدد الأحرف: ${metadata.officeCharacterCount}');
      if (metadata.officeParagraphCount != null) print('  عدد الفقرات: ${metadata.officeParagraphCount}');
      if (metadata.officeLineCount != null) print('  عدد الأسطر: ${metadata.officeLineCount}');
    }
    
    print('=' * 80);
  }
}
