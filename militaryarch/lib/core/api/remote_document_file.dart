/// ملف واحد من استجابة GETFILES — المكاتبة الرئيسية أو مرفق.
class RemoteDocumentFile {
  final List<int> bytes;
  final String fileName;
  final bool isMain;

  const RemoteDocumentFile({
    required this.bytes,
    required this.fileName,
    required this.isMain,
  });

  String get extension {
    final dot = fileName.lastIndexOf('.');
    if (dot <= 0 || dot == fileName.length - 1) return 'pdf';
    return fileName.substring(dot + 1).toLowerCase();
  }
}
