import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:awesome_dialog/awesome_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/admin/import_signatures_controller.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_sader.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_sader.dart';
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/database/db_handler.dart';
import 'package:newmsdcarcheive/core/database/sader_inbox_scope.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/core/utils/signature_date_overlay.dart';
import 'package:newmsdcarcheive/model/document_model._sader.dart';
import 'package:newmsdcarcheive/model/signature_model.dart' as sig_model;
import 'package:newmsdcarcheive/view/widgets/document_detail/attachment_viewer.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/sader/sader_archive_notes_dialog.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/stroke_rendering.dart';
import 'package:path/path.dart' as path;
import 'package:signature/signature.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as pdf;
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

/// ألوان وضع العمل — متماشية مع AppColor للتطبيق.
class _FsTheme {
  static const Color scaffold = Color(0xFF022B47);
  static const Color chrome = AppColor.primaryColor;
  static const Color panel = Color(0xFF1E3A4A);
  static const Color accent = AppColor.secondaryColor;
  static const Color danger = AppColor.errorColor;
  static const Color success = AppColor.successColor;
  static const Color warning = AppColor.warningColor;
}

/// خط قلم مخزَّن بإحداثيات صفحة الـ PDF (points) — مستقل عن حجم الشاشة.
class _PdfStroke {
  _PdfStroke({
    required this.pdfPoints,
    required this.color,
    required this.pdfStrokeWidth,
    required this.pageNumber,
  });

  final List<Offset> pdfPoints;
  final Color color;
  final double pdfStrokeWidth;
  final int pageNumber;
}

/// خط للعرض السريع بإحداثيات الشاشة.
class _ScreenStroke {
  _ScreenStroke({
    required this.localPoints,
    required this.color,
    required this.strokeWidth,
    required this.pageNumber,
  });

  final List<Offset> localPoints;
  final Color color;
  final double strokeWidth;
  final int pageNumber;
}

class _SignatureDraft {
  const _SignatureDraft(
    this.bytes, {
    this.withDate = false,
    this.dateStrokeWidth,
    this.dateColor,
  });

  final Uint8List bytes;
  final bool withDate;
  final double? dateStrokeWidth;
  final Color? dateColor;
}

/// وضع عمل Portrait للصادر: قلم + توقيع + تصديق / عودة للمختص (مكاتبة واحدة).
/// بدون تقليب حر بين المكاتبات وبدون إرسال مجمع — القرار لكل مكاتبة ثم sync.
class DocumentFullscreenWorkPageSader extends StatefulWidget {
  const DocumentFullscreenWorkPageSader({
    super.key,
    required this.controller,
  });

  final DocumentDetailsControllerSader controller;

  @override
  State<DocumentFullscreenWorkPageSader> createState() =>
      _DocumentFullscreenWorkPageSaderState();
}

class _DocumentFullscreenWorkPageSaderState
    extends State<DocumentFullscreenWorkPageSader> {
  /// سُمك القلم على الشاشة — يُحمَّل من آخر قيمة محفوظة (افتراضي 2).
  static const double _defaultPenScreenWidth = 2.0;
  double _penScreenWidth = _defaultPenScreenWidth;
  static const double _verticalPageRailWidth = 36.0;
  /// مسافة أدنى بين نقطتين على الشاشة — أصغر = أنعم (مثل الوضع العادي).
  static const double _minScreenPointSpacing = 0.5;

  final PdfViewerController _pdfController = PdfViewerController();
  final GlobalKey _pdfAreaKey = GlobalKey();
  final SqlDb _db = SqlDb();
  final MyServices _myServices = Get.find<MyServices>();

  /// الخط الحالي بإحداثيات الشاشة — بدون setState في كل حركة.
  final ValueNotifier<List<Offset>> _currentLocalNotifier =
      ValueNotifier<List<Offset>>(const []);

  Uint8List? _pdfBytes;
  Size? _pdfPageSize;
  Rect _pageContentRect = Rect.zero;

  int _currentPage = 1;
  int _pageCount = 0;
  /// القلم مفعّل افتراضيًا عند الفتح والانتقال لمكاتبة تالية.
  bool _penMode = false;
  bool _saving = false;
  bool _loading = true;
  /// عرض مرفق أو الأصلي بدل النسخة المعتمدة للعمل.
  bool _viewingAlternateFile = false;
  String? _alternateFileLabel;
  String? _openedAttachmentPath;
  List<Map<dynamic, dynamic>> _attachments = [];
  /// زوم عارض الـ PDF — السوايپ بين المكاتبات يشتغل فقط عند الزوم الافتراضي (1.0).
  double _zoomLevel = 1.0;

  /// توقيع محفوظ بانتظار التثبيت على الصفحة الحالية.
  Uint8List? _signatureBytes;
  bool _signatureWithDate = false;
  double? _signatureDateStrokeWidth;
  Color? _signatureDateColor;
  int? _signaturePageNumber;
  final ValueNotifier<Offset?> _signaturePosNotifier =
      ValueNotifier<Offset?>(null);
  Size _signatureDisplaySize = const Size(140, 70);
  int? _signaturePointer;

  /// تتبّع سوايپ رأسي للصفحات عبر Listener (لا يتعارض مع pinch الزوم).
  /// لا يوجد تقليب بين المكاتبات في الصادر — قرار كل مكاتبة منفصل.
  int _pointerCount = 0;
  int? _swipePointer;
  Offset? _swipeStart;
  Offset _swipeLast = Offset.zero;
  DateTime? _swipeStartAt;
  int? _railPointer;
  Offset? _railSwipeStart;
  Offset _railSwipeLast = Offset.zero;
  DateTime? _railSwipeStartAt;

  static const double _defaultZoom = 1.0;
  static const double _zoomEpsilon = 0.05;

  bool get _isDefaultZoom => (_zoomLevel - _defaultZoom).abs() < _zoomEpsilon;

  /// تقليب الصفحات يدويًا (التالي تحت / السابق فوق) عند الزوم الافتراضي.
  bool get _canSwipePages =>
      !_saving &&
      !_loading &&
      _pdfBytes != null &&
      _isDefaultZoom &&
      _signaturePointer == null;

  bool get _isApproved {
    final doc = _currentDoc;
    return doc != null && doc.isConfirmed == 2;
  }

  /// أرشيف الصادر — عرض فقط: لا أزرار قلم/توقيع/تصديق إطلاقًا.
  bool get _isReadOnlyScope => widget.controller.isReadOnly;

  bool get _canReturnToSpecialist =>
      !_isReadOnlyScope && !_isApproved && !_viewingAlternateFile;

  bool get _canEditPdf =>
      !_isReadOnlyScope && !_isApproved && !_viewingAlternateFile;

  String get _filesTable => widget.controller.filesTable;
  String get _documentsTable =>
      SaderInboxScope.fromSource(widget.controller.inboxSource).documentsTable;

  /// جهة التصديق المختارة (top_levels).
  String? _selectedTopLevelId;

  final List<_PdfStroke> _strokes = [];
  int? _activePointer;
  /// نسخة معروضة من الخطوط المكتملة بإحداثيات الشاشة (للرسم السريع).
  List<_ScreenStroke> _screenStrokes = [];

  String get _documentId {
    if (widget.controller.documents.isEmpty) return '';
    final idx = widget.controller.currentDocumentIndex.value;
    if (idx < 0 || idx >= widget.controller.documents.length) return '';
    return widget.controller.documents[idx].documentId;
  }

  DocumentModelSader? get _currentDoc {
    if (widget.controller.documents.isEmpty) return null;
    final idx = widget.controller.currentDocumentIndex.value;
    if (idx < 0 || idx >= widget.controller.documents.length) return null;
    return widget.controller.documents[idx];
  }

  bool get _hasUnsavedEdits =>
      _strokes.isNotEmpty ||
      _currentLocalNotifier.value.isNotEmpty ||
      _signatureBytes != null;

  @override
  void initState() {
    super.initState();
    _loadPenStrokeWidth();
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.portraitUp,
    ]);
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadCurrentPdf());
  }

  void _loadPenStrokeWidth() {
    final prefs = _myServices.sharedPreferences;
    final saved = prefs.getDouble('pen_stroke_width') ??
        prefs.getDouble('sader_pen_stroke_width');
    if (saved != null) {
      _penScreenWidth = saved.clamp(0.5, 10.0);
    }
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations(const [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    _currentLocalNotifier.dispose();
    _signaturePosNotifier.dispose();
    _pdfController.dispose();
    super.dispose();
  }

  Future<void> _loadCurrentPdf() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _strokes.clear();
      _screenStrokes = [];
      _currentLocalNotifier.value = const [];
      _penMode = !_isReadOnlyScope;
      _pdfBytes = null;
      _pageContentRect = Rect.zero;
      _zoomLevel = _defaultZoom;
      _viewingAlternateFile = false;
      _alternateFileLabel = null;
      _openedAttachmentPath = null;
      _signatureBytes = null;
      _signaturePageNumber = null;
      _signaturePosNotifier.value = null;
      _selectedTopLevelId = null;
      _pointerCount = 0;
      _swipePointer = null;
      _swipeStart = null;
      _swipeStartAt = null;
      _railPointer = null;
      _railSwipeStart = null;
      _railSwipeStartAt = null;
    });

    try {
      await widget.controller.loadAttachments();
      _attachments =
          List<Map<dynamic, dynamic>>.from(widget.controller.relatedAttachments);
      if (widget.controller.mainDocument.isEmpty) {
        if (mounted) {
          setState(() => _loading = false);
          showStatusSnackbar('خطأ', 'لا يوجد ملف رئيسي', isSuccess: false);
        }
        return;
      }

      final filePath =
          widget.controller.mainDocument.first['file_path']?.toString() ?? '';
      await _applyPdfFile(filePath, alternate: false);
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        showStatusSnackbar('خطأ', 'تعذر تحميل المكاتبة', isSuccess: false);
      }
    }
  }

  Future<void> _applyPdfFile(
    String filePath, {
    required bool alternate,
    String? label,
  }) async {
    final file = File(filePath);
    if (!await file.exists()) {
      if (mounted) {
        setState(() => _loading = false);
        showStatusSnackbar('خطأ', 'الملف PDF غير موجود', isSuccess: false);
      }
      return;
    }

    final bytes = await file.readAsBytes();
    if (!alternate) {
      widget.controller.pdffi = file;
    }

    Size? pageSize;
    var pageCount = 0;
    try {
      final doc = pdf.PdfDocument(inputBytes: bytes);
      pageCount = doc.pages.count;
      if (pageCount > 0) {
        pageSize = doc.pages[0].size;
      }
      doc.dispose();
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _pdfBytes = Uint8List.fromList(bytes);
      _pdfPageSize = pageSize;
      _pageCount = pageCount;
      _currentPage = 1;
      _loading = false;
      _viewingAlternateFile = alternate;
      _alternateFileLabel = label;
      if (alternate) {
        _penMode = false;
        _strokes.clear();
        _screenStrokes = [];
        _signatureBytes = null;
        _signaturePageNumber = null;
        _signaturePosNotifier.value = null;
        _currentLocalNotifier.value = const [];
      } else {
        _penMode = !_isReadOnlyScope;
        _openedAttachmentPath = null;
      }
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        _pdfController.jumpToPage(1);
        _pdfController.zoomLevel = _defaultZoom;
      } catch (_) {}
      _refreshPageGeometry();
    });
  }

  /// أيقونة المكاتبة: لو على مرفق/عرض بديل → رجوع لملف العمل، وإلا → فتح المكاتبة.
  Future<void> _onMainPdfIconTap() async {
    if (_saving || _loading) return;
    if (_viewingAlternateFile) {
      await _backToWorkFile();
      return;
    }
    await _openOriginal();
  }

  Future<void> _openOriginal() async {
    if (_saving || _loading) return;
    if (!await _autosaveEditsIfNeeded(syncContext: 'فتح المكاتبة fullscreen')) {
      return;
    }

    final docId = _documentId;
    if (docId.isEmpty) return;
    setState(() => _loading = true);
    final escaped = docId.replaceAll("'", "''");
    final rows = await _db.readData(
      "SELECT * FROM $_filesTable "
      "WHERE document_id = '$escaped' AND file_type = '0' LIMIT 1",
    );
    if (rows.isEmpty) {
      if (mounted) {
        setState(() => _loading = false);
        showStatusSnackbar('تنبيه', 'لا يوجد ملف مكاتبة محفوظ', isSuccess: false);
      }
      return;
    }
    final pathStr = rows.first['file_path']?.toString() ?? '';
    setState(() => _openedAttachmentPath = null);
    await _applyPdfFile(pathStr, alternate: true, label: 'المكاتبة');
  }

  Future<void> _backToWorkFile() async {
    if (_saving) return;
    setState(() => _loading = true);
    await widget.controller.loadAttachments();
    _attachments =
        List<Map<dynamic, dynamic>>.from(widget.controller.relatedAttachments);
    if (widget.controller.mainDocument.isEmpty) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final filePath =
        widget.controller.mainDocument.first['file_path']?.toString() ?? '';
    await _applyPdfFile(filePath, alternate: false);
  }

  Future<void> _openAttachment(Map<dynamic, dynamic> file) async {
    if (_saving || _loading) return;
    final filePath = file['file_path']?.toString() ?? '';
    if (filePath.isEmpty) return;

    final ext = resolveAttachmentExtension(
      storedExt: file['file_extention']?.toString(),
      filePath: filePath,
    );
    final fileName = attachmentDisplayName(
      fileName: file['file_name']?.toString(),
      filePath: filePath,
    );

    if (isOfficeExtension(ext)) {
      showOpenOfficeFileDialog(
        filePath: filePath,
        fileName: fileName,
        fileExtension: ext,
      );
      return;
    }

    if (ext != 'pdf') {
      await openFileWithSystemEditor(filePath);
      return;
    }

    if (!await _autosaveEditsIfNeeded(syncContext: 'فتح مرفق fullscreen')) {
      return;
    }
    if (!mounted) return;
    final attIdx = _attachments.indexWhere(
      (f) => (f['file_path']?.toString() ?? '') == filePath,
    );
    final attLabel = 'مرفق ${attIdx >= 0 ? attIdx + 1 : 1}';
    setState(() {
      _loading = true;
      _openedAttachmentPath = filePath;
    });
    await _applyPdfFile(filePath, alternate: true, label: attLabel);
  }

  Future<void> _showMoreAttachmentsSheet(
    List<Map<dynamic, dynamic>> more,
  ) async {
    if (more.isEmpty) return;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: _FsTheme.panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'باقي المرفقات',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.45,
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: more.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 1, color: Colors.white12),
                  itemBuilder: (_, i) {
                    final row = more[i];
                    final filePath = row['file_path']?.toString() ?? '';
                    final start = _attachments.length - more.length;
                    final label = 'مرفق ${start + i + 1}';
                    final ext = resolveAttachmentExtension(
                      storedExt: row['file_extention']?.toString(),
                      filePath: filePath,
                    );
                    return ListTile(
                      leading: Image.asset(
                        getLeadingImage(filePath.isNotEmpty ? filePath : ext),
                        width: 32,
                        height: 32,
                      ),
                      title: Text(
                        label,
                        style: const TextStyle(color: Colors.white),
                      ),
                      onTap: () {
                        Navigator.pop(ctx);
                        _openAttachment(row);
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  Future<void> _pickSavedSignature() async {
    if (!_canEditPdf || _saving) return;

    final ctrl = Get.isRegistered<ImportSignaturesController>()
        ? Get.find<ImportSignaturesController>()
        : Get.put(ImportSignaturesController());
    await ctrl.loadExistingSignatures();
    final signatures = ctrl.existingSignatures
        .where((s) => s.signaturePath.isNotEmpty)
        .toList();
    if (!mounted) return;

    final selected = await showModalBottomSheet<Object?>(
      context: context,
      backgroundColor: _FsTheme.panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'اختر توقيعًا أو أضف جديدًا',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              SizedBox(
                height: 130,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  itemCount: signatures.length + 1,
                  separatorBuilder: (_, __) => const SizedBox(width: 10),
                  itemBuilder: (_, i) {
                    if (i == 0) {
                      return InkWell(
                        onTap: () => Navigator.pop(ctx, '__new__'),
                        child: Container(
                          width: 110,
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: _FsTheme.accent.withValues(alpha: 0.25),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _FsTheme.accent),
                          ),
                          child: const Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.add, color: Colors.white, size: 32),
                              SizedBox(height: 6),
                              Text(
                                'إضافة توقيع',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }
                    final s = signatures[i - 1];
                    return InkWell(
                      onTap: () => Navigator.pop(ctx, s),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: 140,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: Colors.white10,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: Colors.white24),
                            ),
                            child: Column(
                              children: [
                                Expanded(
                                  child: Image.file(
                                    File(s.signaturePath),
                                    fit: BoxFit.contain,
                                    errorBuilder: (_, __, ___) => const Icon(
                                      Icons.broken_image,
                                      color: Colors.white54,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  s.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white70,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (s.withDate)
                            signatureWithDateCardBadge(
                              backgroundColor: _FsTheme.accent,
                              fontSize: 9,
                              maxWidth: 130,
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        );
      },
    );

    if (!mounted || selected == null) return;

    if (selected == '__new__') {
      await _createNewSignatureAndPlace(ctrl);
      return;
    }

    if (selected is! sig_model.Signature) return;
    final file = File(selected.signaturePath);
    if (!await file.exists()) {
      showStatusSnackbar('خطأ', 'ملف التوقيع غير موجود', isSuccess: false);
      return;
    }
    final bytes = await file.readAsBytes();
    if (selected.id != null) {
      ctrl.lastChosenSignatureSader.value = selected;
    }
    _placeSignatureBytes(
      bytes,
      withDate: selected.withDate,
      dateStrokeWidth: selected.dateStrokeWidth,
      dateColor: _colorFromSignatureHex(selected.color),
    );
  }

  Color? _colorFromSignatureHex(String? hex) {
    if (hex == null || hex.isEmpty) return null;
    try {
      final normalized = hex.length <= 6 ? 'FF$hex' : hex;
      return Color(int.parse(normalized, radix: 16));
    } catch (_) {
      return null;
    }
  }

  String? _currentMgrLevel() {
    String? normalize(String? raw) {
      if (raw == null) return null;
      var text = raw.trim();
      if (text.endsWith('.0')) text = text.substring(0, text.length - 2);
      if (text == '1' || text == '2') return text;
      return null;
    }

    final services =
        Get.isRegistered<MyServices>() ? Get.find<MyServices>() : null;
    if (services != null) {
      final fromPrefs =
          normalize(services.sharedPreferences.getString('mgr_level'));
      if (fromPrefs != null) return fromPrefs;

      final loginUserJson = services.sharedPreferences.getString('login_user');
      if (loginUserJson != null && loginUserJson.isNotEmpty) {
        try {
          final loginUser =
              Map<String, dynamic>.from(jsonDecode(loginUserJson) as Map);
          final lvl = normalize(
            '${loginUser['mgr_level'] ?? loginUser['MGR_LEVEL'] ?? ''}',
          );
          if (lvl != null) return lvl;
        } catch (_) {}
      }

      final userDataJson = services.sharedPreferences.getString('user_data');
      if (userDataJson != null && userDataJson.isNotEmpty) {
        try {
          final userData =
              Map<String, dynamic>.from(jsonDecode(userDataJson) as Map);
          final lvl = normalize(
            '${userData['mgr_level'] ?? userData['MGR_LEVEL'] ?? ''}',
          );
          if (lvl != null) return lvl;
        } catch (_) {}
      }
    }

    if (Get.isRegistered<MainPageController>()) {
      final lvl = normalize(Get.find<MainPageController>().mgrLevel);
      if (lvl != null) return lvl;
    }

    return null;
  }

  Color get _defaultPenStrokeColor {
    final lvl = _currentMgrLevel();
    if (lvl == '2' || lvl == '2.0') return AppColor.pdfBurnGreen;
    if (lvl == '1' || lvl == '1.0') return _FsTheme.danger;
    return AppColor.pdfBurnBlue;
  }

  Future<void> _createNewSignatureAndPlace(
    ImportSignaturesController ctrl,
  ) async {
    final draft = await _showDrawNewSignatureDialog();
    if (draft == null || draft.bytes.isEmpty || !mounted) return;

    try {
      final appDir = Directory('/storage/emulated/0/Download');
      final imagesDir = Directory('${appDir.path}/Images');
      if (!await imagesDir.exists()) {
        await imagesDir.create(recursive: true);
      }
      final fileName = 'توقيع_${DateTime.now().millisecondsSinceEpoch}.png';
      final file = File('${imagesDir.path}/$fileName');
      await file.writeAsBytes(draft.bytes);

      final lvl = _currentMgrLevel();
      final color = (lvl == '2' || lvl == '2.0')
          ? Colors.black
          : ((lvl == '1' || lvl == '1.0')
              ? AppColor.pdfBurnRed
              : AppColor.pdfBurnBlue);
      await ctrl.addSignature(
        name: 'توقيع',
        signaturePath: file.path,
        color: color.value.toRadixString(16).substring(2),
        withDate: draft.withDate,
        dateStrokeWidth: draft.withDate ? draft.dateStrokeWidth : null,
      );

      if (ctrl.existingSignatures.isNotEmpty) {
        ctrl.lastChosenSignatureSader.value = ctrl.existingSignatures.first;
      }

      if (!mounted) return;
      _placeSignatureBytes(
        draft.bytes,
        withDate: draft.withDate,
        dateStrokeWidth: draft.dateStrokeWidth,
        dateColor: draft.dateColor ?? color,
      );
      showStatusSnackbar('تم', 'تم حفظ التوقيع وإضافته للمكاتبة', isSuccess: true);
    } catch (e) {
      showStatusSnackbar('خطأ', 'تعذر حفظ التوقيع الجديد', isSuccess: false);
    }
  }

  Future<_SignatureDraft?> _showDrawNewSignatureDialog() async {
    final lvl = _currentMgrLevel();
    final defaultColor = (lvl == '2' || lvl == '2.0')
        ? Colors.black
        : ((lvl == '1' || lvl == '1.0')
            ? AppColor.pdfBurnRed
            : AppColor.pdfBurnBlue);
    final pad = SignatureController(
      penStrokeWidth: 10,
      penColor: defaultColor,
      exportBackgroundColor: Colors.transparent,
    );
    Uint8List? signatureImageBg;
    var attachDateWithDate = false;

    final result = await showDialog<_SignatureDraft>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: StatefulBuilder(
            builder: (context, setDialogState) {
              Future<Uint8List?> buildCurrentSignatureBytes() async {
                if (signatureImageBg == null && pad.isEmpty) return null;
                if (signatureImageBg != null && pad.isEmpty) return signatureImageBg;

                final drawnBytes = await pad.toPngBytes();
                if (drawnBytes == null || drawnBytes.isEmpty) return signatureImageBg;
                if (signatureImageBg == null) return drawnBytes;

                return mergeTransparentSignatureLayers(
                  backgroundBytes: signatureImageBg!,
                  overlayBytes: drawnBytes,
                  width: MediaQuery.of(dialogCtx).size.width.round(),
                  height: (MediaQuery.of(dialogCtx).size.height * 0.4).round(),
                );
              }

              return AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            titlePadding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
            title: Row(
              children: [
                const Expanded(
                  child: Text(
                    'إضافة توقيع جديد',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                ),
                IconButton(
                  tooltip: 'إغلاق',
                  onPressed: () => Navigator.of(dialogCtx).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            content: SizedBox(
              width: MediaQuery.of(dialogCtx).size.width * 0.85,
              height: MediaQuery.of(dialogCtx).size.height * 0.4,
              child: Column(
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.grey.shade300),
                        borderRadius: BorderRadius.circular(8),
                        color: Colors.white,
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (signatureImageBg != null)
                              Image.memory(signatureImageBg!, fit: BoxFit.contain),
                            Signature(
                              controller: pad,
                              backgroundColor: Colors.transparent,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  CheckboxListTile(
                    value: attachDateWithDate,
                    onChanged: (value) {
                      setDialogState(() {
                        attachDateWithDate = value ?? false;
                      });
                    },
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    title: const Text(
                      'إرفاق تاريخ اليوم عند التثبيت',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: attachDateWithDate
                        ? const Text(
                            'سيظهر تاريخ اليوم على الورقة فقط',
                            style: TextStyle(fontSize: 12),
                          )
                        : null,
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => setDialogState(() {
                            signatureImageBg = null;
                            pad.clear();
                          }),
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('مسح'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: pad.undo,
                          icon: const Icon(Icons.undo),
                          label: const Text('تراجع'),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColor.primaryColor,
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  final data = await buildCurrentSignatureBytes();
                  if (data == null || data.isEmpty) {
                    showStatusSnackbar(
                      'تنبيه',
                      'الرجاء رسم التوقيع أولاً',
                      isSuccess: false,
                    );
                    return;
                  }
                  if (dialogCtx.mounted) {
                    Navigator.of(dialogCtx).pop(
                      _SignatureDraft(
                        data,
                        withDate: attachDateWithDate,
                        dateStrokeWidth:
                            attachDateWithDate ? pad.penStrokeWidth : null,
                        dateColor:
                            attachDateWithDate ? pad.penColor : null,
                      ),
                    );
                  }
                },
                child: const Text('حفظ واستخدام'),
              ),
            ],
              );
            },
          ),
        );
      },
    );

    pad.dispose();
    return result;
  }

  void _placeSignatureBytes(
    Uint8List bytes, {
    bool withDate = false,
    double? dateStrokeWidth,
    Color? dateColor,
  }) {
    if (!mounted) return;
    final start = _pageContentRect.width > 0
        ? Offset(
            _pageContentRect.left +
                (_pageContentRect.width -
                        (_pageContentRect.width * 0.28).clamp(100.0, 200.0)) /
                    2,
            _pageContentRect.top + _pageContentRect.height * 0.55,
          )
        : const Offset(80, 200);
    final w = _pageContentRect.width > 0
        ? (_pageContentRect.width * 0.28).clamp(100.0, 200.0)
        : 140.0;
    setState(() {
      _signatureBytes = bytes;
      _signatureWithDate = withDate;
      _signatureDateStrokeWidth =
          withDate ? resolveSignatureDateStrokeWidth(dateStrokeWidth) : null;
      _signatureDateColor = withDate ? dateColor : null;
      _signaturePageNumber = _currentPage < 1 ? 1 : _currentPage;
      _penMode = false;
      _signatureDisplaySize = signatureOnScreenDisplaySize(
        width: w,
        withDate: withDate,
        dateStrokeWidth: dateStrokeWidth,
      );
    });
    _signaturePosNotifier.value = start;
  }

  void _clearPendingSignature() {
    setState(() {
      _signatureBytes = null;
      _signatureWithDate = false;
      _signatureDateStrokeWidth = null;
      _signatureDateColor = null;
      _signaturePageNumber = null;
    });
    _signaturePosNotifier.value = null;
    _signaturePointer = null;
  }

  void _goToPage(int page) {
    if (_pageCount <= 0) return;
    final target = page.clamp(1, _pageCount);
    if (target == _currentPage) return;
    _currentLocalNotifier.value = const [];
    try {
      _pdfController.jumpToPage(target);
    } catch (_) {}
    setState(() => _currentPage = target);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshPageGeometry();
    });
  }

  /// التالي تحت (سحب لأعلى) — السابق فوق (سحب لأسفل).
  void _goToNextPageBySwipe() {
    if (!_canSwipePages || _penMode) return;
    _goToPage(_currentPage + 1);
  }

  void _goToPrevPageBySwipe() {
    if (!_canSwipePages || _penMode) return;
    _goToPage(_currentPage - 1);
  }

  void _resetSwipeTracking() {
    _swipePointer = null;
    _swipeStart = null;
    _swipeStartAt = null;
  }

  void _resetRailSwipeTracking() {
    _railPointer = null;
    _railSwipeStart = null;
    _railSwipeStartAt = null;
  }

  void _onPdfPointerDown(PointerDownEvent e) {
    _pointerCount++;
    if (_penMode || _saving || _loading || !_isDefaultZoom) {
      _resetSwipeTracking();
      return;
    }
    if (_pointerCount > 1) {
      _resetSwipeTracking();
      return;
    }
    _swipePointer = e.pointer;
    _swipeStart = e.localPosition;
    _swipeLast = e.localPosition;
    _swipeStartAt = DateTime.now();
  }

  void _onPdfPointerMove(PointerMoveEvent e) {
    if (_swipePointer != e.pointer) return;
    _swipeLast = e.localPosition;
  }

  void _onPdfPointerUp(PointerUpEvent e) {
    if (_pointerCount > 0) _pointerCount--;
    if (_swipePointer != e.pointer) return;
    final start = _swipeStart;
    final startedAt = _swipeStartAt;
    final end = _swipeLast;
    _resetSwipeTracking();
    if (start == null || startedAt == null) return;
    if (_penMode || !_isDefaultZoom || _signaturePointer != null) return;
    if (_pointerCount > 0) return;

    final delta = end - start;
    final ms =
        DateTime.now().difference(startedAt).inMilliseconds.clamp(16, 2500);
    final velocity = Offset(
      delta.dx * 1000 / ms,
      delta.dy * 1000 / ms,
    );
    _handleSwipeFromDelta(delta, velocity);
  }

  void _onPdfPointerCancel(PointerCancelEvent e) {
    if (_pointerCount > 0) _pointerCount--;
    if (_swipePointer == e.pointer) {
      _resetSwipeTracking();
    }
  }

  void _onRailPointerDown(PointerDownEvent e) {
    if (_saving || _loading || !_isDefaultZoom || _signaturePointer != null) {
      _resetRailSwipeTracking();
      return;
    }
    _railPointer = e.pointer;
    _railSwipeStart = e.localPosition;
    _railSwipeLast = e.localPosition;
    _railSwipeStartAt = DateTime.now();
  }

  void _onRailPointerMove(PointerMoveEvent e) {
    if (_railPointer != e.pointer) return;
    _railSwipeLast = e.localPosition;
  }

  void _onRailPointerUp(PointerUpEvent e) {
    if (_railPointer != e.pointer) return;
    final start = _railSwipeStart;
    final startedAt = _railSwipeStartAt;
    final end = _railSwipeLast;
    _resetRailSwipeTracking();
    if (start == null || startedAt == null) return;
    if (_saving || _loading || !_isDefaultZoom || _signaturePointer != null) {
      return;
    }

    final delta = end - start;
    final ms =
        DateTime.now().difference(startedAt).inMilliseconds.clamp(16, 2500);
    final velocity = Offset(
      delta.dx * 1000 / ms,
      delta.dy * 1000 / ms,
    );
    _handleRailSwipeFromDelta(delta, velocity);
  }

  void _onRailPointerCancel(PointerCancelEvent e) {
    if (_railPointer == e.pointer) {
      _resetRailSwipeTracking();
    }
  }

  void _handleRailSwipeFromDelta(Offset delta, Offset velocity) {
    if (_saving || _loading || !_isDefaultZoom || _signaturePointer != null) {
      return;
    }

    final absDx = delta.dx.abs();
    final absDy = delta.dy.abs();
    final speedDy = velocity.dy.abs();
    const minDistance = 40.0;
    const minSpeed = 90.0;

    final vertical = absDy > absDx * 1.2 &&
        (absDy >= minDistance || speedDy >= minSpeed);

    if (!vertical || !_canSwipePages) return;
    if (delta.dy < 0) {
      _goToPage(_currentPage + 1);
    } else {
      _goToPage(_currentPage - 1);
    }
  }

  /// سوايپ رأسي فقط لتقليب صفحات نفس المكاتبة — بدون تقليب بين المكاتبات.
  void _handleSwipeFromDelta(Offset delta, Offset velocity) {
    if (_penMode || _saving || _loading) return;
    if (!_isDefaultZoom || _signaturePointer != null) return;

    final absDx = delta.dx.abs();
    final absDy = delta.dy.abs();
    final speedDy = velocity.dy.abs();
    const minDistance = 48.0;
    const minSpeed = 100.0;

    final vertical = absDy > absDx * 1.2 &&
        (absDy >= minDistance || speedDy >= minSpeed);

    if (!vertical) return;
    if (!_canSwipePages) return;
    if (delta.dy < 0) {
      _goToNextPageBySwipe();
    } else {
      _goToPrevPageBySwipe();
    }
  }

  void _refreshPageGeometry() {
    if (_pdfPageSize == null) return;
    final box = _pdfAreaKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;

    final area = box.size;
    final aspect = _pdfPageSize!.width / _pdfPageSize!.height;
    var w = area.width;
    var h = w / aspect;
    if (h > area.height) {
      h = area.height;
      w = h * aspect;
    }
    final left = (area.width - w) / 2.0;
    final top = (area.height - h) / 2.0;
    final next = Rect.fromLTWH(left, top, w, h);
    if (next != _pageContentRect && mounted) {
      setState(() => _pageContentRect = next);
    } else {
      _pageContentRect = next;
    }
  }

  Offset _localToPdfClamped(Offset local) {
    if (_pageContentRect.width <= 0 ||
        _pageContentRect.height <= 0 ||
        _pdfPageSize == null) {
      return Offset.zero;
    }
    final rx = ((local.dx - _pageContentRect.left) / _pageContentRect.width)
        .clamp(0.0, 1.0);
    final ry = ((local.dy - _pageContentRect.top) / _pageContentRect.height)
        .clamp(0.0, 1.0);
    return Offset(rx * _pdfPageSize!.width, ry * _pdfPageSize!.height);
  }

  Offset _clampLocalToPage(Offset local) {
    return Offset(
      local.dx.clamp(_pageContentRect.left, _pageContentRect.right),
      local.dy.clamp(_pageContentRect.top, _pageContentRect.bottom),
    );
  }

  double get _pdfStrokeWidth {
    if (_pageContentRect.width <= 0 || _pdfPageSize == null) {
      return _penScreenWidth;
    }
    return _penScreenWidth * (_pdfPageSize!.width / _pageContentRect.width);
  }

  void _onPointerDown(PointerDownEvent e) {
    if (!_penMode || _saving || !_canEditPdf) return;
    if (_activePointer != null) return;
    if (_pageContentRect.width <= 0) return;
    if (!_pageContentRect.inflate(4).contains(e.localPosition)) return;
    _activePointer = e.pointer;
    final pt = _clampLocalToPage(e.localPosition);
    // بدون setState — ValueNotifier فقط لإعادة رسم طبقة القلم
    _currentLocalNotifier.value = [pt];
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (!_penMode || _activePointer != e.pointer) return;
    final pt = _clampLocalToPage(e.localPosition);
    final points = _currentLocalNotifier.value;
    if (points.isNotEmpty &&
        (pt - points.last).distance < _minScreenPointSpacing) {
      return;
    }
    _currentLocalNotifier.value = [...points, pt];
  }

  void _onPointerUp(PointerUpEvent e) {
    if (_activePointer != e.pointer) return;
    _activePointer = null;
    var localPts = List<Offset>.from(_currentLocalNotifier.value);
    _currentLocalNotifier.value = const [];
    if (localPts.isEmpty) return;
    if (localPts.length == 1) localPts.add(localPts.first);
    localPts = StrokeRendering.densifyPoints(
      localPts,
      minSpacing: _minScreenPointSpacing,
    );

    final pdfPts = localPts.map(_localToPdfClamped).toList();
    final color = _defaultPenStrokeColor;
    final page = _currentPage < 1 ? 1 : _currentPage;
    setState(() {
      _strokes.add(_PdfStroke(
        pdfPoints: pdfPts,
        color: color,
        pdfStrokeWidth: _pdfStrokeWidth,
        pageNumber: page,
      ));
      _screenStrokes = [
        ..._screenStrokes,
        _ScreenStroke(
          localPoints: localPts,
          color: color,
          strokeWidth: _penScreenWidth,
          pageNumber: page,
        ),
      ];
    });
  }

  void _onPointerCancel(PointerCancelEvent e) {
    if (_activePointer != e.pointer) return;
    _activePointer = null;
    _currentLocalNotifier.value = const [];
  }

  void _undoStroke() {
    final page = _currentPage < 1 ? 1 : _currentPage;
    final strokeIdx = _strokes.lastIndexWhere((s) => s.pageNumber == page);
    if (strokeIdx < 0) return;
    setState(() {
      _strokes.removeAt(strokeIdx);
      final screenIdx =
          _screenStrokes.lastIndexWhere((s) => s.pageNumber == page);
      if (screenIdx >= 0) {
        _screenStrokes = List<_ScreenStroke>.from(_screenStrokes)
          ..removeAt(screenIdx);
      }
    });
  }

  void _clearStrokes() {
    _currentLocalNotifier.value = const [];
    setState(() {
      _strokes.clear();
      _screenStrokes = [];
    });
  }

  /// حفظ محلي للتعديلات قبل فتح مرفق/المكاتبة — بدون مزامنة.
  Future<bool> _autosaveEditsIfNeeded({String syncContext = 'حفظ محلي fullscreen'}) async {
    if (!_hasUnsavedEdits) return true;
    if (!_canEditPdf) {
      _currentLocalNotifier.value = const [];
      if (mounted) {
        setState(() {
          _strokes.clear();
          _screenStrokes = [];
          _signatureBytes = null;
          _signaturePageNumber = null;
          _signaturePosNotifier.value = null;
        });
      }
      return true;
    }

    setState(() => _saving = true);
    final ok = await _burnStrokesToPdf();
    if (!mounted) return ok;
    setState(() => _saving = false);

    if (!ok) {
      showStatusSnackbar('خطأ', 'فشل الحفظ التلقائي', isSuccess: false);
      return false;
    }
    return true;
  }

  String _normalizeTopLevelId(dynamic raw) {
    if (raw == null) return '';
    if (raw is num) {
      final n = raw;
      if (n == n.roundToDouble()) return n.toInt().toString();
      return n.toString();
    }
    final s = raw.toString().trim();
    if (s.endsWith('.0')) {
      final withoutSuffix = s.substring(0, s.length - 2);
      if (int.tryParse(withoutSuffix) != null) return withoutSuffix;
    }
    return s;
  }

  List<Map<String, dynamic>> _dedupeTopLevels(List<Map<String, dynamic>> data) {
    final seen = <String>{};
    final out = <Map<String, dynamic>>[];
    for (final row in data) {
      final id = _normalizeTopLevelId(row['civ_id_card_no']);
      if (id.isEmpty || seen.contains(id)) continue;
      seen.add(id);
      out.add(row);
    }
    return out;
  }

  Future<bool> _ensureTopLevelSelected() async {
    final data = await _db.readData('SELECT * FROM top_levels');
    final previewLevels = _dedupeTopLevels(List<Map<String, dynamic>>.from(data));
    debugPrint('═══════════════════════════════════════════════════════');
    debugPrint(
      '👑 [TOP-LEVELS][SADER-FULLSCREEN-SAVE] عدد الأشخاص الظاهرين في المستوى الأعلى: ${previewLevels.length}',
    );
    for (var i = 0; i < previewLevels.length; i++) {
      final row = previewLevels[i];
      debugPrint(
        '   ${i + 1}. ${row['off_name'] ?? ''} (civ_id_card_no=${row['civ_id_card_no'] ?? ''})',
      );
    }
    debugPrint('═══════════════════════════════════════════════════════');
    if (data.isEmpty) {
      showStatusSnackbar(
        'خطأ',
        'لا توجد مستويات أعلى. تأكد من مزامنة البيانات.',
        isSuccess: false,
      );
      return false;
    }

    final topLevels = _dedupeTopLevels(List<Map<String, dynamic>>.from(data));

    if (topLevels.length == 1) {
      _selectedTopLevelId =
          _normalizeTopLevelId(topLevels.first['civ_id_card_no']);
      try {
        final prefs = Get.isRegistered<MyServices>()
            ? Get.find<MyServices>().sharedPreferences
            : null;
        if (prefs != null &&
            _selectedTopLevelId != null &&
            _selectedTopLevelId!.isNotEmpty) {
          await prefs.setString(
            'last_selected_top_level_sader',
            _selectedTopLevelId!,
          );
        }
      } catch (_) {}
      return _selectedTopLevelId != null && _selectedTopLevelId!.isNotEmpty;
    }

    final picked = await _showTopLevelPickerDialog(topLevels);
    if (picked == null) return false;

    _selectedTopLevelId = _normalizeTopLevelId(picked['civ_id_card_no']);
    try {
      final prefs = Get.isRegistered<MyServices>()
          ? Get.find<MyServices>().sharedPreferences
          : null;
      if (prefs != null &&
          _selectedTopLevelId != null &&
          _selectedTopLevelId!.isNotEmpty) {
        await prefs.setString(
          'last_selected_top_level_sader',
          _selectedTopLevelId!,
        );
      }
    } catch (_) {}
    return _selectedTopLevelId != null && _selectedTopLevelId!.isNotEmpty;
  }

  Future<Map<String, dynamic>?> _showTopLevelPickerDialog(
    List<Map<String, dynamic>> topLevels,
  ) async {
    final levels = _dedupeTopLevels(topLevels);
    String? pickedId = _normalizeTopLevelId(_selectedTopLevelId);
    final ids = levels
        .map((r) => _normalizeTopLevelId(r['civ_id_card_no']))
        .toSet();
    if (pickedId.isEmpty || !ids.contains(pickedId)) {
      try {
        final prefs = Get.isRegistered<MyServices>()
            ? Get.find<MyServices>().sharedPreferences
            : null;
        final savedId = _normalizeTopLevelId(
          prefs?.getString('last_selected_top_level_sader'),
        );
        if (savedId.isNotEmpty && ids.contains(savedId)) {
          pickedId = savedId;
        } else if (levels.isNotEmpty) {
          pickedId = _normalizeTopLevelId(levels.first['civ_id_card_no']);
        }
      } catch (_) {
        if (levels.isNotEmpty) {
          pickedId = _normalizeTopLevelId(levels.first['civ_id_card_no']);
        }
      }
    }

    return showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text(
                'اختر المستوى الأعلى',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.bold,
                  color: AppColor.primaryColor,
                ),
              ),
              content: SizedBox(
                width: MediaQuery.of(context).size.width * 0.7,
                child: DropdownButtonFormField<String>(
                  initialValue: pickedId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'جهة التصديق',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  items: levels.map((topLevel) {
                    final id =
                        _normalizeTopLevelId(topLevel['civ_id_card_no']);
                    return DropdownMenuItem<String>(
                      value: id,
                      child: Text(
                        topLevel['off_name']?.toString() ?? id,
                        style: const TextStyle(fontSize: 14),
                      ),
                    );
                  }).toList(),
                  onChanged: (value) {
                    if (value == null) return;
                    setDialogState(() => pickedId = value);
                  },
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('إلغاء'),
                ),
                ElevatedButton(
                  onPressed: () {
                    if (pickedId == null || pickedId!.isEmpty) return;
                    final row = levels.firstWhere(
                      (r) =>
                          _normalizeTopLevelId(r['civ_id_card_no']) ==
                          pickedId,
                    );
                    Navigator.of(dialogContext).pop(row);
                  },
                  child: const Text('تأكيد'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<bool> _applyConfirmationStatus() async {
    final documentId = _documentId;
    if (documentId.isEmpty || _selectedTopLevelId == null) return false;
    final escapedId = documentId.replaceAll("'", "''");
    final top = _selectedTopLevelId!.replaceAll("'", "''");
    final exportDate =
        DateTime.now().toLocal().add(const Duration(hours: 3)).toString();

    await _db.updateData('''
      UPDATE $_documentsTable SET is_confirmed = 2, is_changed = 1,
      server_synced_at = NULL, last_modified = '$exportDate',
      top_level = '$top'
      WHERE document_id = '$escapedId'
    ''');

    final idx = widget.controller.currentDocumentIndex.value;
    widget.controller.updateDocumentConfirmationStatus(
      idx,
      2,
      topLevel: _selectedTopLevelId,
    );
    return true;
  }

  Future<bool> _applyReturnToSpecialistStatus() async {
    final documentId = _documentId;
    if (documentId.isEmpty) return false;
    final escapedId = documentId.replaceAll("'", "''");
    final exportDate =
        DateTime.now().toLocal().add(const Duration(hours: 3)).toString();

    await _db.updateData('''
      UPDATE $_documentsTable SET is_changed = 1, is_confirmed = 1,
      server_synced_at = NULL, last_modified = '$exportDate'
      WHERE document_id = '$escapedId'
    ''');

    final idx = widget.controller.currentDocumentIndex.value;
    widget.controller.updateDocumentConfirmationStatus(idx, 1);
    return true;
  }

  Future<void> _refreshSaderInboxBadges() async {
    try {
      if (Get.isRegistered<InboxControllerSader>()) {
        await Get.find<InboxControllerSader>().applyAllFilters();
      }
    } catch (_) {}
    try {
      if (Get.isRegistered<MainPageController>()) {
        await Get.find<MainPageController>().refreshBadgeCounts();
      }
    } catch (_) {}
  }

  /// تم = تصديق (مع اختيار جهة التصديق لو أكتر من واحد) ثم التالية.
  Future<void> _saveAndNext() async {
    if (_saving || !_canEditPdf) return;

    if (!_hasUnsavedEdits) {
      showStatusSnackbar(
        'تنبيه',
        'يجب إضافة توقيع أو تعديل بالقلم قبل التصديق',
        isSuccess: false,
      );
      return;
    }

    final hasTopLevel = await _ensureTopLevelSelected();
    if (!hasTopLevel) return;

    setState(() => _saving = true);
    final currentId = _documentId;
    final currentDbId = _currentDoc?.id;
    final nextBefore = currentDbId == null
        ? null
        : widget.controller.goToNextDocument(currentId: currentDbId);

    if (_hasUnsavedEdits) {
      final ok = await _burnStrokesToPdf();
      if (!ok) {
        if (mounted) setState(() => _saving = false);
        showStatusSnackbar('خطأ', 'فشل حفظ التعديلات قبل التصديق',
            isSuccess: false);
        return;
      }
    }

    final confirmed = await _applyConfirmationStatus();
    if (!confirmed) {
      if (mounted) setState(() => _saving = false);
      showStatusSnackbar('خطأ', 'فشل تسجيل التصديق', isSuccess: false);
      return;
    }

    widget.controller.enqueueSyncAfterSave(syncContext: 'تصديق fullscreen', explicitDocumentId: currentId);
    unawaited(_refreshSaderInboxBadges());

    if (currentId.isNotEmpty) {
      widget.controller.removeFromCurrentNavigationList(currentId);
    }

    if (!mounted) return;
    setState(() => _saving = false);

    if (nextBefore == null || widget.controller.documents.isEmpty) {
      showStatusSnackbar(
        'تم التصديق',
        saveSuccessMessage(isLastInList: true),
        isSuccess: true,
      );
      if (mounted) Navigator.of(context).pop(null);
      return;
    }

    showStatusSnackbar('تم التصديق', saveSuccessMessage(), isSuccess: true);

    final idx = widget.controller.documents
        .indexWhere((d) => d.documentId == nextBefore.documentId);
    if (idx >= 0) {
      widget.controller.currentDocumentIndex.value = idx;
      await _loadCurrentPdf();
    } else if (widget.controller.documents.isNotEmpty) {
      widget.controller.currentDocumentIndex.value = 0;
      await _loadCurrentPdf();
    }
  }

  Future<void> _returnToSpecialist() async {
    if (_saving || !_canReturnToSpecialist) return;

    final doc = _currentDoc;
    if (doc == null) return;

    final result = await AwesomeDialog(
      context: context,
      width: MediaQuery.of(context).size.width * 0.85,
      dialogType: DialogType.warning,
      animType: AnimType.bottomSlide,
      bodyHeaderDistance: 20,
      title: 'إعادة المكاتبة للمختص',
      desc: 'الفرع المختص: ${doc.fromDep}\nالمختص: ${doc.senderWithRank}',
      descTextStyle: const TextStyle(
        color: Colors.black,
        fontSize: 16,
        height: 1.5,
      ),
      btnCancel: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: _FsTheme.danger,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        onPressed: () => Navigator.of(context).pop('return_specialist'),
        child: const Text('عودة للمختص', style: TextStyle(color: Colors.white)),
      ),
      btnOk: ElevatedButton(
        style: ElevatedButton.styleFrom(
          backgroundColor: _FsTheme.accent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('إلغاء', style: TextStyle(color: Colors.white)),
      ),
      btnOkOnPress: () {},
    ).show();

    if (result != 'return_specialist') return;

    setState(() => _saving = true);
    final currentId = _documentId;
    final currentDbId = doc.id;
    final nextBefore = currentDbId == null
        ? null
        : widget.controller.goToNextDocument(currentId: currentDbId);

    if (_hasUnsavedEdits) {
      final ok = await _burnStrokesToPdf();
      if (!ok) {
        if (mounted) setState(() => _saving = false);
        showStatusSnackbar(
          'خطأ',
          'فشل حفظ تعديلات الملف قبل الإرسال للمختص',
          isSuccess: false,
        );
        return;
      }
    }

    await _applyReturnToSpecialistStatus();
    widget.controller.enqueueSyncAfterSave(syncContext: 'إرجاع للمختص fullscreen', explicitDocumentId: currentId);
    unawaited(_refreshSaderInboxBadges());

    if (currentId.isNotEmpty) {
      widget.controller.removeFromCurrentNavigationList(currentId);
    }

    if (!mounted) return;
    setState(() => _saving = false);

    showStatusSnackbar(
      'تم الحفظ',
      'تم حفظ المكاتبة وإعادتها للمختص',
      isSuccess: true,
    );

    if (nextBefore == null || widget.controller.documents.isEmpty) {
      if (mounted) Navigator.of(context).pop(null);
      return;
    }

    final idx = widget.controller.documents
        .indexWhere((d) => d.documentId == nextBefore.documentId);
    if (idx >= 0) {
      widget.controller.currentDocumentIndex.value = idx;
      await _loadCurrentPdf();
    } else if (widget.controller.documents.isNotEmpty) {
      widget.controller.currentDocumentIndex.value = 0;
      await _loadCurrentPdf();
    }
  }

  Future<bool> _burnStrokesToPdf() async {
    if (_pdfBytes == null || _pdfBytes!.isEmpty) return false;
    if (_strokes.isEmpty && _signatureBytes == null) return true;
    if (!_canEditPdf) return false;

    final documentId = _documentId;
    if (documentId.isEmpty) return false;

    try {
      final pdfDoc = pdf.PdfDocument(inputBytes: _pdfBytes);

      final strokesByPage = <int, List<_PdfStroke>>{};
      for (final stroke in _strokes) {
        if (stroke.pdfPoints.isEmpty) continue;
        final pageNo = stroke.pageNumber < 1 ? 1 : stroke.pageNumber;
        strokesByPage.putIfAbsent(pageNo, () => []).add(stroke);
      }

      for (final entry in strokesByPage.entries) {
        final pageIndex = (entry.key - 1).clamp(0, pdfDoc.pages.count - 1);
        final page = pdfDoc.pages[pageIndex];
        final graphics = page.graphics;
        for (final stroke in entry.value) {
          final pen = pdf.PdfPen(
            pdf.PdfColor(
              stroke.color.red,
              stroke.color.green,
              stroke.color.blue,
            ),
            width: stroke.pdfStrokeWidth,
          );
          StrokeRendering.drawSmoothStrokeOnPdf(
            graphics,
            stroke.pdfPoints,
            pen,
          );
        }
      }

      if (_signatureBytes != null &&
          _signaturePosNotifier.value != null &&
          _pdfPageSize != null &&
          _pageContentRect.width > 0) {
        final sigPage = (_signaturePageNumber ?? _currentPage).clamp(
          1,
          pdfDoc.pages.count,
        );
        final page = pdfDoc.pages[sigPage - 1];
        final graphics = page.graphics;
        final local = _signaturePosNotifier.value!;
        final pdfOrigin = _localToPdfClamped(local);
        final imageAreaH = _signatureWithDate
            ? math.max(
                1.0,
                _signatureDisplaySize.height -
                    signatureDateRowHeight(
                      dateStrokeWidth: _signatureDateStrokeWidth,
                    ),
              )
            : _signatureDisplaySize.height;
        final raster = await renderSignatureOverlayPng(
          signatureBytes: _signatureBytes!,
          imageBox: Size(_signatureDisplaySize.width, imageAreaH),
          withDate: _signatureWithDate,
          dateColor: _signatureDateColor,
          dateStrokeWidth: _signatureDateStrokeWidth,
          fixedOuterBox: _signatureDisplaySize,
        );
        if (raster != null) {
          final pdfW =
              (raster.screenSize.width / _pageContentRect.width) *
                  _pdfPageSize!.width;
          final pdfH =
              (raster.screenSize.height / _pageContentRect.height) *
                  _pdfPageSize!.height;
          graphics.drawImage(
            pdf.PdfBitmap(raster.bytes),
            Rect.fromLTWH(pdfOrigin.dx, pdfOrigin.dy, pdfW, pdfH),
          );
        }
      }

      final newBytes = Uint8List.fromList(pdfDoc.saveSync());
      pdfDoc.dispose();

      String storageBase = '';
      Directory? dir;
      if (Platform.isAndroid) {
        storageBase = _myServices.sharedPreferences
                .getString('extracted_zip_path_sader') ??
            '';
        dir = Directory('$storageBase$documentId');
      } else if (Platform.isWindows) {
        final userProfile = Platform.environment['USERPROFILE'];
        if (userProfile != null) {
          dir = Directory(path.join(userProfile, 'Downloads', documentId));
        }
      } else {
        dir = Directory(
          path.join(
            (await getTemporaryFallbackDir()).path,
            documentId,
          ),
        );
      }

      if (dir == null) return false;
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }

      final fileName = '${documentId}_edited.pdf';
      final filePath = path.join(dir.path, fileName);
      await File(filePath).writeAsBytes(newBytes);

      final table = _filesTable;
      final escapedId = documentId.replaceAll("'", "''");
      final escapedPath = filePath.replaceAll("'", "''");
      final escapedName = fileName.replaceAll("'", "''");

      await _db.deleteData(
        "DELETE FROM $table WHERE document_id = '$escapedId' AND file_type = '2'",
      );
      await _db.deleteData(
        "DELETE FROM $table WHERE file_path = '$escapedPath'",
      );
      await _db.insertData(
        '''
          INSERT INTO $table (
            document_id, file_path, file_type, file_extention, file_name
          ) VALUES (
            '$escapedId', '$escapedPath', '2', 'pdf', '$escapedName'
          )
        ''',
      );

      final now = DateTime.now().add(const Duration(hours: 2)).toString();
      // حفظ محلي فقط — بدون server_synced_at = NULL حتى لا تلتقطها المزامنة التلقائية.
      await _db.updateData(
        "UPDATE $_documentsTable SET is_changed = 1, last_modified = '$now' WHERE document_id = '$escapedId'",
      );

      widget.controller.pdffi = File(filePath);
      widget.controller.mainDocument.value = [
        {
          'document_id': documentId,
          'file_path': filePath,
          'file_name': fileName,
          'file_type': '2',
          'file_extention': 'pdf',
        }
      ];

      if (mounted) {
        setState(() {
          _pdfBytes = newBytes;
          _strokes.clear();
          _screenStrokes = [];
          _signatureBytes = null;
          _signaturePageNumber = null;
          _signaturePosNotifier.value = null;
        });
        _currentLocalNotifier.value = const [];
      }
      return true;
    } catch (e) {
      print('[FS-WORK] burn error: $e');
      return false;
    }
  }

  /// مجلد احتياطي لو مفيش Downloads (غير Android/Windows).
  Future<Directory> getTemporaryFallbackDir() async {
    return Directory.systemTemp;
  }

  Future<void> _onBack() async {
    if (!mounted) return;
    Navigator.of(context).pop(_currentDoc);
  }

  @override
  Widget build(BuildContext context) {
    final doc = _currentDoc;
    final title = doc?.documentTitle ?? 'عرض المكاتبة';
    final idx = widget.controller.currentDocumentIndex.value;
    final total = widget.controller.documents.length;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          await _onBack();
        },
        child: Scaffold(
          backgroundColor: _FsTheme.scaffold,
          body: SafeArea(
            child: Column(
              children: [
                // شريط علوي — خارج مساحة الـ PDF
                _TopBar(
                  title: title,
                  docIndexLabel:
                      total > 0 ? '${idx + 1} / $total' : '-',
                  pageLabel: _pageCount > 0
                      ? '$_currentPage / $_pageCount'
                      : '...',
                  alternateLabel: _alternateFileLabel,
                  attachments: _attachments,
                  selectedAttachmentPath: _openedAttachmentPath,
                  viewingAlternate: _viewingAlternateFile,
                  canPrevPage: _currentPage > 1 && !_loading,
                  canNextPage: _pageCount > 0 &&
                      _currentPage < _pageCount &&
                      !_loading,
                  onPrevPage: () => _goToPage(_currentPage - 1),
                  onNextPage: () => _goToPage(_currentPage + 1),
                  onMainPdfTap: _onMainPdfIconTap,
                  onAttachmentTap: _openAttachment,
                  onMoreAttachments: _showMoreAttachmentsSheet,
                  onClose: _onBack,
                ),
                // مساحة PDF فقط
                Expanded(
                  child: _loading
                      ? const Center(
                          child: CircularProgressIndicator(color: _FsTheme.accent),
                        )
                      : _pdfBytes == null
                          ? const Center(
                              child: Text(
                                'لا يوجد ملف',
                                style: TextStyle(color: Colors.white70),
                              ),
                            )
                          : LayoutBuilder(
                              builder: (context, constraints) {
                                WidgetsBinding.instance
                                    .addPostFrameCallback((_) {
                                  _refreshPageGeometry();
                                });
                                return KeyedSubtree(
                                  key: _pdfAreaKey,
                                  child: Listener(
                                    behavior: HitTestBehavior.translucent,
                                    onPointerDown: _onPdfPointerDown,
                                    onPointerMove: _onPdfPointerMove,
                                    onPointerUp: _onPdfPointerUp,
                                    onPointerCancel: _onPdfPointerCancel,
                                    child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      IgnorePointer(
                                        ignoring: _penMode,
                                        child: SfPdfViewer.memory(
                                          _pdfBytes!,
                                          controller: _pdfController,
                                          pageLayoutMode:
                                              PdfPageLayoutMode.single,
                                          scrollDirection:
                                              PdfScrollDirection.vertical,
                                          canShowPaginationDialog: false,
                                          canShowScrollHead: false,
                                          canShowScrollStatus: false,
                                          enableDoubleTapZooming: !_penMode,
                                          maxZoomLevel: 5,
                                          interactionMode: PdfInteractionMode.pan,
                                          onZoomLevelChanged: (details) {
                                            final z = details.newZoomLevel;
                                            if ((z - _zoomLevel).abs() < 0.001) {
                                              return;
                                            }
                                            setState(() => _zoomLevel = z);
                                          },
                                          onDocumentLoaded: (details) {
                                            _pageCount =
                                                details.document.pages.count;
                                            _currentPage = 1;
                                            _zoomLevel = _defaultZoom;
                                            if (_pageCount > 0) {
                                              try {
                                                _pdfPageSize = details
                                                    .document.pages[0].size;
                                              } catch (_) {}
                                            }
                                            WidgetsBinding.instance
                                                .addPostFrameCallback((_) {
                                              try {
                                                _pdfController.zoomLevel =
                                                    _defaultZoom;
                                              } catch (_) {}
                                              _refreshPageGeometry();
                                              if (mounted) setState(() {});
                                            });
                                          },
                                          onPageChanged: (details) {
                                            _currentPage =
                                                details.newPageNumber;
                                            if (_pageCount > 0 &&
                                                _pdfBytes != null) {
                                              try {
                                                final doc = pdf.PdfDocument(
                                                    inputBytes: _pdfBytes);
                                                final i = (_currentPage - 1)
                                                    .clamp(0,
                                                        doc.pages.count - 1);
                                                _pdfPageSize =
                                                    doc.pages[i].size;
                                                doc.dispose();
                                              } catch (_) {}
                                            }
                                            WidgetsBinding.instance
                                                .addPostFrameCallback((_) {
                                              _refreshPageGeometry();
                                              if (mounted) setState(() {});
                                            });
                                          },
                                        ),
                                      ),
                                      Positioned.fill(
                                        child: RepaintBoundary(
                                          child: _penMode && _canEditPdf
                                              ? Listener(
                                                  behavior:
                                                      HitTestBehavior.opaque,
                                                  onPointerDown:
                                                      _onPointerDown,
                                                  onPointerMove:
                                                      _onPointerMove,
                                                  onPointerUp: _onPointerUp,
                                                  onPointerCancel:
                                                      _onPointerCancel,
                                                  child: Stack(
                                                    fit: StackFit.expand,
                                                    children: [
                                                      CustomPaint(
                                                        painter:
                                                            _CommittedStrokesPainter(
                                                          strokes:
                                                              _screenStrokes
                                                                  .where((s) =>
                                                                      s.pageNumber ==
                                                                      _currentPage)
                                                                  .toList(),
                                                          pageRect:
                                                              _pageContentRect,
                                                          penMode: _penMode,
                                                        ),
                                                      ),
                                                      ValueListenableBuilder<
                                                          List<Offset>>(
                                                        valueListenable:
                                                            _currentLocalNotifier,
                                                        builder: (_, live, __) {
                                                          return CustomPaint(
                                                            painter:
                                                                _LiveStrokePainter(
                                                              points: live,
                                                              strokeWidth:
                                                                  _penScreenWidth,
                                                              color: _defaultPenStrokeColor,
                                                            ),
                                                          );
                                                        },
                                                      ),
                                                    ],
                                                  ),
                                                )
                                              : IgnorePointer(
                                                  ignoring: true,
                                                  child: CustomPaint(
                                                    painter:
                                                        _CommittedStrokesPainter(
                                                      strokes: _screenStrokes
                                                          .where((s) =>
                                                              s.pageNumber ==
                                                              _currentPage)
                                                          .toList(),
                                                      pageRect:
                                                          _pageContentRect,
                                                      penMode: false,
                                                    ),
                                                  ),
                                                ),
                                        ),
                                      ),
                                      if (_signatureBytes != null &&
                                          _signaturePageNumber == _currentPage)
                                        ValueListenableBuilder<Offset?>(
                                          valueListenable:
                                              _signaturePosNotifier,
                                          builder: (_, pos, __) {
                                            if (pos == null) {
                                              return const SizedBox.shrink();
                                            }
                                            return Positioned(
                                              left: pos.dx,
                                              top: pos.dy,
                                              width:
                                                  _signatureDisplaySize.width,
                                              height:
                                                  _signatureDisplaySize.height,
                                              child: Listener(
                                                behavior:
                                                    HitTestBehavior.opaque,
                                                onPointerDown: (e) {
                                                  _signaturePointer =
                                                      e.pointer;
                                                },
                                                onPointerMove: (e) {
                                                  if (_signaturePointer !=
                                                      e.pointer) {
                                                    return;
                                                  }
                                                  final cur =
                                                      _signaturePosNotifier
                                                          .value;
                                                  if (cur == null) return;
                                                  final next =
                                                      cur + e.delta;
                                                  _signaturePosNotifier
                                                      .value = Offset(
                                                    next.dx.clamp(
                                                      _pageContentRect.left,
                                                      _pageContentRect
                                                              .right -
                                                          _signatureDisplaySize
                                                              .width,
                                                    ),
                                                    next.dy.clamp(
                                                      _pageContentRect.top,
                                                      _pageContentRect
                                                              .bottom -
                                                          _signatureDisplaySize
                                                              .height,
                                                    ),
                                                  );
                                                },
                                                onPointerUp: (e) {
                                                  if (_signaturePointer ==
                                                      e.pointer) {
                                                    _signaturePointer = null;
                                                  }
                                                },
                                                onPointerCancel: (e) {
                                                  if (_signaturePointer ==
                                                      e.pointer) {
                                                    _signaturePointer = null;
                                                  }
                                                },
                                                child: Stack(
                                                  clipBehavior: Clip.none,
                                                  children: [
                                                    Container(
                                                      decoration:
                                                          BoxDecoration(
                                                        border: Border.all(
                                                          color: Colors
                                                              .blueAccent,
                                                          width: 1.5,
                                                        ),
                                                        color: Colors.white
                                                            .withValues(
                                                                alpha: 0.08),
                                                      ),
                                                      child: Column(
                                                        children: [
                                                          Expanded(
                                                            child: Image.memory(
                                                              _signatureBytes!,
                                                              fit: BoxFit
                                                                  .contain,
                                                              width:
                                                                  double
                                                                      .infinity,
                                                            ),
                                                          ),
                                                          if (_signatureWithDate)
                                                            Padding(
                                                              padding:
                                                                  const EdgeInsets
                                                                      .only(
                                                                      top: 4),
                                                              child:
                                                                  buildSignatureDateLabel(
                                                                strokeWidth:
                                                                    resolveSignatureDateStrokeWidth(
                                                                  _signatureDateStrokeWidth,
                                                                ),
                                                                color:
                                                                    _signatureDateColor,
                                                              ),
                                                            ),
                                                        ],
                                                      ),
                                                    ),
                                                    Positioned(
                                                      top: 0,
                                                      right: 0,
                                                      child: Material(
                                                        color: _FsTheme.danger,
                                                        shape:
                                                            const CircleBorder(),
                                                        child: InkWell(
                                                          customBorder:
                                                              const CircleBorder(),
                                                          onTap:
                                                              _clearPendingSignature,
                                                          child: const SizedBox(
                                                            width: 26,
                                                            height: 26,
                                                            child: Icon(
                                                              Icons.close,
                                                              size: 16,
                                                              color:
                                                                  Colors.white,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            );
                                          },
                                        ),
                                      if (_pageCount > 1)
                                        Positioned(
                                          top: 0,
                                          right: 0,
                                          bottom: 0,
                                          width: _verticalPageRailWidth,
                                          child: Listener(
                                            behavior: HitTestBehavior.opaque,
                                            onPointerDown: _onRailPointerDown,
                                            onPointerMove: _onRailPointerMove,
                                            onPointerUp: _onRailPointerUp,
                                            onPointerCancel: _onRailPointerCancel,
                                            child: IgnorePointer(
                                              child: Align(
                                                alignment: Alignment.centerRight,
                                                child: Container(
                                                  width: 16,
                                                  margin: const EdgeInsets.symmetric(
                                                    vertical: 18,
                                                    horizontal: 8,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: Colors.white.withValues(
                                                      alpha: 0.10,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(999),
                                                    border: Border.all(
                                                      color: Colors.white
                                                          .withValues(alpha: 0.20),
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                  ),
                                );
                              },
                            ),
                ),
                // شريط أدوات سفلي — خارج مساحة الـ PDF
                _BottomToolbar(
                  penMode: _penMode,
                  hideActions: _isReadOnlyScope,
                  onOpenNotes: _isReadOnlyScope
                      ? () {
                          final docId = _documentId;
                          if (docId.isEmpty) return;
                          SaderArchiveNotesDialog.show(
                            context,
                            documentId: docId,
                          );
                        }
                      : null,
                  saving: _saving,
                  readOnly: !_canEditPdf,
                  canConfirm: _canEditPdf &&
                      (_strokes.isNotEmpty || _signatureBytes != null),
                  canReturn: _canReturnToSpecialist,
                  canUndo: _strokes.any((s) => s.pageNumber == _currentPage),
                  hasStrokes:
                      _strokes.any((s) => s.pageNumber == _currentPage),
                  hasSignature: _signatureBytes != null &&
                      _signaturePageNumber == _currentPage,
                  pageLabel:
                      _pageCount > 0 ? '$_currentPage / $_pageCount' : '...',
                  showPageNav: _pageCount > 1,
                  canPrevPage: _currentPage > 1 && !_loading,
                  canNextPage: _pageCount > 0 &&
                      _currentPage < _pageCount &&
                      !_loading,
                  onPrevPage: () => _goToPage(_currentPage - 1),
                  onNextPage: () => _goToPage(_currentPage + 1),
                  onTogglePen: () {
                    if (!_canEditPdf) return;
                    setState(() {
                      _penMode = !_penMode;
                      if (_penMode) {
                        try {
                          _pdfController.zoomLevel = _defaultZoom;
                        } catch (_) {}
                        _zoomLevel = _defaultZoom;
                      }
                      _activePointer = null;
                      _currentLocalNotifier.value = const [];
                    });
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      _refreshPageGeometry();
                    });
                  },
                  onPickSignature: _pickSavedSignature,
                  onUndo: _undoStroke,
                  onClear: () {
                    _clearStrokes();
                    if (_signatureBytes != null) _clearPendingSignature();
                  },
                  onReturnToSpecialist: _returnToSpecialist,
                  onSaveAndNext: _saveAndNext,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.title,
    required this.docIndexLabel,
    required this.pageLabel,
    required this.onClose,
    required this.onMainPdfTap,
    required this.onAttachmentTap,
    required this.onMoreAttachments,
    required this.attachments,
    required this.viewingAlternate,
    required this.onPrevPage,
    required this.onNextPage,
    required this.canPrevPage,
    required this.canNextPage,
    this.selectedAttachmentPath,
    this.alternateLabel,
  });

  static const int _maxVisibleAttachments = 4;

  final String title;
  final String docIndexLabel;
  final String pageLabel;
  final String? alternateLabel;
  final String? selectedAttachmentPath;
  final List<Map<dynamic, dynamic>> attachments;
  final bool viewingAlternate;
  final VoidCallback onClose;
  final VoidCallback onMainPdfTap;
  final Future<void> Function(Map<dynamic, dynamic> file) onAttachmentTap;
  final Future<void> Function(List<Map<dynamic, dynamic>> more)
      onMoreAttachments;
  final VoidCallback onPrevPage;
  final VoidCallback onNextPage;
  final bool canPrevPage;
  final bool canNextPage;

  @override
  Widget build(BuildContext context) {
    final visible = attachments.take(_maxVisibleAttachments).toList();
    final overflow = attachments.length > _maxVisibleAttachments
        ? attachments.skip(_maxVisibleAttachments).toList()
        : <Map<dynamic, dynamic>>[];

    return Material(
      color: _FsTheme.chrome,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: onClose,
                  icon: const Icon(Icons.close, color: Colors.white),
                  tooltip: 'إغلاق',
                ),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 14),
                  ),
                ),
                if (alternateLabel != null) ...[
                  _Chip(text: alternateLabel!),
                  const SizedBox(width: 4),
                ],
                _Chip(text: 'مكاتبة $docIndexLabel'),
              ],
            ),
            Row(
              children: [
                if (attachments.isNotEmpty)
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          _FileIconBtn(
                            asset: 'assets/icons/pdf_icon.png',
                            label: 'المكاتبة',
                            selected: !viewingAlternate,
                            tooltip: viewingAlternate
                                ? 'الرجوع للمكاتبة / ملف العمل'
                                : 'فتح المكاتبة',
                            onTap: onMainPdfTap,
                          ),
                          ...visible.asMap().entries.map((entry) {
                            final i = entry.key;
                            final file = entry.value;
                            final path = file['file_path']?.toString() ?? '';
                            final ext = resolveAttachmentExtension(
                              storedExt: file['file_extention']?.toString(),
                              filePath: path,
                            );
                            final label = 'مرفق ${i + 1}';
                            return _FileIconBtn(
                              asset: getLeadingImage(
                                  path.isNotEmpty ? path : ext),
                              label: label,
                              selected: selectedAttachmentPath != null &&
                                  selectedAttachmentPath == path,
                              tooltip: label,
                              onTap: () => onAttachmentTap(file),
                            );
                          }),
                          if (overflow.isNotEmpty)
                            Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 2),
                              child: InkWell(
                                onTap: () => onMoreAttachments(overflow),
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  height: 40,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: Colors.white12,
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: Colors.white24),
                                  ),
                                  child: Text(
                                    '+${overflow.length}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  )
                else
                  const Spacer(),
                IconButton(
                  onPressed: canPrevPage ? onPrevPage : null,
                  icon: Icon(
                    Icons.keyboard_arrow_up,
                    color: canPrevPage ? Colors.white : Colors.white24,
                  ),
                  tooltip: 'الصفحة السابقة (أعلى)',
                ),
                _Chip(text: 'صفحة $pageLabel'),
                IconButton(
                  onPressed: canNextPage ? onNextPage : null,
                  icon: Icon(
                    Icons.keyboard_arrow_down,
                    color: canNextPage ? Colors.white : Colors.white24,
                  ),
                  tooltip: 'الصفحة التالية (أسفل)',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _FileIconBtn extends StatelessWidget {
  const _FileIconBtn({
    required this.asset,
    required this.label,
    required this.onTap,
    required this.selected,
    required this.tooltip,
  });

  final String asset;
  final String label;
  final VoidCallback onTap;
  final bool selected;
  final String tooltip;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            height: 40,
            constraints: const BoxConstraints(maxWidth: 120),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: BoxDecoration(
              color: selected
                  ? _FsTheme.accent.withValues(alpha: 0.35)
                  : Colors.white10,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: selected ? _FsTheme.accent : Colors.white24,
                width: selected ? 2 : 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Image.asset(asset, width: 22, height: 22, fit: BoxFit.contain),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white12,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        style: const TextStyle(color: Colors.white, fontSize: 12),
      ),
    );
  }
}

class _BottomToolbar extends StatelessWidget {
  const _BottomToolbar({
    required this.penMode,
    required this.hideActions,
    this.onOpenNotes,
    required this.saving,
    required this.readOnly,
    required this.canConfirm,
    required this.canReturn,
    required this.canUndo,
    required this.hasStrokes,
    required this.hasSignature,
    required this.onTogglePen,
    required this.onPickSignature,
    required this.onUndo,
    required this.onClear,
    required this.onReturnToSpecialist,
    required this.onSaveAndNext,
    required this.pageLabel,
    required this.showPageNav,
    required this.canPrevPage,
    required this.canNextPage,
    required this.onPrevPage,
    required this.onNextPage,
  });

  final bool penMode;

  /// أرشيف الصادر — إخفاء أزرار التعديل والتصديق (يبقى الملاحظات فقط).
  final bool hideActions;
  final VoidCallback? onOpenNotes;
  final bool saving;
  final bool readOnly;
  final bool canConfirm;
  final bool canReturn;
  final bool canUndo;
  final bool hasStrokes;
  final bool hasSignature;
  final VoidCallback onTogglePen;
  final VoidCallback onPickSignature;
  final VoidCallback onUndo;
  final VoidCallback onClear;
  final VoidCallback onReturnToSpecialist;
  final VoidCallback onSaveAndNext;
  final String pageLabel;
  final bool showPageNav;
  final bool canPrevPage;
  final bool canNextPage;
  final VoidCallback onPrevPage;
  final VoidCallback onNextPage;

  @override
  Widget build(BuildContext context) {
    final showNotes = hideActions && onOpenNotes != null;
    if (hideActions && !showPageNav && !showNotes) {
      return const SizedBox.shrink();
    }

    return Material(
      color: _FsTheme.chrome,
      elevation: 8,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showPageNav)
              _PageNavBar(
                pageLabel: pageLabel,
                canPrev: canPrevPage,
                canNext: canNextPage,
                onPrev: onPrevPage,
                onNext: onNextPage,
              ),
            if (showNotes) ...[
              if (showPageNav) const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: onOpenNotes,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                  icon: const Icon(Icons.sticky_note_2_outlined),
                  label: const Text(
                    'ادراج ملاحظات',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
              ),
            ],
            if (!hideActions) ...[
              if (showPageNav) const SizedBox(height: 8),
              Row(
                children: [
                  _ToolBtn(
                    icon: Icons.edit,
                    label: penMode ? 'قلم ON' : 'قلم',
                    active: penMode,
                    onTap: readOnly || saving ? null : onTogglePen,
                  ),
                  _ToolBtn(
                    icon: Icons.draw,
                    label: 'توقيع',
                    active: hasSignature,
                    onTap: readOnly || saving ? null : onPickSignature,
                  ),
                  _ToolBtn(
                    icon: Icons.undo,
                    label: 'تراجع',
                    onTap: canUndo && !saving ? onUndo : null,
                  ),
                  _ToolBtn(
                    icon: Icons.delete_outline,
                    label: 'مسح',
                    onTap:
                        (hasStrokes || hasSignature) && !saving ? onClear : null,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed:
                          !canReturn || saving ? null : onReturnToSpecialist,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _FsTheme.warning,
                        side: const BorderSide(color: _FsTheme.warning),
                        backgroundColor: Colors.transparent,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: const Text('عودة للمختص'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: !canConfirm || saving ? null : onSaveAndNext,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _FsTheme.success,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('تم / تصديق والتالية'),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 4),
          ],
        ),
      ),
    );
  }
}

class _ToolBtn extends StatelessWidget {
  const _ToolBtn({
    required this.icon,
    required this.label,
    this.onTap,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: active ? _FsTheme.accent : Colors.white10,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 20,
                color: enabled ? Colors.white : Colors.white30,
              ),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  color: enabled ? Colors.white70 : Colors.white30,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PageNavBar extends StatelessWidget {
  const _PageNavBar({
    required this.pageLabel,
    required this.canPrev,
    required this.canNext,
    required this.onPrev,
    required this.onNext,
  });

  final String pageLabel;
  final bool canPrev;
  final bool canNext;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          _NavIconBtn(
            icon: Icons.keyboard_arrow_up,
            onTap: canPrev ? onPrev : null,
          ),
          Text(
            'صفحة $pageLabel',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          _NavIconBtn(
            icon: Icons.keyboard_arrow_down,
            onTap: canNext ? onNext : null,
          ),
        ],
      ),
    );
  }
}

class _NavIconBtn extends StatelessWidget {
  const _NavIconBtn({
    required this.icon,
    this.onTap,
  });

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Material(
      color: enabled
          ? Colors.white
          : Colors.white.withValues(alpha: 0.28),
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(
            icon,
            size: 26,
            color: enabled ? _FsTheme.accent : Colors.white38,
          ),
        ),
      ),
    );
  }
}

class _CommittedStrokesPainter extends CustomPainter {
  _CommittedStrokesPainter({
    required this.strokes,
    required this.pageRect,
    required this.penMode,
  });

  final List<_ScreenStroke> strokes;
  final Rect pageRect;
  final bool penMode;

  @override
  void paint(Canvas canvas, Size size) {
    if (penMode && pageRect.width > 0) {
      final border = Paint()
        ..color = _FsTheme.accent.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1;
      canvas.drawRect(pageRect, border);
    }

    for (final stroke in strokes) {
      final paint = Paint()
        ..color = stroke.color
        ..strokeWidth = stroke.strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke
        ..isAntiAlias = true;
      StrokeRendering.drawSmoothStroke(canvas, stroke.localPoints, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _CommittedStrokesPainter oldDelegate) {
    return oldDelegate.strokes != strokes ||
        oldDelegate.pageRect != pageRect ||
        oldDelegate.penMode != penMode;
  }
}

class _LiveStrokePainter extends CustomPainter {
  _LiveStrokePainter({
    required this.points,
    required this.strokeWidth,
    required this.color,
  });

  final List<Offset> points;
  final double strokeWidth;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;
    StrokeRendering.drawSmoothStroke(canvas, points, paint);
  }

  @override
  bool shouldRepaint(covariant _LiveStrokePainter oldDelegate) {
    return oldDelegate.points != points ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.color != color;
  }
}
