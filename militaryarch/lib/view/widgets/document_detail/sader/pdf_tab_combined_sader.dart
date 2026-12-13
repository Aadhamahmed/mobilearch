// ignore_for_file: public_member_api_docs, sort_constructors_first
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:awesome_dialog/awesome_dialog.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/document_details_controller_sader.dart';
import 'package:newmsdcarcheive/controller/admin/import_signatures_controller.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_sader.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/database/db_handler.dart';
import 'package:newmsdcarcheive/core/sync/sync_pdf_file_resolver.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/core/utils/signature_date_overlay.dart';
import 'package:newmsdcarcheive/model/signature_model.dart' as sig_model;
import 'package:newmsdcarcheive/view/widgets/document_detail/sader/document_sader.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:signature/signature.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as pdf;
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import 'package:image/image.dart' as img; // Add this import at the top
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/document_action_dialog_style.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/signature_library_card.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/signature_rename_dialog.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/pdf_page_burn_frame.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/stroke_rendering.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/text_annotation_overlay.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/voice_note_pdf.dart';
import 'package:newmsdcarcheive/view/widgets/voice_note_record_dialog.dart';

// 1. Add DrawnLine class at the top (after imports):
class DrawnLineSader {
  final List<Offset> points;
  final Color color;
  final double strokeWidth;
  final int pageNumber;
  DrawnLineSader({
    required this.points,
    required this.color,
    required this.strokeWidth,
    this.pageNumber = 1,
  });
}

class PdfTabCombinedSader extends StatefulWidget {
  final DocumentDetailsControllerSader controller;
  final VoidCallback? onStateChanged;
  final VoidCallback?
      onDocumentStatusChanged; // Add callback for document status changes
  final VoidCallback? onOpenFullscreen;

  const PdfTabCombinedSader({
    super.key,
    required this.controller,
    this.onStateChanged,
    this.onDocumentStatusChanged, // Add this parameter
    this.onOpenFullscreen,
  });

  @override
  State<PdfTabCombinedSader> createState() => PdfTabCombinedSaderState();
}

class PdfTabCombinedSaderState extends State<PdfTabCombinedSader> {
  // Make this constructor globally accessible
  static PdfTabCombinedSaderState? of(BuildContext context) =>
      context.findAncestorStateOfType<PdfTabCombinedSaderState>();
  final PdfViewerController pdfViewerController = PdfViewerController();
  double _manualZoomLevel = 1.0;
  bool _isSettingZoomProgrammatically = false;
  Uint8List? pdfBytesForViewer;
  Uint8List? originalPdfBytes;
  Uint8List? signatureImage;
  Offset textPosition = const Offset(100, 100);
  bool isTextDragging = false;
  double textWidth = 120;
  double textHeight = 60;
  double textScale = 2.0;
  double textBaseScale = 2.0;
  String? selectedVoiceNoteText;
  Offset voiceNotePosition = const Offset(100, 280);
  Offset? absoluteVoiceNotePosition;
  bool isVoiceNoteDragging = false;
  bool isVoiceNoteEditingMode = false;
  bool isVoiceNoteInlineEditing = false;
  final TextEditingController _voiceNoteEditController =
      TextEditingController();
  double voiceNoteWidth = 120;
  double voiceNoteHeight = 60;
  double voiceNoteScale = 1.0;
  double voiceNoteBaseScale = 1.0;
  bool isSaving = false;
  final SqlDb _db = SqlDb();
  MyServices myServices = Get.find<MyServices>();

  static const double _defaultDrawingStrokeWidth = 2.0;

  Color get _defaultDrawingColor =>
      AppColor.inkForManagerLevel(_currentMgrLevel());

  Color get _defaultSignatureColor {
    final lvl = _currentMgrLevel();
    if (lvl == '2' || lvl == '2.0') return Colors.black;
    if (lvl == '1' || lvl == '1.0') return AppColor.pdfBurnRed;
    return AppColor.pdfBurnBlue;
  }

  // Drawing mode variables
  List<DrawnLineSader> signatureLines = [];
  List<Offset> currentLine = [];
  final ValueNotifier<List<Offset>> _currentLineNotifier =
      ValueNotifier<List<Offset>>([]);
  final ValueNotifier<double> _drawingScrollOffsetNotifier =
      ValueNotifier<double>(0);
  int? _activeDrawingPointerId;
  Color currentLineColor = AppColor.pdfBurnRed;
  double currentLineStrokeWidth = _defaultDrawingStrokeWidth;
  bool isDrawing = false;
  bool isDrawingMode = false;
  bool isEraserMode = false; // Added to support eraser functionality
  /// false = قلم، true = ماركر (هايلايتر).
  bool isMarkerMode = false;
  Color drawingColor = AppColor.pdfBurnRed;
  Color markerColor = const Color(0xFFFACC15);
  double drawingStrokeWidth = _defaultDrawingStrokeWidth;

  static const List<Color> _markerColors = [
    Color(0xFFFACC15), // أصفر
    Color(0xFF4ADE80), // أخضر
    Color(0xFFF472B6), // وردي
    Color(0xFF38BDF8), // سماوي
    Color(0xFFFB923C), // برتقالي
    Color(0xFFA78BFA), // بنفسجي
  ];
  static const double _markerWidthFactor = 3.5;
  static const double _markerAlpha = 0.35;
  late SignatureController _controller;

  int get _viewerPageNumber {
    final n = pdfViewerController.pageNumber;
    final count = pdfViewerController.pageCount;
    if (n < 1) return 1;
    if (count > 0 && n > count) return count;
    return n;
  }

  List<DrawnLineSader> get _linesForCurrentPage =>
      signatureLines.where((l) => l.pageNumber == _viewerPageNumber).toList();

  // Dialog signature variables
  Offset signaturePosition = const Offset(100, 100);
  bool isDragging = false;
  bool isSignatureAdded = false;
  bool isSignatureMode = false;
  bool isSignaturePlaced = false;
  double signatureWidth = 150;
  double signatureHeight = 150;
  final double minSignatureSize = 60.0;
  final double maxSignatureSize = 800.0;
  static const double _signatureScaleMin = 0.10;
  static const double _signatureScaleMax = 8.0;
  // static const double _signatureScaleFactor = 1.12; // لأزرار +/− المعطّلة
  static const double _signatureMinDisplayWidth = 28.0;
  static const double _signatureMinDisplayHeight = 20.0;
  static const double _signatureDefaultScale = 0.12;
  static const double _signatureInitialPlacementFactor = 0.32;
  static const double _signatureBaseWidthFactor = 0.40;
  static const double _signatureBaseHeightFactor = 0.25;
  static const double _signatureMaxHeightCap = 200.0;
  static const double _signatureMaxPageWidthFraction = 0.45;
  static const double _signatureDialogCanvasWidthFactor = 0.81;
  static const double _signatureDialogCanvasHeightFactor = 0.55;
  double scale = _signatureDefaultScale;
  double baseScale = _signatureDefaultScale;
  double _signaturePinchBaseWidth = 150;
  double _signaturePinchBaseHeight = 60;
  Uint8List? lastAddedSignature;
  bool signatureWithDate = false;
  double? signatureDateStrokeWidth;
  Color? signatureDateColor;
  bool lastAddedSignatureWithDate = false;
  double? lastAddedSignatureDateStrokeWidth;
  Color? lastAddedSignatureDateColor;
  Offset? absoluteSignaturePosition;
  bool isSignatureEditingMode = false;
  double? _signatureAspectRatio;

  // Store selected top level information for later use
  String? selectedTopLevelId;
  String? selectedTopLevelName;
  bool _topLevelExplicitlyChosen = false;

  final ImportSignaturesController importSignaturesController =
      Get.put(ImportSignaturesController());

  final GlobalKey _pdfAreaKey = GlobalKey();

  static const double _signatureOverlayPadding = 8.0;
  static const double _signatureOverlayBorderWidth = 1.0;

  Size? _pdfPageSize;
  Rect _pdfPageContentRect = Rect.zero;
  double _viewportWidth = 0;
  double _scrollContentHeight = 0;
  static const double _drawingPenPanelWidth = 48.0;
  static const double _drawingScrollRailWidth = 22.0;
  static const double _drawingSideControlsGap = 6.0;

  // Add these variables at the top of the class
  Offset controlPanelPosition = const Offset(20, 20);
  bool isControlPanelDragging = false;
  bool showControlPanel = false; // Add this to control panel visibility
  bool isPdfLoaded = false; // Add this to track PDF loading state
  bool _showPdfViewer = true;
  ScrollController scrollController = ScrollController();

  // Add selectedSignatureName as class variable for signature dialog
  RxString selectedSignatureName = RxString(''); // Use name instead of ID

  @override
  void initState() {
    super.initState();
    _loadPdf();
    applyDefaultPenSettings();
    _loadPenSettings();
    _controller = SignatureController(
      penStrokeWidth: 10,
      penColor: _defaultSignatureColor,
      exportBackgroundColor: Colors.transparent,
    );

    // Initialize dimensions using scaling methods
    signatureWidth = getScaledSignatureWidth(scale);
    signatureHeight = getScaledSignatureHeight(scale);
    scrollController.addListener(_updateSignaturePositionOnScroll);
    scrollController.addListener(_syncDrawingScrollOffset);
    scrollController.addListener(_onScrollRepaintPageOverlay);
  }

  void _onScrollRepaintPageOverlay() {
    if (isDrawingMode && mounted) {
      setState(() {});
    }
  }

  double get _layoutWidth =>
      _viewportWidth > 0 ? _viewportWidth : Get.width * 0.85;

  void _loadPdfPageSize() {
    if (originalPdfBytes == null) return;
    try {
      final doc = pdf.PdfDocument(inputBytes: originalPdfBytes!);
      final pageCount = doc.pages.count;
      if (pageCount == 0) {
        doc.dispose();
        return;
      }
      final pageIndex =
          pdfViewerController.pageNumber.clamp(1, pageCount).toInt() - 1;
      _pdfPageSize = PdfPageBurnFrame.displayedPageSize(doc.pages[pageIndex]);
      doc.dispose();
    } catch (_) {
      _pdfPageSize = null;
    }
  }

  /// مؤقت: تشخيص دوران صفحات الـ PDF (من غير أي إصلاح).
  void _debugLogPdfPageRotations({String reason = 'load'}) {
    if (originalPdfBytes == null) return;
    try {
      final doc = pdf.PdfDocument(inputBytes: originalPdfBytes!);
      final pageCount = doc.pages.count;
      final fileName = path.basename(widget.controller.pdffi.path);
      print(
        '[PDF-ROTATION][SADER] reason=$reason file=$fileName pages=$pageCount',
      );
      var hasNonZero = false;
      for (var i = 0; i < pageCount; i++) {
        final page = doc.pages[i];
        final rotation = page.rotation;
        final size = page.size;
        final nonZero = rotation != pdf.PdfPageRotateAngle.rotateAngle0;
        if (nonZero) hasNonZero = true;
        print(
          '[PDF-ROTATION][SADER] page=${i + 1} '
          'size=${size.width.toStringAsFixed(1)}x${size.height.toStringAsFixed(1)} '
          'rotation=$rotation'
          '${nonZero ? ' ⚠ non-zero' : ''}',
        );
      }
      print(
        '[PDF-ROTATION][SADER] summary file=$fileName '
        '${hasNonZero ? 'HAS_ROTATION_ISSUE' : 'rotation_ok'}',
      );
      doc.dispose();
    } catch (e) {
      print('[PDF-ROTATION][SADER] failed: $e');
    }
  }

  void _refreshPdfPageGeometry() {
    if (_pdfPageSize == null) {
      _loadPdfPageSize();
    }
    if (_pdfPageSize == null) return;

    final box = _pdfAreaKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;

    _viewportWidth = box.size.width;
    _scrollContentHeight = Get.height * 1.5;

    final pageAspect = _pdfPageSize!.width / _pdfPageSize!.height;

    var renderedW = _viewportWidth;
    var renderedH = renderedW / pageAspect;

    if (renderedH > _scrollContentHeight) {
      renderedH = _scrollContentHeight;
      renderedW = renderedH * pageAspect;
    }

    final left = (_viewportWidth - renderedW) / 2.0;
    const top = 0.0;

    _pdfPageContentRect = Rect.fromLTWH(left, top, renderedW, renderedH);
  }

  Rect _getPdfPageContentRect() {
    if (_pdfPageContentRect.width <= 0) {
      _refreshPdfPageGeometry();
    }
    if (_pdfPageContentRect.width > 0) {
      return _pdfPageContentRect;
    }
    return Rect.fromLTWH(0, 0, _layoutWidth,
        _scrollContentHeight > 0 ? _scrollContentHeight : Get.height * 1.5);
  }

  Size _screenBoxToPdfSize(Size box, Size pdfPageSize) {
    final contentRect = _getPdfPageContentRect();
    if (contentRect.width <= 0 || contentRect.height <= 0) {
      return box;
    }
    return Size(
      (box.width / contentRect.width) * pdfPageSize.width,
      (box.height / contentRect.height) * pdfPageSize.height,
    );
  }

  Rect _getPdfPageBoundsInViewport() {
    final contentRect = _getPdfPageContentRect();
    final scrollOffset =
        scrollController.hasClients ? scrollController.offset : 0.0;
    return Rect.fromLTWH(
      contentRect.left,
      contentRect.top - scrollOffset,
      contentRect.width,
      contentRect.height,
    );
  }

  Offset _viewportToContent(Offset viewportPoint) {
    final scrollOffset =
        scrollController.hasClients ? scrollController.offset : 0.0;
    return Offset(viewportPoint.dx, viewportPoint.dy + scrollOffset);
  }

  Offset _contentToViewport(Offset contentPoint) {
    final scrollOffset =
        scrollController.hasClients ? scrollController.offset : 0.0;
    return Offset(contentPoint.dx, contentPoint.dy - scrollOffset);
  }

  Offset _clampToContentPageBounds(Offset contentPoint) {
    final rect = _getPdfPageContentRect();
    return Offset(
      contentPoint.dx.clamp(rect.left, rect.right),
      contentPoint.dy.clamp(rect.top, rect.bottom),
    );
  }

  Size get _signatureBoxSize => Size(
        signatureWidth +
            (_signatureOverlayPadding + _signatureOverlayBorderWidth) * 2,
        signatureHeight +
            (_signatureOverlayPadding + _signatureOverlayBorderWidth) * 2,
      );

  Offset _clampSignatureContentPosition(Offset contentPos) {
    final rect = _getPdfPageContentRect();
    final box = _signatureBoxSize;
    return Offset(
      contentPos.dx
          .clamp(rect.left, math.max(rect.left, rect.right - box.width)),
      contentPos.dy
          .clamp(rect.top, math.max(rect.top, rect.bottom - box.height)),
    );
  }

  void _schedulePdfPageGeometryRefresh() {
    if (!_showPdfViewer) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_showPdfViewer) return;
      final previous = _pdfPageContentRect;
      _refreshPdfPageGeometry();
      if (_pdfPageContentRect != previous && mounted) {
        setState(() {});
      }
    });
  }

  /// يُزيل عارض PDF من الشجرة قبل التنقل لتجنب تعطل libpdfium أثناء الإغلاق.
  Future<void> releasePdfViewerForNavigation() async {
    if (!_showPdfViewer) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      return;
    }
    _showPdfViewer = false;
    if (mounted) {
      setState(() {});
    }
    await Future<void>.delayed(const Duration(milliseconds: 450));
  }

  void _syncDrawingScrollOffset() {
    if (!scrollController.hasClients) return;
    final offset = scrollController.offset;
    if (_drawingScrollOffsetNotifier.value != offset) {
      _drawingScrollOffsetNotifier.value = offset;
    }
  }

  /// Accumulated scroll past the page edge before flipping.
  double _edgeFlipAccum = 0;
  bool _isFlippingPdfPage = false;
  DateTime? _lastPdfPageFlipAt;
  static const double _edgeFlipThreshold = 56.0;
  static const Duration _pdfPageFlipCooldown = Duration(milliseconds: 700);

  bool _onPdfOuterScrollNotification(ScrollNotification notification) {
    if (isDrawingMode || !isPdfLoaded || _isFlippingPdfPage) return false;
    if (notification.metrics.axis != Axis.vertical) return false;

    if (notification is ScrollUpdateNotification) {
      final metrics = notification.metrics;
      final delta = notification.scrollDelta ?? 0.0;
      if (metrics.pixels >= metrics.maxScrollExtent - 0.5 && delta > 0) {
        _edgeFlipAccum += delta;
        if (_edgeFlipAccum >= _edgeFlipThreshold) {
          _edgeFlipAccum = 0;
          _tryFlipPdfPage(next: true);
        }
      } else if (metrics.pixels <= metrics.minScrollExtent + 0.5 && delta < 0) {
        _edgeFlipAccum += -delta;
        if (_edgeFlipAccum >= _edgeFlipThreshold) {
          _edgeFlipAccum = 0;
          _tryFlipPdfPage(next: false);
        }
      } else if (delta != 0) {
        _edgeFlipAccum = 0;
      }
    } else if (notification is OverscrollNotification) {
      if (notification.overscroll > 0) {
        _edgeFlipAccum += notification.overscroll;
        if (_edgeFlipAccum >= _edgeFlipThreshold) {
          _edgeFlipAccum = 0;
          _tryFlipPdfPage(next: true);
        }
      } else if (notification.overscroll < 0) {
        _edgeFlipAccum += -notification.overscroll;
        if (_edgeFlipAccum >= _edgeFlipThreshold) {
          _edgeFlipAccum = 0;
          _tryFlipPdfPage(next: false);
        }
      }
    } else if (notification is ScrollEndNotification) {
      _edgeFlipAccum = 0;
    }

    return false;
  }

  void _tryFlipPdfPage({required bool next}) {
    if (isDrawingMode || _isFlippingPdfPage || !isPdfLoaded) return;

    final now = DateTime.now();
    if (_lastPdfPageFlipAt != null &&
        now.difference(_lastPdfPageFlipAt!) < _pdfPageFlipCooldown) {
      return;
    }

    final page = pdfViewerController.pageNumber;
    final count = pdfViewerController.pageCount;
    if (count < 1) return;
    if (next && page >= count) return;
    if (!next && page <= 1) return;

    _isFlippingPdfPage = true;
    _lastPdfPageFlipAt = now;
    try {
      if (next) {
        pdfViewerController.nextPage();
        if (scrollController.hasClients) {
          scrollController.jumpTo(0);
        }
      } else {
        pdfViewerController.previousPage();
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !scrollController.hasClients) return;
          scrollController.jumpTo(scrollController.position.maxScrollExtent);
        });
      }
      if (mounted) setState(() {});
    } finally {
      _isFlippingPdfPage = false;
    }
  }

  /// تقليب الصفحات يدوياً — يعمل حتى أثناء تفعيل القلم دون إغلاقه.
  void flipPdfPageManual({required bool next}) {
    if (!isPdfLoaded || _isFlippingPdfPage) return;

    final now = DateTime.now();
    if (_lastPdfPageFlipAt != null &&
        now.difference(_lastPdfPageFlipAt!) < _pdfPageFlipCooldown) {
      return;
    }

    final page = pdfViewerController.pageNumber;
    final count = pdfViewerController.pageCount;
    if (count < 1) return;
    if (next && page >= count) return;
    if (!next && page <= 1) return;

    _isFlippingPdfPage = true;
    _lastPdfPageFlipAt = now;
    try {
      if (next) {
        pdfViewerController.nextPage();
      } else {
        pdfViewerController.previousPage();
      }
      if (scrollController.hasClients) {
        scrollController.jumpTo(0);
      }
      _currentLineNotifier.value = const [];
      if (mounted) setState(() {});
      widget.onStateChanged?.call();
    } finally {
      _isFlippingPdfPage = false;
    }
  }

  void _flipPdfPageManual({required bool next}) =>
      flipPdfPageManual(next: next);

  int get currentPageNumber {
    try {
      if (!isPdfLoaded) return 1;
      return pdfViewerController.pageNumber;
    } catch (_) {
      return 1;
    }
  }

  int get totalPageCount {
    try {
      if (!isPdfLoaded) return 0;
      return pdfViewerController.pageCount;
    } catch (_) {
      return 0;
    }
  }

  bool get canGoNextPage {
    try {
      return isPdfLoaded && currentPageNumber < totalPageCount;
    } catch (_) {
      return false;
    }
  }

  bool get canGoPrevPage {
    try {
      return isPdfLoaded && currentPageNumber > 1;
    } catch (_) {
      return false;
    }
  }

  Widget _buildPdfPageBadge() {
    // تم نقل أدوات تقليب الصفحات والوضع الرأسي لشريط الأدوات على اليسار في كافة الأوضاع (العادية والأرشيف)
    return const SizedBox.shrink();
  }

  void toggleDrawingMode() {
    if (isDrawingMode && !isMarkerMode) {
      turnOffDrawingMode();
      return;
    }
    activatePenDrawing();
  }

  void activatePenDrawing() {
    setState(() {
      if (!isDrawingMode) {
        _resetPdfZoomToDefault();
        applyDefaultPenSettings();
        _syncDrawingScrollOffset();
        _refreshPdfPageGeometry();
      }
      isDrawingMode = true;
      isMarkerMode = false;
      isEraserMode = false;
      currentLineColor = drawingColor;
      currentLineStrokeWidth = drawingStrokeWidth;
    });
    widget.onStateChanged?.call();
  }

  void activateMarkerDrawing() {
    setState(() {
      if (!isDrawingMode) {
        _resetPdfZoomToDefault();
        _syncDrawingScrollOffset();
        _refreshPdfPageGeometry();
      }
      isDrawingMode = true;
      isMarkerMode = true;
      isEraserMode = false;
      currentLineColor = markerColor.withValues(alpha: _markerAlpha);
      currentLineStrokeWidth = drawingStrokeWidth * _markerWidthFactor;
    });
    widget.onStateChanged?.call();
  }

  void toggleMarkerMode() {
    if (isDrawingMode && isMarkerMode) {
      turnOffDrawingMode();
      return;
    }
    activateMarkerDrawing();
  }

  void turnOffDrawingMode() {
    if (isDrawingMode) {
      finalizeCurrentStroke();
    }
    setState(() {
      isDrawingMode = false;
      isMarkerMode = false;
    });
    widget.onStateChanged?.call();
  }

  bool hasPendingSignature() => signatureImage != null;

  bool hasPendingDrawings() => signatureLines.isNotEmpty;

  void clearAllDrawings() {
    _currentLineNotifier.value = [];
    setState(() {
      signatureLines.clear();
      currentLine.clear();
      isDrawing = false;
      isEraserMode = false;
    });
    widget.onStateChanged?.call();
  }

  /// يحذف آخر ضربة قلم فقط على الصفحة الحالية.
  void undoLastPenLine() {
    final page = _viewerPageNumber;
    final idx = signatureLines.lastIndexWhere((l) => l.pageNumber == page);
    if (idx < 0) return;

    _currentLineNotifier.value = [];
    setState(() {
      signatureLines.removeAt(idx);
      isDrawing = false;
      if (signatureLines.isEmpty) {
        isEraserMode = false;
      }
    });
    widget.onStateChanged?.call();
  }

  void dismissPendingSignature() {
    setState(() {
      signatureImage = null;
      _clearSignaturePlacementMeta();
      isSignatureMode = false;
      isSignatureEditingMode = false;
      isSignatureAdded = false;
      isSignaturePlaced = false;
      isDragging = false;
      showControlPanel = false;
      absoluteSignaturePosition = null;
    });
    widget.onStateChanged?.call();
  }

  void _updateSignaturePositionOnScroll() {
    if (!mounted) return;

    final currentScrollOffset =
        scrollController.hasClients ? scrollController.offset : 0.0;
    final shouldRepaintDrawings =
        signatureLines.isNotEmpty || _currentLineNotifier.value.isNotEmpty;

    if (signatureImage != null && absoluteSignaturePosition != null) {
      setState(() {
        signaturePosition = Offset(
          absoluteSignaturePosition!.dx,
          absoluteSignaturePosition!.dy - currentScrollOffset,
        );
      });
    }
    if (selectedVoiceNoteText != null && absoluteVoiceNotePosition != null) {
      setState(() {
        voiceNotePosition = Offset(
          absoluteVoiceNotePosition!.dx,
          absoluteVoiceNotePosition!.dy - currentScrollOffset,
        );
      });
    } else if (shouldRepaintDrawings &&
        (signatureImage == null || absoluteSignaturePosition == null)) {
      _syncDrawingScrollOffset();
    }
  }

  void finalizeCurrentStroke() {
    if (_currentLineNotifier.value.isNotEmpty || isDrawing) {
      _endDrawing();
    }
  }

  Future<void> _loadSignatureAspectRatio(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      if (image.width > 0 && image.height > 0) {
        _signatureAspectRatio = image.width / image.height;
      } else {
        _signatureAspectRatio = null;
      }
      image.dispose();
    } catch (_) {
      _signatureAspectRatio = null;
    }
  }

  void _applySignatureDisplaySize() {
    final maxWidth = _maxSignatureDisplayWidth();
    final maxHeight = getScaledSignatureHeight(scale);

    if (_signatureAspectRatio == null || _signatureAspectRatio! <= 0) {
      signatureWidth = maxWidth;
      signatureHeight = maxHeight;
      return;
    }

    var displayWidth = maxWidth;
    var displayHeight = displayWidth / _signatureAspectRatio!;
    if (displayHeight > maxHeight) {
      displayHeight = maxHeight;
      displayWidth = displayHeight * _signatureAspectRatio!;
    }

    signatureWidth = displayWidth;
    signatureHeight = displayHeight;
  }

  double _clampSignatureScale(double value) =>
      value.clamp(_signatureScaleMin, _signatureScaleMax);

  // زر +/− — مُعطّل مؤقتًا؛ التكبير/التصغير بالأصبعين
  // void _adjustSignatureScale(bool enlarge) {
  //   if (!isSignatureEditingMode || signatureImage == null) return;
  //   final factor = enlarge ? _signatureScaleFactor : (1 / _signatureScaleFactor);
  //   setState(() {
  //     final ratio = _signatureAspectRatio;
  //     var w = signatureWidth * factor;
  //     var h = signatureHeight * factor;
  //     if (ratio != null && ratio > 0) {
  //       h = w / ratio;
  //     }
  //     final maxW = _absoluteMaxSignatureWidth();
  //     final maxH = _absoluteMaxSignatureHeight();
  //     w = w.clamp(_signatureMinDisplayWidth, maxW);
  //     if (ratio != null && ratio > 0) {
  //       h = w / ratio;
  //       if (h > maxH) {
  //         h = maxH;
  //         w = h * ratio;
  //       }
  //       h = h.clamp(_signatureMinDisplayHeight, maxH);
  //     } else {
  //       h = h.clamp(_signatureMinDisplayHeight, maxH);
  //     }
  //     signatureWidth = w;
  //     signatureHeight = h;
  //     final refW = Get.width * _signatureBaseWidthFactor;
  //     if (refW > 0) {
  //       scale = _clampSignatureScale(signatureWidth / refW);
  //       baseScale = scale;
  //     }
  //     if (absoluteSignaturePosition != null) {
  //       absoluteSignaturePosition =
  //           _clampSignatureContentPosition(absoluteSignaturePosition!);
  //       signaturePosition = _contentToViewport(absoluteSignaturePosition!);
  //     }
  //   });
  // }

  // Widget _signatureOverlayScaleButton({
  //   required bool enlarge,
  //   required VoidCallback onTap,
  // }) {
  //   final color = Colors.blue.shade700;
  //   return Tooltip(
  //     message: enlarge ? 'تكبير التوقيع' : 'تصغير التوقيع',
  //     child: Material(
  //       color: Colors.white,
  //       elevation: 2,
  //       shadowColor: Colors.black26,
  //       shape: const CircleBorder(),
  //       child: InkWell(
  //         onTap: onTap,
  //         customBorder: const CircleBorder(),
  //         child: Container(
  //           width: 40,
  //           height: 40,
  //           decoration: BoxDecoration(
  //             shape: BoxShape.circle,
  //             border: Border.all(color: color, width: 1.5),
  //           ),
  //           child: Icon(
  //             enlarge ? Icons.add : Icons.remove,
  //             size: 22,
  //             color: color,
  //           ),
  //         ),
  //       ),
  //     ),
  //   );
  // }

  Widget _signatureOverlayCloseButton({required VoidCallback onTap}) {
    return Tooltip(
      message: 'إلغاء التوقيع',
      child: Material(
        color: Colors.transparent,
        elevation: 3,
        shadowColor: Colors.black26,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Ink(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.red.shade700, width: 1.5),
            ),
            child: Icon(Icons.close, size: 22, color: Colors.red.shade700),
          ),
        ),
      ),
    );
  }

  void _saveSignatureGlobally(Uint8List signatureBytes) async {
    try {
      final base64String = base64Encode(signatureBytes);
      await myServices.sharedPreferences
          .setString('sader_today_signature', base64String);
      await myServices.sharedPreferences.setBool(
        'sader_today_signature_with_date',
        signatureWithDate,
      );
      if (signatureWithDate && signatureDateStrokeWidth != null) {
        await myServices.sharedPreferences.setDouble(
          'sader_today_signature_date_stroke_width',
          signatureDateStrokeWidth!,
        );
      } else {
        await myServices.sharedPreferences
            .remove('sader_today_signature_date_stroke_width');
      }
      if (signatureWithDate && signatureDateColor != null) {
        await myServices.sharedPreferences.setString(
          'sader_today_signature_date_color',
          signatureDateColor!.value.toString(),
        );
      } else {
        await myServices.sharedPreferences
            .remove('sader_today_signature_date_color');
      }
    } catch (_) {}
  }

  Future<void> _loadGlobalQuickSignatureMeta() async {
    signatureWithDate = myServices.sharedPreferences
            .getBool('sader_today_signature_with_date') ??
        false;
    signatureDateStrokeWidth = myServices.sharedPreferences
        .getDouble('sader_today_signature_date_stroke_width');
    final colorValue = myServices.sharedPreferences
        .getString('sader_today_signature_date_color');
    signatureDateColor =
        colorValue != null ? Color(int.parse(colorValue)) : null;
  }

  void _setSignaturePlacementMeta({
    required bool withDate,
    double? dateStrokeWidth,
    Color? dateColor,
  }) {
    signatureWithDate = withDate;
    signatureDateStrokeWidth =
        withDate ? resolveSignatureDateStrokeWidth(dateStrokeWidth) : null;
    signatureDateColor = withDate ? dateColor : null;
    logSignatureDate('sader _setSignaturePlacementMeta', {
      'withDate': signatureWithDate,
      'strokeWidth': signatureDateStrokeWidth,
      'color': signatureDateColor?.value,
    });
  }

  void _clearSignaturePlacementMeta() {
    logSignatureDate('sader _clearSignaturePlacementMeta');
    signatureWithDate = false;
    signatureDateStrokeWidth = null;
    signatureDateColor = null;
  }

  void _copyPlacementMetaToLastAdded() {
    lastAddedSignatureWithDate = signatureWithDate;
    lastAddedSignatureDateStrokeWidth = signatureDateStrokeWidth;
    lastAddedSignatureDateColor = signatureDateColor;
  }

  void _applyPlacementMetaFromLastAdded() {
    _setSignaturePlacementMeta(
      withDate: lastAddedSignatureWithDate,
      dateStrokeWidth: lastAddedSignatureDateStrokeWidth,
      dateColor: lastAddedSignatureDateColor,
    );
  }

  void _applyPlacementMetaFromSignature(sig_model.Signature signature) {
    logSignatureDate('sader _applyPlacementMetaFromSignature', {
      'name': signature.name,
      'withDate': signature.withDate,
    });
    _setSignaturePlacementMeta(
      withDate: signature.withDate,
      dateStrokeWidth: signature.dateStrokeWidth,
      dateColor: _getSignatureColor(signature.color),
    );
  }

  void _applyDefaultQuickSignaturePlacement() {
    _refreshPdfPageGeometry();
    final rect = _getPdfPageContentRect();
    final contentPos = Offset(
      rect.left + rect.width * 0.1,
      rect.top + rect.height * 0.4,
    );
    final clamped = _clampSignatureContentPosition(contentPos);
    absoluteSignaturePosition = clamped;
    signaturePosition = _contentToViewport(clamped);
  }

  void _restoreQuickSignaturePlacement() {
    if (absoluteSignaturePosition == null) return;
    final scrollOffset =
        scrollController.hasClients ? scrollController.offset : 0.0;
    signaturePosition = Offset(
      absoluteSignaturePosition!.dx,
      absoluteSignaturePosition!.dy - scrollOffset,
    );
  }

  Future<void> _applyQuickSignatureImage(Uint8List bytes) async {
    finalizeCurrentStroke();
    await _loadSignatureAspectRatio(bytes);
    await _applySignatureSizeFromDialogCanvas(bytes);
    if (!mounted) return;
    _resetPdfZoomToDefault();
    setState(() {
      signatureImage = bytes;
      lastAddedSignature = bytes;
      isSignatureAdded = true;
      isSignaturePlaced = false;
      isSignatureMode = true;
      isSignatureEditingMode = true;
      if (absoluteSignaturePosition == null) {
        _applyDefaultQuickSignaturePlacement();
      } else {
        absoluteSignaturePosition =
            _clampSignatureContentPosition(absoluteSignaturePosition!);
        _restoreQuickSignaturePlacement();
      }
    });
    _saveSignatureGlobally(bytes);
    widget.onStateChanged?.call();
  }

  void applyDefaultPenSettings() {
    final defaultColor = _defaultDrawingColor;
    drawingColor = defaultColor;
    currentLineColor = defaultColor;
    // سُمك القلم يُحفظ في SharedPreferences ولا يُعاد ضبطه هنا.
    isEraserMode = false;
  }

  static const double _pdfViewMaxZoom = 2.25;
  static const double _pdfZoomMin = 1.0;
  static const double _pdfZoomStep = 0.10;

  /// Zoom مسموح في وضع العرض — يُعطّل فقط أثناء الكتابة بالقلم.
  bool get _isPdfZoomEnabled => !isDrawingMode;

  void _applyPdfZoomLevel(double level) {
    if (!_isPdfZoomEnabled) return;
    final next = level.clamp(_pdfZoomMin, _pdfViewMaxZoom);
    if ((next - _manualZoomLevel).abs() < 0.001) return;
    _isSettingZoomProgrammatically = true;
    _manualZoomLevel = next;
    pdfViewerController.zoomLevel = next;
    _isSettingZoomProgrammatically = false;
    if (mounted) setState(() {});
  }

  void _nudgePdfZoom(double direction) {
    _applyPdfZoomLevel(_manualZoomLevel + direction * _pdfZoomStep);
  }

  void _resetPdfZoomToDefault() {
    _applyPdfZoomLevel(_pdfZoomMin);
  }

  void _forcePdfZoomToMinimum() {
    _isSettingZoomProgrammatically = true;
    _manualZoomLevel = _pdfZoomMin;
    if ((pdfViewerController.zoomLevel - _pdfZoomMin).abs() > 0.001) {
      pdfViewerController.zoomLevel = _pdfZoomMin;
    }
    _isSettingZoomProgrammatically = false;
  }

  void _onPdfViewerZoomLevelChanged(PdfZoomDetails details) {
    if (!_isPdfZoomEnabled) {
      if ((details.newZoomLevel - _pdfZoomMin).abs() > 0.001) {
        _forcePdfZoomToMinimum();
      }
      return;
    }
    if (!_isSettingZoomProgrammatically) {
      _manualZoomLevel =
          details.newZoomLevel.clamp(_pdfZoomMin, _pdfViewMaxZoom);
    }
    if (mounted) setState(() {});
  }

  /// PDF viewer sized to the fitted page rect; zoom stays clipped inside it.
  Widget _buildPdfViewerScrollChild() {
    final pageRect = _getPdfPageContentRect();
    final scrollH =
        _scrollContentHeight > 0 ? _scrollContentHeight : Get.height * 1.5;

    if (pageRect.width <= 0 || pageRect.height <= 0) {
      return SizedBox(
        height: scrollH,
        width: double.infinity,
        child: _buildPdfViewerWidget(),
      );
    }

    return SizedBox(
      height: scrollH,
      width: double.infinity,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: pageRect.left,
            top: pageRect.top,
            width: pageRect.width,
            height: pageRect.height,
            child: ClipRect(
              child: RepaintBoundary(
                child: SizedBox(
                  width: pageRect.width,
                  height: pageRect.height,
                  child: _buildPdfViewerWidget(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPdfViewerWidget() {
    return SfPdfViewer.file(
      key: ValueKey(widget.controller.pdffi.path),
      pageLayoutMode: PdfPageLayoutMode.single,
      widget.controller.pdffi,
      controller: pdfViewerController,
      scrollDirection: PdfScrollDirection.horizontal,
      maxZoomLevel: _pdfViewMaxZoom,
      enableDoubleTapZooming: false,
      canShowPaginationDialog: false,
      canShowScrollHead: false,
      onZoomLevelChanged: _onPdfViewerZoomLevelChanged,
      onPageChanged: (PdfPageChangedDetails details) {
        _loadPdfPageSize();
        _schedulePdfPageGeometryRefresh();
        if (mounted) setState(() {});
        widget.onStateChanged?.call();
      },
      onDocumentLoaded: (PdfDocumentLoadedDetails details) {
        _loadPdfPageSize();
        _debugLogPdfPageRotations(reason: 'documentLoaded');
        _schedulePdfPageGeometryRefresh();
        setState(() {
          isPdfLoaded = true;
        });
        widget.onStateChanged?.call();
      },
    );
  }

  Widget _buildPdfZoomToolbar() {
    final atMin = _manualZoomLevel <= _pdfZoomMin + 0.001;
    final atMax = _manualZoomLevel >= _pdfViewMaxZoom - 0.001;
    final percentLabel = '${(_manualZoomLevel * 100).round()}%';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.grey.shade100,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade300),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'تصغير',
            padding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: atMin ? null : () => _nudgePdfZoom(-1),
            icon: Icon(
              Icons.remove,
              size: 20,
              color: atMin ? Colors.grey.shade400 : AppColor.primaryColor,
            ),
          ),
          Tooltip(
            message: 'إعادة التكبير — $percentLabel',
            child: InkWell(
              onTap: atMin ? null : _resetPdfZoomToDefault,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.search,
                      size: 18,
                      color:
                          atMin ? Colors.grey.shade500 : AppColor.primaryColor,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      percentLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade800,
                        fontFamily: 'Cairo',
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'تكبير',
            padding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            onPressed: atMax ? null : () => _nudgePdfZoom(1),
            icon: Icon(
              Icons.add,
              size: 20,
              color: atMax ? Colors.grey.shade400 : AppColor.primaryColor,
            ),
          ),
        ],
      ),
    );
  }

  // Widget _buildPdfPageNavigatorPanel({
  //   required CrossAxisAlignment zoomAlign,
  // }) {
  //   return Container(
  //     padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 8.0),
  //     decoration: BoxDecoration(
  //       color: Colors.white,
  //       borderRadius: BorderRadius.circular(20),
  //       boxShadow: [
  //         BoxShadow(
  //           color: Colors.black.withOpacity(0.1),
  //           blurRadius: 4,
  //           offset: const Offset(0, 2),
  //         ),
  //       ],
  //     ),
  //     child: Column(
  //       mainAxisSize: MainAxisSize.min,
  //       crossAxisAlignment: zoomAlign,
  //       children: [
  //         if (_isPdfZoomEnabled) _buildPdfZoomToolbar(),
  //         if (_isPdfZoomEnabled) const SizedBox(height: 6),
  //         Row(
  //           mainAxisSize: MainAxisSize.min,
  //           children: [
  //             IconButton(
  //               icon: const Icon(Icons.chevron_left),
  //               onPressed: pdfViewerController.pageNumber > 1
  //                   ? () => pdfViewerController.previousPage()
  //                   : null,
  //             ),
  //             Container(
  //               padding: const EdgeInsets.symmetric(
  //                   horizontal: 16.0, vertical: 8.0),
  //               decoration: BoxDecoration(
  //                 color: Colors.blue.shade50,
  //                 borderRadius: BorderRadius.circular(20),
  //               ),
  //               child: Text(
  //                 '${pdfViewerController.pageNumber} / ${pdfViewerController.pageCount}',
  //                 style: TextStyle(
  //                   color: Colors.blue.shade900,
  //                   fontWeight: FontWeight.bold,
  //                 ),
  //               ),
  //             ),
  //             IconButton(
  //               icon: const Icon(Icons.chevron_right),
  //               onPressed: pdfViewerController.pageNumber <
  //                       pdfViewerController.pageCount
  //                   ? () => pdfViewerController.nextPage()
  //                   : null,
  //             ),
  //           ],
  //         ),
  //       ],
  //     ),
  //   );
  // }

  void _loadPdf() async {
    if (widget.controller.mainDocument.isNotEmpty) {
      try {
        widget.controller.pdffi =
            File(widget.controller.mainDocument.first["file_path"]);

        // Check if the file exists before trying to read it
        if (await widget.controller.pdffi.exists()) {
          final pdfBytes = await widget.controller.pdffi.readAsBytes();
          if (pdfBytes.isNotEmpty) {
            originalPdfBytes = Uint8List.fromList(pdfBytes);
            _debugLogPdfPageRotations(reason: 'open');
            if (mounted) {
              setState(() {
                pdfBytesForViewer = Uint8List.fromList(pdfBytes);
                originalPdfBytes = Uint8List.fromList(pdfBytes);
                isPdfLoaded = true;
              });
              _loadPdfPageSize();
              _schedulePdfPageGeometryRefresh();
            }
          } else {
            if (mounted) {
              showStatusSnackbar('خطأ', 'الملف PDF فارغ', isSuccess: false);
            }
          }
        } else {
          if (mounted) {
            showStatusSnackbar('خطأ', 'الملف PDF غير موجود', isSuccess: false);
          }
        }
      } catch (e) {
        if (mounted) {
          showStatusSnackbar('خطأ', 'حدث خطأ أثناء تحميل الملف PDF',
              isSuccess: false);
        }
      }
    } else {
      if (mounted) {
        showStatusSnackbar('خطأ', 'لم يتم تحديد مسار الملف PDF',
            isSuccess: false);
      }
    }
  }

  /// Reset the PDF viewer to the original state with the main document from database
  void resetToOriginal() async {
    try {
      // Reload the main document from database to ensure we get the original file

      if (widget.controller.mainDocument.isNotEmpty) {
        // Load the original PDF file from the database file path
        if (widget.controller.mainDocument.first["file_type"] == "0") {
          return;
        }

        final file = File(widget.controller.pdffi.path);
        if (await file.exists()) {
          await file.delete();
        }
        await _db.deleteData(
            "DELETE FROM documentFilesSader WHERE document_id = '${widget.controller.documents[widget.controller.currentDocumentIndex.value].documentId}' AND file_type = 2");
        await widget.controller.loadAttachments();

        // Ensure the controller has updated the file reference before trying to read it
        if (widget.controller.mainDocument.isNotEmpty) {
          // Check if the file exists before trying to read it
          if (await widget.controller.pdffi.exists()) {
            final pdfBytes = await widget.controller.pdffi.readAsBytes();

            if (pdfBytes.isNotEmpty) {
              if (mounted) {
                setState(() {
                  // Reset PDF viewer to original bytes
                  pdfBytesForViewer = Uint8List.fromList(pdfBytes);
                  originalPdfBytes = Uint8List.fromList(pdfBytes);

                  // Clear all drawing annotations
                  signatureLines.clear();
                  currentLine.clear();
                  isDrawing = false;
                  isDrawingMode = false;

                  // Clear signature annotations
                  signatureImage = null;
                  isSignatureAdded = false;
                  isSignatureMode = false;
                  isSignaturePlaced = false;
                  signaturePosition = const Offset(100, 100);
                  isDragging = false;

                  // Clear text annotations
                  textPosition = const Offset(100, 100);
                  isTextDragging = false;

                  // Reset zoom and view settings
                  textScale = 2.0;
                  textBaseScale = 2.0;
                  scale = _clampSignatureScale(_signatureDefaultScale);
                  baseScale = scale;

                  // Reset dimensions using scaling methods
                  signatureWidth = getScaledSignatureWidth(scale);
                  signatureHeight = getScaledSignatureHeight(scale);

                  // Reset other states
                  isSaving = false;
                });

                // Reset PDF viewer controller to first page
                if (pdfViewerController.pageNumber != 1) {
                  pdfViewerController.jumpToPage(1);
                }
                _loadPdfPageSize();
                _schedulePdfPageGeometryRefresh();

                showStatusSnackbar(
                  'تم بنجاح',
                  'تم إعادة تعيين المستند إلى حالته الأصلية',
                  isSuccess: true,
                );
              }
            } else {
              if (mounted) {
                showStatusSnackbar('خطأ', 'الملف PDF فارغ بعد إعادة التعيين',
                    isSuccess: false);
              }
            }
          } else {
            if (mounted) {
              showStatusSnackbar(
                  'خطأ', 'الملف الأصلي غير موجود بعد إعادة التعيين',
                  isSuccess: false);
            }
          }
        } else {
          if (mounted) {
            showStatusSnackbar(
                'خطأ', 'لم يتم العثور على الملف الرئيسي بعد إعادة التحميل',
                isSuccess: false);
          }
        }
      } else {
        if (mounted) {
          showStatusSnackbar('خطأ', 'لم يتم العثور على الملف الرئيسي',
              isSuccess: false);
        }
      }
    } catch (e) {
      if (mounted) {
        showStatusSnackbar('خطأ', 'حدث خطأ أثناء إعادة تعيين المستند',
            isSuccess: false);
      }
    }
  }

  // Helper methods for scaling
  double getScaledSignatureWidth(double scale) {
    final baseWidth = Get.width * _signatureBaseWidthFactor;
    const minWidth = 30.0;
    const maxWidth = 1000.0;
    return (baseWidth * scale).clamp(minWidth, maxWidth);
  }

  double getScaledSignatureHeight(double scale) {
    final baseHeight = Get.height * _signatureBaseHeightFactor;
    const minHeight = 20.0;
    final maxHeight = math.max(
      _signatureMaxHeightCap,
      baseHeight * _signatureScaleMax,
    );
    return (baseHeight * scale).clamp(minHeight, maxHeight);
  }

  double _maxSignatureDisplayWidth() {
    final scaled = getScaledSignatureWidth(scale);
    _refreshPdfPageGeometry();
    final pageW = _getPdfPageContentRect().width;
    if (pageW <= 0) return scaled;
    return math.min(scaled, pageW * _signatureMaxPageWidthFraction);
  }

  double _absoluteMaxSignatureWidth() {
    _refreshPdfPageGeometry();
    final pageW = _getPdfPageContentRect().width;
    if (pageW <= 0) return maxSignatureSize;
    return pageW * _signatureMaxPageWidthFraction;
  }

  double _absoluteMaxSignatureHeight() {
    final baseHeight = Get.height * _signatureBaseHeightFactor;
    return math.max(_signatureMaxHeightCap, baseHeight * _signatureScaleMax);
  }

  void _clampSignatureDimensionsToPage() {
    final maxW = _absoluteMaxSignatureWidth();
    final maxH = _absoluteMaxSignatureHeight();
    final ratio = _signatureAspectRatio;
    if (ratio != null && ratio > 0) {
      var w = signatureWidth;
      var h = signatureHeight;
      if (w > maxW) {
        w = maxW;
        h = w / ratio;
      }
      if (h > maxH) {
        h = maxH;
        w = h * ratio;
      }
      if (w < _signatureMinDisplayWidth) {
        w = _signatureMinDisplayWidth;
        h = w / ratio;
      }
      if (h < _signatureMinDisplayHeight) {
        h = _signatureMinDisplayHeight;
        w = h * ratio;
      }
      signatureWidth = w;
      signatureHeight = h;
    } else {
      signatureWidth = signatureWidth.clamp(_signatureMinDisplayWidth, maxW);
      signatureHeight = signatureHeight.clamp(_signatureMinDisplayHeight, maxH);
    }
  }

  // Helper method to get the current page's bounds in scroll-content coordinates.
  Future<Offset> _convertToPdfCoordinates(
      Offset screenPoint, Size pdfPageSize) async {
    return _convertAbsoluteToPdfCoordinates(
        _viewportToContent(screenPoint), pdfPageSize);
  }

  Future<Offset> _convertAbsoluteToPdfCoordinates(
      Offset absolutePoint, Size pdfPageSize) async {
    final pdfContentBounds = _getPdfPageContentRect();

    if (pdfContentBounds.width <= 0 || pdfContentBounds.height <= 0) {
      return Offset.zero;
    }

    if (pdfPageSize.width <= 0 || pdfPageSize.height <= 0) {
      return Offset.zero;
    }

    final pointRelativeToContent = Offset(
      absolutePoint.dx - pdfContentBounds.left,
      absolutePoint.dy - pdfContentBounds.top,
    );

    final relativeX = pointRelativeToContent.dx / pdfContentBounds.width;
    final relativeY = pointRelativeToContent.dy / pdfContentBounds.height;

    final clampedRelativeX = relativeX.clamp(0.0, 1.0);
    final clampedRelativeY = relativeY.clamp(0.0, 1.0);

    final pdfX = clampedRelativeX * pdfPageSize.width;
    final pdfY = clampedRelativeY * pdfPageSize.height;

    return Offset(pdfX, pdfY);
  }

  Offset _clampToPageBounds(Offset viewportPosition) {
    final contentPoint = _viewportToContent(viewportPosition);
    final clampedContent = _clampToContentPageBounds(contentPoint);
    return _contentToViewport(clampedContent);
  }

  void _startDrawing(Offset viewportPosition) {
    final contentPoint = _viewportToContent(viewportPosition);
    final pageRect = _getPdfPageContentRect();
    if (!pageRect.contains(contentPoint)) return;

    isDrawing = true;
    if (isMarkerMode) {
      currentLineColor = markerColor.withValues(alpha: _markerAlpha);
      currentLineStrokeWidth = drawingStrokeWidth * _markerWidthFactor;
    } else {
      currentLineColor = drawingColor;
      currentLineStrokeWidth = drawingStrokeWidth;
    }
    _currentLineNotifier.value = [_contentToViewport(contentPoint)];
  }

  void _updateDrawing(Offset viewportPosition) {
    if (!isDrawing) return;

    final contentPoint = _viewportToContent(viewportPosition);
    if (!_getPdfPageContentRect().contains(contentPoint)) {
      return;
    }

    final position = _clampToPageBounds(viewportPosition);

    if (isEraserMode) {
      _eraseNearPoint(_viewportToContent(position));
      return;
    }

    final points = _currentLineNotifier.value;
    if (points.isNotEmpty && (position - points.last).distance < 0.8) {
      return;
    }
    _currentLineNotifier.value = [...points, position];
  }

  void _cancelCurrentStroke() {
    isDrawing = false;
    currentLine = [];
    _currentLineNotifier.value = [];
  }

  void _endDrawing() {
    final viewportPoints = List<Offset>.from(_currentLineNotifier.value);
    if (viewportPoints.isEmpty) {
      isDrawing = false;
      return;
    }

    _cancelCurrentStroke();

    if (isEraserMode) {
      return;
    }

    var absolutePoints = viewportPoints.map(_viewportToContent).toList();

    if (absolutePoints.length == 1) {
      absolutePoints.add(absolutePoints.first);
    }
    absolutePoints = StrokeRendering.densifyPoints(absolutePoints);

    signatureLines.add(DrawnLineSader(
      points: absolutePoints,
      color: currentLineColor,
      strokeWidth: currentLineStrokeWidth,
      pageNumber: _viewerPageNumber,
    ));
    if (mounted) {
      setState(() {});
    }
    widget.onStateChanged?.call();
  }

  void _onDrawingPointerDown(PointerDownEvent event) {
    if (_activeDrawingPointerId != null) return;
    _activeDrawingPointerId = event.pointer;
    final bounds = _getPdfPageBoundsInViewport();
    _startDrawing(Offset(
      bounds.left + event.localPosition.dx,
      bounds.top + event.localPosition.dy,
    ));
  }

  void _onDrawingPointerMove(PointerMoveEvent event) {
    if (_activeDrawingPointerId != event.pointer) return;
    final bounds = _getPdfPageBoundsInViewport();
    _updateDrawing(Offset(
      bounds.left + event.localPosition.dx,
      bounds.top + event.localPosition.dy,
    ));
  }

  void _onDrawingPointerUp(PointerUpEvent event) {
    if (_activeDrawingPointerId != event.pointer) return;
    _endDrawing();
    _activeDrawingPointerId = null;
  }

  void _onDrawingPointerCancel(PointerCancelEvent event) {
    if (_activeDrawingPointerId != event.pointer) return;
    _cancelCurrentStroke();
    _activeDrawingPointerId = null;
  }

  // Eraser functionality - remove lines near the given point (absolute coords)
  void _eraseNearPoint(Offset absolutePoint) {
    const eraserTolerance = 20.0; // Distance within which to erase lines
    bool changed = false;
    final page = _viewerPageNumber;

    // Look through lines on the current page only
    for (int i = signatureLines.length - 1; i >= 0; i--) {
      DrawnLineSader line = signatureLines[i];
      if (line.pageNumber != page) continue;
      List<Offset> newPoints = [];
      bool lineModified = false;

      // Check each segment of the line
      for (int j = 0; j < line.points.length - 1; j++) {
        Offset p1 = line.points[j];
        Offset p2 = line.points[j + 1];

        // If this segment is near the eraser point, remove it
        if (_distanceToLineSegment(absolutePoint, p1, p2) <= eraserTolerance) {
          // If it's the first segment, don't add p1 to newPoints
          if (j > 0 && newPoints.isEmpty) {
            newPoints.add(p1);
          }

          // Skip adding p2 to newPoints (effectively removing this segment)
          lineModified = true;

          // If it's the last segment, we're done with this line
          if (j == line.points.length - 2) {
            j++;
          }
        } else {
          // This segment is not near the eraser point
          if (newPoints.isEmpty || newPoints.last != p1) {
            newPoints.add(p1);
          }

          // If it's the last segment, add p2 as well
          if (j == line.points.length - 2) {
            newPoints.add(p2);
          }
        }
      }

      // Update the line if any segments were removed
      if (lineModified) {
        changed = true;

        // If the line still has at least 2 points, keep it
        if (newPoints.length >= 2) {
          signatureLines[i] = DrawnLineSader(
              points: newPoints,
              color: line.color,
              strokeWidth: line.strokeWidth,
              pageNumber: line.pageNumber);
        } else {
          // Otherwise, remove the whole line
          signatureLines.removeAt(i);
        }
      }
    }

    if (changed) {
      setState(() {});
    }
  }

  // Calculate the distance from a point to a line segment
  double _distanceToLineSegment(Offset p, Offset v, Offset w) {
    final double l2 = (v - w).distanceSquared;
    if (l2 == 0.0) return (p - v).distance; // v == w case

    // Consider the line extending the segment, parameterized as v + t (w - v)
    // We find projection of point p onto the line.
    // It falls where t = [(p-v) . (w-v)] / |w-v|^2
    // We clamp t from [0,1] to handle points outside the segment vw.
    final double t = ((p - v).dx * (w - v).dx + (p - v).dy * (w - v).dy) / l2;
    final double clampedT = t.clamp(0.0, 1.0);

    // Projection falls on the segment
    final Offset projection = v + (w - v) * clampedT;
    return (p - projection).distance;
  }

  Future<void> _drawPenLinesOnPdfCanvas(
      pdf.PdfGraphics graphics, Size pdfPageSize,
      {List<DrawnLineSader>? lines}) async {
    for (final line in lines ?? signatureLines) {
      if (line.points.length < 2) continue;
      final pen = pdf.PdfPen(
        pdf.PdfColor(
          line.color.red,
          line.color.green,
          line.color.blue,
          (line.color.a * 255.0).round().clamp(0, 255),
        ),
        width: line.strokeWidth,
      );
      final pdfPoints = await Future.wait(
        line.points.map(
            (point) => _convertAbsoluteToPdfCoordinates(point, pdfPageSize)),
      );
      StrokeRendering.drawSmoothStrokeOnPdf(graphics, pdfPoints, pen);
    }
  }

  Future<void> _drawAllPenLinesOnPdfDocument(pdf.PdfDocument pdfDoc) async {
    final totalPages = pdfDoc.pages.count;
    final byPage = <int, List<DrawnLineSader>>{};
    for (final line in signatureLines) {
      final pageNo = line.pageNumber.clamp(1, totalPages);
      byPage.putIfAbsent(pageNo, () => []).add(line);
    }
    for (final entry in byPage.entries) {
      final page = pdfDoc.pages[entry.key - 1];
      await PdfPageBurnFrame.run(page, (graphics, visualSize) {
        return _drawPenLinesOnPdfCanvas(
          graphics,
          visualSize,
          lines: entry.value,
        );
      });
    }
  }

  /// هل توجد تعديلات لم تُحفظ بعد على الملف؟
  bool hasUnsavedChanges() {
    return signatureLines.isNotEmpty ||
        _currentLineNotifier.value.isNotEmpty ||
        signatureImage != null ||
        hasPendingDrawings() ||
        hasVisibleVoiceNote;
  }

  bool get hasVisibleVoiceNote =>
      selectedVoiceNoteText != null && selectedVoiceNoteText!.isNotEmpty;

  /// "2" نائب (أخضر)، "1" مدير (أحمر). فارغ يعني ضابط عادي.
  String? _currentMgrLevel() {
    String? normalize(String? raw) {
      if (raw == null) return null;
      var text = raw.trim();
      if (text.endsWith('.0')) text = text.substring(0, text.length - 2);
      if (text == '1' || text == '2') return text;
      return null;
    }

    final fromPrefs =
        normalize(myServices.sharedPreferences.getString('mgr_level'));
    if (fromPrefs != null) return fromPrefs;

    final loginUserJson = myServices.sharedPreferences.getString('login_user');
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

    final userDataJson = myServices.sharedPreferences.getString('user_data');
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

    if (Get.isRegistered<MainPageController>()) {
      final lvl = normalize(Get.find<MainPageController>().mgrLevel);
      if (lvl != null) return lvl;
    }

    return null;
  }

  Future<void> _burnVoiceNoteOnPage(
    pdf.PdfGraphics graphics,
    Size pdfPageSize,
  ) async {
    final text = selectedVoiceNoteText;
    if (text == null || text.isEmpty) return;

    _refreshPdfPageGeometry();
    final scale = voiceNoteScale <= 0 ? 1.0 : voiceNoteScale;
    final raster = await VoiceNotePdf.renderBoxPng(
      text,
      scale: scale,
      color: AppColor.inkForManagerLevel(_currentMgrLevel()),
    );
    if (raster == null) return;

    final scrollOffset =
        scrollController.hasClients ? scrollController.offset : 0.0;
    final absolutePos = absoluteVoiceNotePosition ??
        Offset(voiceNotePosition.dx, voiceNotePosition.dy + scrollOffset);
    final pdfPosition =
        await _convertAbsoluteToPdfCoordinates(absolutePos, pdfPageSize);
    final pdfSize = _screenBoxToPdfSize(raster.screenSize, pdfPageSize);
    graphics.drawImage(
      pdf.PdfBitmap(raster.bytes),
      Rect.fromLTWH(
        pdfPosition.dx,
        pdfPosition.dy,
        pdfSize.width,
        pdfSize.height,
      ),
    );
  }

  void _remeasureVoiceNoteBox() {
    if (selectedVoiceNoteText == null || selectedVoiceNoteText!.isEmpty) return;
    final box = VoiceNotePdf.boxSize(selectedVoiceNoteText!, voiceNoteScale);
    voiceNoteWidth = box.width;
    voiceNoteHeight = box.height;
  }

  void _beginVoiceNoteInlineEdit() {
    if (selectedVoiceNoteText == null) return;
    setState(() {
      isVoiceNoteEditingMode = true;
      isVoiceNoteInlineEditing = true;
      _voiceNoteEditController.text = selectedVoiceNoteText!;
    });
  }

  void _commitVoiceNoteInlineEdit() {
    if (!isVoiceNoteInlineEditing) return;
    final text = _voiceNoteEditController.text.trim();
    setState(() {
      if (text.isNotEmpty) {
        selectedVoiceNoteText = text;
        _remeasureVoiceNoteBox();
      }
      isVoiceNoteInlineEditing = false;
      isVoiceNoteEditingMode = true;
    });
    FocusScope.of(context).unfocus();
    widget.onStateChanged?.call();
  }

  void placeVoiceNote(String text) {
    final trimmed = VoiceNotePdf.normalizeText(text);
    if (trimmed.isEmpty) return;
    setState(() {
      selectedVoiceNoteText = trimmed;
      voiceNoteScale = 1.0;
      voiceNoteBaseScale = 1.0;
      isVoiceNoteEditingMode = true;
      isVoiceNoteInlineEditing = false;
      if (absoluteVoiceNotePosition == null) {
        voiceNotePosition = Offset(Get.width * 0.4, Get.height * 0.45);
        final scrollOffset =
            scrollController.hasClients ? scrollController.offset : 0.0;
        absoluteVoiceNotePosition = Offset(
          voiceNotePosition.dx,
          voiceNotePosition.dy + scrollOffset,
        );
      } else {
        final scrollOffset =
            scrollController.hasClients ? scrollController.offset : 0.0;
        voiceNotePosition = Offset(
          absoluteVoiceNotePosition!.dx,
          absoluteVoiceNotePosition!.dy - scrollOffset,
        );
      }
      _remeasureVoiceNoteBox();
    });
    widget.onStateChanged?.call();
  }

  void clearPlacedVoiceNote() {
    setState(() {
      selectedVoiceNoteText = null;
      isVoiceNoteInlineEditing = false;
      isVoiceNoteEditingMode = false;
      isVoiceNoteDragging = false;
      absoluteVoiceNotePosition = null;
      voiceNotePosition = const Offset(100, 280);
      voiceNoteWidth = 120;
      voiceNoteHeight = 60;
      voiceNoteScale = 1.0;
      voiceNoteBaseScale = 1.0;
    });
    widget.onStateChanged?.call();
  }

  bool get _isCurrentDocLocked {
    final idx = widget.controller.currentDocumentIndex.value;
    if (idx < 0 || idx >= widget.controller.documents.length) return true;
    return widget.controller.documents[idx].isConfirmed == 2;
  }

  Future<void> showVoiceNoteDialog() async {
    if (_isCurrentDocLocked) return;
    final text = await VoiceNoteRecordDialog.show(context);
    if (!mounted || text == null || text.trim().isEmpty) return;
    placeVoiceNote(text);
  }

  Future<void> saveDrawing() async {
    finalizeCurrentStroke();
    if (signatureLines.isEmpty || isSaving) return;

    if (mounted) {
      setState(() {
        isSaving = true;
      });
    }

    try {
      final pdfDoc = pdf.PdfDocument(inputBytes: originalPdfBytes);
      await _drawAllPenLinesOnPdfDocument(pdfDoc);
      final newPdfBytes = pdfDoc.saveSync();

      // Get the Downloads directory
      Directory? downloadsDirectory;
      if (Platform.isAndroid) {
        String path = myServices.sharedPreferences
                .getString("extracted_zip_path_sader") ??
            '';
        downloadsDirectory = Directory(
            '$path${widget.controller.documents[widget.controller.currentDocumentIndex.value].documentId}');
      } else if (Platform.isWindows) {
        final userProfile = Platform.environment['USERPROFILE'];
        if (userProfile != null) {
          downloadsDirectory = Directory(path.join(userProfile, 'Downloads'));
        }
      } else {
        downloadsDirectory = await getDownloadsDirectory();
      }

      if (downloadsDirectory == null) {
        throw Exception('Could not access Downloads directory');
      }

      // Create updated_docs directory in Downloads
      final updatedDocsDir = Directory(downloadsDirectory.path);
      if (!await updatedDocsDir.exists()) {
        await updatedDocsDir.create(recursive: true);
      } // Create updated file with documentID_updated naming
      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      final updatedFileName = '${documentId}_edited_sader.pdf';
      final updatedFilePath = path.join(updatedDocsDir.path, updatedFileName);
      final updatedFile = File(updatedFilePath);

      await updatedFile.writeAsBytes(newPdfBytes);

      await _saveToDocumentFiles(documentId, updatedFilePath, updatedFileName);

      // Update the controller's file reference to point to the new file
      widget.controller.pdffi = updatedFile;
      await widget.controller.reloadLocalMainDocument();

      // Update both the original bytes and viewer bytes to show the new document
      if (mounted) {
        setState(() {
          originalPdfBytes = Uint8List.fromList(newPdfBytes);
          pdfBytesForViewer = Uint8List.fromList(newPdfBytes);
          signatureLines.clear();
          currentLine.clear();
          isDrawingMode = false;
          isSaving = false;
        });
      }
      var exportDate = DateTime.now().toLocal().add(const Duration(hours: 3));
      await _db.insertData('''
        UPDATE documentsSader SET last_modified = '$exportDate', is_changed = 1
        WHERE document_id = '$documentId'
      ''');
      var result = await _db.readData(
          "SELECT * FROM documentsSader WHERE document_id = '$documentId'");
      // Notify parent widget about state change
      widget.onStateChanged?.call();

      if (mounted) {
        showStatusSnackbar(
            'تم حفظ التأشيرة بنجاح', "تم حفظ الرسم على الملف بنجاح",
            isSuccess: true);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
    }
  }

  // --- New signature dialog logic ---
  Future<void> _persistDrawnSignatureToLibrary({
    required Uint8List signatureBytes,
    required Color color,
    bool withDate = false,
    double? dateStrokeWidth,
  }) async {
    final appDir = Directory('/storage/emulated/0/Download');
    final imagesDir = Directory('${appDir.path}/Images');
    if (!await imagesDir.exists()) {
      await imagesDir.create(recursive: true);
    }
    final fileName = 'توقيع_${DateTime.now().millisecondsSinceEpoch}.png';
    final file = File('${imagesDir.path}/$fileName');
    await file.writeAsBytes(signatureBytes);
    await importSignaturesController.addSignature(
      name: 'توقيع',
      signaturePath: file.path,
      color: color.value.toRadixString(16).substring(2),
      withDate: withDate,
      dateStrokeWidth: withDate ? dateStrokeWidth : null,
    );
  }

  Future<bool> _confirmDeleteSavedSignatureDialog(
    BuildContext dialogContext, {
    String? signatureName,
  }) async {
    final result = await showDialog<bool>(
      context: dialogContext,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        title: const Center(
          child:
              Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 64),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'تأكيد الحذف',
              style: TextStyle(
                color: AppColor.primaryColor,
                fontWeight: FontWeight.bold,
                fontSize: 24,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              (signatureName != null && signatureName.isNotEmpty)
                  ? 'هل تريد حذف توقيع ($signatureName) ؟'
                  : 'هل تريد حذف التوقيع ؟',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18),
            ),
          ],
        ),
        actionsAlignment: MainAxisAlignment.center,
        actionsPadding:
            const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        actions: [
          SizedBox(
            width: 120,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColor.primaryColor,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('نعم',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(width: 16),
          SizedBox(
            width: 120,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.grey,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('لا',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<Uint8List?> _exportDrawnSignatureBytes({
    required double canvasWidth,
    required double canvasHeight,
    required double penStroke,
    bool placeOnFullCanvas = false,
  }) async {
    if (_controller.isEmpty) return null;

    final exportController = SignatureController(
      points: _controller.points,
      penStrokeWidth: _controller.penStrokeWidth,
      penColor: _controller.penColor,
      exportPenColor: _controller.exportPenColor,
      exportBackgroundColor: Colors.transparent,
      strokeCap: _controller.strokeCap,
      strokeJoin: _controller.strokeJoin,
    );

    try {
      final bboxBytes = await exportController.toPngBytes();
      if (bboxBytes == null) return null;

      if (!placeOnFullCanvas) {
        return bboxBytes;
      }

      final minX = exportController.minXValue ?? 0;
      final minY = exportController.minYValue ?? 0;
      final bboxImg = img.decodeImage(bboxBytes);
      if (bboxImg == null) return bboxBytes;

      final fullCanvas = img.Image(
        width: canvasWidth.round(),
        height: canvasHeight.round(),
        numChannels: 4,
      );
      final dstX = (minX - penStroke).round().clamp(0, canvasWidth.round());
      final dstY = (minY - penStroke).round().clamp(0, canvasHeight.round());
      img.compositeImage(fullCanvas, bboxImg, dstX: dstX, dstY: dstY);
      return Uint8List.fromList(img.encodePng(fullCanvas));
    } finally {
      exportController.dispose();
    }
  }

  Future<void> _applySignatureSizeFromDialogCanvas(
    Uint8List imageBytes, {
    double? dialogCanvasWidth,
    double? dialogCanvasHeight,
  }) async {
    final canvasW =
        dialogCanvasWidth ?? Get.width * _signatureDialogCanvasWidthFactor;
    final canvasH =
        dialogCanvasHeight ?? Get.height * _signatureDialogCanvasHeightFactor;

    try {
      final codec = await ui.instantiateImageCodec(imageBytes);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final pixelW = image.width.toDouble();
      final pixelH = image.height.toDouble();
      image.dispose();

      if (pixelW <= 0 || pixelH <= 0) return;

      _signatureAspectRatio = pixelW / pixelH;
      _refreshPdfPageGeometry();
      final contentRect = _getPdfPageContentRect();
      if (contentRect.width <= 0 || contentRect.height <= 0) return;

      final scaleX = contentRect.width / canvasW;
      final scaleY = contentRect.height / canvasH;
      final uniformScale =
          math.min(scaleX, scaleY) * _signatureInitialPlacementFactor;
      signatureWidth = pixelW * uniformScale;
      signatureHeight = pixelH * uniformScale;
      _clampSignatureDimensionsToPage();
      final refW = Get.width * _signatureBaseWidthFactor;
      if (refW > 0) {
        scale = _clampSignatureScale(signatureWidth / refW);
        baseScale = scale;
      }
      _signaturePinchBaseWidth = signatureWidth;
      _signaturePinchBaseHeight = signatureHeight;
    } catch (_) {}
  }

  Future<void> _commitSignatureToPage({
    required Uint8List bytes,
    required double dialogCanvasWidth,
    required double dialogCanvasHeight,
  }) async {
    await _applySignatureSizeFromDialogCanvas(
      bytes,
      dialogCanvasWidth: dialogCanvasWidth,
      dialogCanvasHeight: dialogCanvasHeight,
    );
    if (!mounted) return;

    setState(() {
      signatureImage = bytes;
      lastAddedSignature = bytes;
      _copyPlacementMetaToLastAdded();
      if (absoluteSignaturePosition == null) {
        _applyDefaultQuickSignaturePlacement();
      } else {
        _restoreQuickSignaturePlacement();
      }
      isSignatureMode = true;
      isSignatureEditingMode = true;
    });

    _saveSignatureGlobally(bytes);
    widget.onStateChanged?.call();
  }

  void showSignatureDialog() async {
    _resetPdfZoomToDefault();
    Uint8List? signatureImageBg;
    selectedSignatureName.value = '';

    final hostContext = context;
    double dialogCanvasWidth = Get.width * _signatureDialogCanvasWidthFactor;
    double dialogCanvasHeight = Get.height * _signatureDialogCanvasHeightFactor;
    var attachDateWithDate = false;
    sig_model.Signature? selectedLibrarySignature;

    final defaultColor = _defaultSignatureColor;
    final savedSettings = await _loadSignatureSettings();
    Color selectedSignatureColor = defaultColor;
    double selectedStrokeWidth =
        (savedSettings['strokeWidth'] as double?) ?? 10.0;
    await _saveSignatureSettings(selectedSignatureColor, selectedStrokeWidth);

    _controller.dispose();
    _controller = SignatureController(
      penStrokeWidth: selectedStrokeWidth,
      penColor: selectedSignatureColor,
      exportBackgroundColor: Colors.transparent,
    );

    final bool? result = await showDialog<bool>(
      context: hostContext,
      useRootNavigator: true,
      barrierColor: Colors.black.withOpacity(0.5),
      barrierDismissible: true,
      useSafeArea: true,
      builder: (dialogRootContext) {
        final dialogHeight =
            (MediaQuery.sizeOf(dialogRootContext).height * 0.85).clamp(
          320.0,
          MediaQuery.sizeOf(dialogRootContext).height -
              MediaQuery.viewInsetsOf(dialogRootContext).bottom -
              48,
        );

        return StatefulBuilder(
          builder: (context, setDialogState) {
            final style = DocumentActionDialogStyle.of(context);
            Future<Uint8List?> buildCurrentSignatureBytes() async {
              final width = dialogCanvasWidth;
              final height = dialogCanvasHeight;
              final penStroke = selectedStrokeWidth;

              final drawnBytes = await _exportDrawnSignatureBytes(
                canvasWidth: width,
                canvasHeight: height,
                penStroke: penStroke,
                placeOnFullCanvas: signatureImageBg != null,
              );

              if (signatureImageBg == null) {
                return drawnBytes;
              }

              if (drawnBytes == null || drawnBytes.isEmpty) {
                return signatureImageBg;
              }

              return mergeTransparentSignatureLayers(
                backgroundBytes: signatureImageBg!,
                overlayBytes: drawnBytes,
                width: width.round(),
                height: height.round(),
              );
            }

            void applyPlacementMetaForSave() {
              if (selectedLibrarySignature != null) {
                logSignatureDate(
                    'sader dialog applyPlacementMetaForSave library', {
                  'name': selectedLibrarySignature!.name,
                  'withDate': selectedLibrarySignature!.withDate,
                });
                _applyPlacementMetaFromSignature(selectedLibrarySignature!);
                return;
              }
              logSignatureDate('sader dialog applyPlacementMetaForSave drawn', {
                'attachDateWithDate': attachDateWithDate,
              });
              _setSignaturePlacementMeta(
                withDate: attachDateWithDate,
                dateStrokeWidth:
                    attachDateWithDate ? selectedStrokeWidth : null,
                dateColor: attachDateWithDate ? selectedSignatureColor : null,
              );
            }

            return WillPopScope(
              onWillPop: () async => true,
              child: Dialog(
                backgroundColor: style.surface,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
                insetPadding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                child: Container(
                  width: Get.width * 0.85,
                  height: dialogHeight,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.draw,
                                  size: 30, color: Colors.red),
                              const SizedBox(width: 5),
                              Text('التوقيعات',
                                  style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 18,
                                      fontFamily: 'Cairo',
                                      color: style.primaryText)),
                            ],
                          ),
                          IconButton(
                            icon: Icon(Icons.close, color: style.secondaryText),
                            splashRadius: 24,
                            onPressed: () {
                              setState(() {
                                isSignatureMode = false;
                                showControlPanel = false;
                                signatureImage = null;
                              });
                              Navigator.of(context).pop();
                              widget.onStateChanged?.call();
                            },
                          ),
                        ],
                      ),
                      Divider(
                          height: 16, thickness: 1, color: style.borderColor),
                      Expanded(
                        child: Directionality(
                          textDirection: TextDirection.rtl,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // الجانب الأيمن: التوقيعات المحفوظة (تمرير طولي)
                              SizedBox(
                                width: 180,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: Row(
                                        children: [
                                          Icon(Icons.collections_bookmark,
                                              size: 16, color: style.accent),
                                          const SizedBox(width: 6),
                                          Text('التوقيعات المحفوظة',
                                              style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14,
                                                  fontFamily: 'Cairo',
                                                  color: style.accent)),
                                        ],
                                      ),
                                    ),
                                    Expanded(
                                      child: Obx(() {
                                        final signatures =
                                            importSignaturesController
                                                .existingSignatures
                                                .where((s) =>
                                                    s.signaturePath
                                                        .isNotEmpty &&
                                                    s.isLocal)
                                                .toList();

                                        if (signatures.isEmpty) {
                                          return Center(
                                            child: Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                Icon(
                                                  Icons
                                                      .collections_bookmark_outlined,
                                                  size: 36,
                                                  color: Colors.grey.shade400,
                                                ),
                                                const SizedBox(height: 6),
                                                Text(
                                                  'لا توجد توقيعات محفوظة',
                                                  style: TextStyle(
                                                    fontFamily: 'Cairo',
                                                    fontSize: 12,
                                                    color: Colors.grey.shade500,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                        }

                                        return ListView.separated(
                                          padding: const EdgeInsets.only(
                                            top: 2,
                                            bottom: 8,
                                            left: 2,
                                            right: 2,
                                          ),
                                          itemCount: signatures.length,
                                          separatorBuilder: (context, index) =>
                                              const SizedBox(height: 8),
                                          itemBuilder: (context, index) {
                                            final signature = signatures[index];
                                            final isSelected =
                                                selectedSignatureName.value !=
                                                        '' &&
                                                    selectedSignatureName
                                                            .value ==
                                                        signature.name;
                                            return SignatureLibraryCard(
                                              signature: signature,
                                              width: 160,
                                              height: 130,
                                              horizontalGap: 0,
                                              dateBadgeFontSize: 9,
                                              actionBadgeSize: 20,
                                              nameFontSize: 11,
                                              actionIconSize: 12.5,
                                              dotSize: 10,
                                              isDark: style.isDark,
                                              isSelected: isSelected,
                                              selectedAccentColor: style.accent,
                                              dateBadgeColor: style.accent,
                                              splitBottomActions: true,
                                              onTap: () async {
                                                final file = File(
                                                    signature.signaturePath);
                                                if (!await file.exists()) {
                                                  return;
                                                }
                                                final bytes =
                                                    await file.readAsBytes();

                                                selectedLibrarySignature =
                                                    signature;
                                                attachDateWithDate =
                                                    signature.withDate;

                                                if (signature.id != null) {
                                                  importSignaturesController
                                                      .lastChosenSignatureSader
                                                      .value = signature;
                                                }

                                                _applyPlacementMetaFromSignature(
                                                    signature);
                                                logSignatureDate(
                                                  'sader dialog library placed',
                                                  {
                                                    'name': signature.name,
                                                    'withDate':
                                                        signature.withDate,
                                                  },
                                                );

                                                await _commitSignatureToPage(
                                                  bytes: bytes,
                                                  dialogCanvasWidth:
                                                      dialogCanvasWidth,
                                                  dialogCanvasHeight:
                                                      dialogCanvasHeight,
                                                );
                                                if (!mounted) return;
                                                Navigator.of(context).pop();
                                              },
                                              onEdit: () async {
                                                final newName =
                                                    await showRenameSignatureNameDialog(
                                                  context,
                                                  importSignaturesController,
                                                  signature,
                                                  useRootNavigator: true,
                                                );
                                                if (newName == null) return;
                                                setDialogState(() {
                                                  if (selectedSignatureName
                                                          .value ==
                                                      signature.name) {
                                                    selectedSignatureName
                                                        .value = newName;
                                                  }
                                                });
                                              },
                                              onDelete: () async {
                                                final confirmed =
                                                    await _confirmDeleteSavedSignatureDialog(
                                                  context,
                                                  signatureName: signature.name,
                                                );
                                                if (!confirmed) return;

                                                await importSignaturesController
                                                    .deleteSignature(signature
                                                        .signaturePath);

                                                setDialogState(() {
                                                  if (selectedSignatureName
                                                              .value ==
                                                          signature.name ||
                                                      signatureImageBg !=
                                                          null) {
                                                    signatureImageBg = null;
                                                    selectedSignatureName
                                                        .value = '';
                                                    _controller.clear();
                                                  }
                                                });
                                              },
                                            );
                                          },
                                        );
                                      }),
                                    ),
                                  ],
                                ),
                              ),

                              // فاصل رأسي بين التوقيعات المحفوظة ولوحة الرسم
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12.0),
                                child: VerticalDivider(
                                  width: 1,
                                  thickness: 1,
                                  color: Colors.grey.shade300,
                                ),
                              ),

                              // الجانب الأيسر: رسم توقيع جديد
                              Expanded(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    SingleChildScrollView(
                                      scrollDirection: Axis.horizontal,
                                      child: Row(
                                        children: [
                                          Icon(Icons.draw,
                                              size: 18,
                                              color: style.isDark
                                                  ? const Color(0xFF4ADE80)
                                                  : AppColor.pdfBurnGreen),
                                          const SizedBox(width: 8),
                                          Text('ارسم توقيعًا جديدًا',
                                              style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 16,
                                                  fontFamily: "Cairo",
                                                  color: style.isDark
                                                      ? const Color(0xFF4ADE80)
                                                      : AppColor.pdfBurnGreen)),
                                          const SizedBox(width: 20),
                                          // خيارات اللون
                                          Row(
                                            children: [
                                              Text('اللون:',
                                                  style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 15,
                                                      fontFamily: "Cairo",
                                                      color:
                                                          style.primaryText)),
                                              const SizedBox(width: 8),
                                              // أحمر
                                              GestureDetector(
                                                onTap: () async {
                                                  setDialogState(() {
                                                    selectedSignatureColor =
                                                        AppColor.pdfBurnRed;
                                                    _controller.dispose();
                                                    _controller =
                                                        SignatureController(
                                                      penStrokeWidth:
                                                          selectedStrokeWidth,
                                                      penColor:
                                                          selectedSignatureColor,
                                                      exportBackgroundColor:
                                                          Colors.transparent,
                                                    );
                                                  });
                                                  await _saveSignatureSettings(
                                                      selectedSignatureColor,
                                                      selectedStrokeWidth);
                                                },
                                                child: Column(
                                                  children: [
                                                    Container(
                                                      width: 30,
                                                      height: 30,
                                                      decoration:
                                                          const BoxDecoration(
                                                        color:
                                                            AppColor.pdfBurnRed,
                                                        shape: BoxShape.circle,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Container(
                                                      width: 30,
                                                      height: 3,
                                                      decoration: BoxDecoration(
                                                        color: _isColorSelected(
                                                                selectedSignatureColor,
                                                                AppColor
                                                                    .pdfBurnRed)
                                                            ? AppColor
                                                                .pdfBurnRed
                                                            : Colors
                                                                .transparent,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(2),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              // أزرق
                                              GestureDetector(
                                                onTap: () async {
                                                  setDialogState(() {
                                                    selectedSignatureColor =
                                                        AppColor.pdfBurnBlue;
                                                    _controller.dispose();
                                                    _controller =
                                                        SignatureController(
                                                      penStrokeWidth:
                                                          selectedStrokeWidth,
                                                      penColor:
                                                          selectedSignatureColor,
                                                      exportBackgroundColor:
                                                          Colors.transparent,
                                                    );
                                                  });
                                                  await _saveSignatureSettings(
                                                      selectedSignatureColor,
                                                      selectedStrokeWidth);
                                                },
                                                child: Column(
                                                  children: [
                                                    Container(
                                                      width: 30,
                                                      height: 30,
                                                      decoration:
                                                          const BoxDecoration(
                                                        color: AppColor
                                                            .pdfBurnBlue,
                                                        shape: BoxShape.circle,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Container(
                                                      width: 30,
                                                      height: 3,
                                                      decoration: BoxDecoration(
                                                        color: _isColorSelected(
                                                                selectedSignatureColor,
                                                                AppColor
                                                                    .pdfBurnBlue)
                                                            ? AppColor
                                                                .pdfBurnBlue
                                                            : Colors
                                                                .transparent,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(2),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              // أخضر
                                              GestureDetector(
                                                onTap: () async {
                                                  setDialogState(() {
                                                    selectedSignatureColor =
                                                        AppColor.pdfBurnGreen;
                                                    _controller.dispose();
                                                    _controller =
                                                        SignatureController(
                                                      penStrokeWidth:
                                                          selectedStrokeWidth,
                                                      penColor:
                                                          selectedSignatureColor,
                                                      exportBackgroundColor:
                                                          Colors.transparent,
                                                    );
                                                  });
                                                  await _saveSignatureSettings(
                                                      selectedSignatureColor,
                                                      selectedStrokeWidth);
                                                },
                                                child: Column(
                                                  children: [
                                                    Container(
                                                      width: 30,
                                                      height: 30,
                                                      decoration:
                                                          const BoxDecoration(
                                                        color: AppColor
                                                            .pdfBurnGreen,
                                                        shape: BoxShape.circle,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Container(
                                                      width: 30,
                                                      height: 3,
                                                      decoration: BoxDecoration(
                                                        color: _isColorSelected(
                                                                selectedSignatureColor,
                                                                AppColor
                                                                    .pdfBurnGreen)
                                                            ? AppColor
                                                                .pdfBurnGreen
                                                            : Colors
                                                                .transparent,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(2),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              // أسود
                                              GestureDetector(
                                                onTap: () async {
                                                  setDialogState(() {
                                                    selectedSignatureColor =
                                                        Colors.black;
                                                    _controller.dispose();
                                                    _controller =
                                                        SignatureController(
                                                      penStrokeWidth:
                                                          selectedStrokeWidth,
                                                      penColor:
                                                          selectedSignatureColor,
                                                      exportBackgroundColor:
                                                          Colors.transparent,
                                                    );
                                                  });
                                                  await _saveSignatureSettings(
                                                      selectedSignatureColor,
                                                      selectedStrokeWidth);
                                                },
                                                child: Column(
                                                  children: [
                                                    Container(
                                                      width: 30,
                                                      height: 30,
                                                      decoration: BoxDecoration(
                                                        color: Colors.black,
                                                        shape: BoxShape.circle,
                                                        border: Border.all(
                                                          color: style.isDark
                                                              ? Colors.white54
                                                              : Colors.grey
                                                                  .shade400,
                                                          width: 1.5,
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Container(
                                                      width: 30,
                                                      height: 3,
                                                      decoration: BoxDecoration(
                                                        color: _isColorSelected(
                                                                selectedSignatureColor,
                                                                Colors.black)
                                                            ? (style.isDark
                                                                ? Colors.white
                                                                : Colors.black)
                                                            : Colors
                                                                .transparent,
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(2),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(width: 20),
                                          // سمك الخط
                                          Row(
                                            children: [
                                              Text('سمك الخط:',
                                                  style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 15,
                                                      fontFamily: "Cairo",
                                                      color:
                                                          style.primaryText)),
                                              const SizedBox(width: 8),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 4),
                                                decoration: BoxDecoration(
                                                  color: style.subtleFill,
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                  border: Border.all(
                                                      color: style.borderColor),
                                                ),
                                                child: DropdownButton<double>(
                                                  value: selectedStrokeWidth,
                                                  dropdownColor: style.surface,
                                                  underline: const SizedBox(),
                                                  items: [
                                                    DropdownMenuItem(
                                                      value: 5.0,
                                                      child: Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          Container(
                                                            width: 20,
                                                            height: 3,
                                                            color: style.isDark
                                                                ? Colors.white
                                                                : Colors.black,
                                                          ),
                                                          const SizedBox(
                                                              width: 8),
                                                          Text('5',
                                                              style: TextStyle(
                                                                  fontSize: 14,
                                                                  color: style
                                                                      .primaryText)),
                                                        ],
                                                      ),
                                                    ),
                                                    DropdownMenuItem(
                                                      value: 6.0,
                                                      child: Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          Container(
                                                            width: 20,
                                                            height: 4,
                                                            color: style.isDark
                                                                ? Colors.white
                                                                : Colors.black,
                                                          ),
                                                          const SizedBox(
                                                              width: 8),
                                                          Text('6',
                                                              style: TextStyle(
                                                                  fontSize: 14,
                                                                  color: style
                                                                      .primaryText)),
                                                        ],
                                                      ),
                                                    ),
                                                    DropdownMenuItem(
                                                      value: 7.0,
                                                      child: Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          Container(
                                                            width: 20,
                                                            height: 5,
                                                            color: style.isDark
                                                                ? Colors.white
                                                                : Colors.black,
                                                          ),
                                                          const SizedBox(
                                                              width: 8),
                                                          Text('7',
                                                              style: TextStyle(
                                                                  fontSize: 14,
                                                                  color: style
                                                                      .primaryText)),
                                                        ],
                                                      ),
                                                    ),
                                                    DropdownMenuItem(
                                                      value: 8.0,
                                                      child: Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          Container(
                                                            width: 20,
                                                            height: 6,
                                                            color: style.isDark
                                                                ? Colors.white
                                                                : Colors.black,
                                                          ),
                                                          const SizedBox(
                                                              width: 8),
                                                          Text('8',
                                                              style: TextStyle(
                                                                  fontSize: 14,
                                                                  color: style
                                                                      .primaryText)),
                                                        ],
                                                      ),
                                                    ),
                                                    DropdownMenuItem(
                                                      value: 10.0,
                                                      child: Row(
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          Container(
                                                            width: 20,
                                                            height: 7,
                                                            color: style.isDark
                                                                ? Colors.white
                                                                : Colors.black,
                                                          ),
                                                          const SizedBox(
                                                              width: 8),
                                                          Text('10',
                                                              style: TextStyle(
                                                                  fontSize: 14,
                                                                  color: style
                                                                      .primaryText)),
                                                        ],
                                                      ),
                                                    ),
                                                  ],
                                                  onChanged:
                                                      (double? newValue) async {
                                                    if (newValue != null) {
                                                      setDialogState(() {
                                                        selectedStrokeWidth =
                                                            newValue;
                                                        _controller.dispose();
                                                        _controller =
                                                            SignatureController(
                                                          penStrokeWidth:
                                                              selectedStrokeWidth,
                                                          penColor:
                                                              selectedSignatureColor,
                                                          exportBackgroundColor:
                                                              Colors
                                                                  .transparent,
                                                        );
                                                      });
                                                      await _saveSignatureSettings(
                                                          selectedSignatureColor,
                                                          selectedStrokeWidth);
                                                    }
                                                  },
                                                ),
                                              ),
                                            ],
                                          ),
                                          if (signatureImageBg != null) ...[
                                            const SizedBox(width: 16),
                                            GestureDetector(
                                              onTap: () {
                                                setDialogState(() {
                                                  signatureImageBg = null;
                                                  selectedSignatureName.value =
                                                      '';
                                                });
                                                _controller.dispose();
                                                _controller =
                                                    SignatureController(
                                                  penStrokeWidth:
                                                      selectedStrokeWidth,
                                                  penColor:
                                                      selectedSignatureColor,
                                                  exportBackgroundColor:
                                                      Colors.transparent,
                                                );
                                              },
                                              child: Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                        horizontal: 8,
                                                        vertical: 4),
                                                decoration: BoxDecoration(
                                                  color: Colors.white,
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                  boxShadow: [
                                                    BoxShadow(
                                                      color: Colors.black
                                                          .withOpacity(0.1),
                                                      blurRadius: 6,
                                                      offset:
                                                          const Offset(0, 3),
                                                    ),
                                                  ],
                                                ),
                                                child: const Row(
                                                  children: [
                                                    Text(
                                                      'مسح الخلفية',
                                                      style: TextStyle(
                                                        fontSize: 14,
                                                        color: Colors.blueGrey,
                                                        fontWeight:
                                                            FontWeight.w500,
                                                      ),
                                                    ),
                                                    SizedBox(width: 6),
                                                    Icon(
                                                      size: 18,
                                                      Icons.layers_clear,
                                                      color: Colors.blueGrey,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    // مساحة رسم التوقيع
                                    Expanded(
                                      child: LayoutBuilder(
                                        builder: (context, constraints) {
                                          final padW = constraints.maxWidth;
                                          final padH = constraints.maxHeight;
                                          dialogCanvasWidth = padW;
                                          dialogCanvasHeight = padH;
                                          return Container(
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              border: Border.all(
                                                color: AppColor.primaryColor
                                                    .withOpacity(0.35),
                                                width: 2,
                                              ),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: Colors.black
                                                      .withOpacity(0.03),
                                                  blurRadius: 6,
                                                  offset: const Offset(0, 3),
                                                ),
                                              ],
                                            ),
                                            child: ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              child: Stack(
                                                fit: StackFit.expand,
                                                children: [
                                                  if (signatureImageBg != null)
                                                    Center(
                                                      child: Image.memory(
                                                        height: padH,
                                                        width: padW,
                                                        signatureImageBg!,
                                                        fit: BoxFit.contain,
                                                      ),
                                                    ),
                                                  Signature(
                                                    height: padH,
                                                    width: padW,
                                                    controller: _controller,
                                                    backgroundColor: Colors
                                                        .grey.shade200
                                                        .withOpacity(0.1),
                                                  ),
                                                  // Eraser button
                                                  Positioned(
                                                    top: 16,
                                                    left: 16,
                                                    child: Container(
                                                      height: 36,
                                                      width: 36,
                                                      decoration: BoxDecoration(
                                                        color: Colors.white
                                                            .withOpacity(0.9),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(8),
                                                        boxShadow: [
                                                          BoxShadow(
                                                            color: Colors.black
                                                                .withOpacity(
                                                                    0.1),
                                                            blurRadius: 4,
                                                            offset:
                                                                const Offset(
                                                                    0, 2),
                                                          ),
                                                        ],
                                                      ),
                                                      child: GestureDetector(
                                                        onTap: () {
                                                          _controller.clear();
                                                        },
                                                        child: Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .all(8.0),
                                                          child: Image.asset(
                                                            "assets/buttons/erase.png",
                                                            fit: BoxFit.contain,
                                                            color: Colors.red,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                  // Undo button
                                                  Positioned(
                                                    top: 16,
                                                    left: 60,
                                                    child: Container(
                                                      height: 36,
                                                      width: 36,
                                                      decoration: BoxDecoration(
                                                        color: Colors.white
                                                            .withOpacity(0.9),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(8),
                                                        boxShadow: [
                                                          BoxShadow(
                                                            color: Colors.black
                                                                .withOpacity(
                                                                    0.1),
                                                            blurRadius: 4,
                                                            offset:
                                                                const Offset(
                                                                    0, 2),
                                                          ),
                                                        ],
                                                      ),
                                                      child: GestureDetector(
                                                        onTap: () {
                                                          _controller.undo();
                                                        },
                                                        child: const Icon(
                                                          Icons.undo,
                                                          color: Colors.blue,
                                                          size: 24,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                  // Bottom-right inside canvas: Today's date checkbox
                                                  Positioned(
                                                    bottom: 12,
                                                    right: 12,
                                                    child: Material(
                                                      color: Colors.white
                                                          .withOpacity(0.92),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              8),
                                                      elevation: 2,
                                                      child: InkWell(
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(8),
                                                        onTap: () {
                                                          setDialogState(() {
                                                            attachDateWithDate =
                                                                !attachDateWithDate;
                                                          });
                                                        },
                                                        child: Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .symmetric(
                                                            horizontal: 8,
                                                            vertical: 4,
                                                          ),
                                                          child: Row(
                                                            mainAxisSize:
                                                                MainAxisSize
                                                                    .min,
                                                            children: [
                                                              SizedBox(
                                                                width: 24,
                                                                height: 24,
                                                                child: Checkbox(
                                                                  value:
                                                                      attachDateWithDate,
                                                                  activeColor:
                                                                      AppColor
                                                                          .pdfBurnGreen,
                                                                  onChanged:
                                                                      (value) {
                                                                    setDialogState(
                                                                        () {
                                                                      attachDateWithDate =
                                                                          value ??
                                                                              false;
                                                                    });
                                                                  },
                                                                  materialTapTargetSize:
                                                                      MaterialTapTargetSize
                                                                          .shrinkWrap,
                                                                  visualDensity:
                                                                      VisualDensity
                                                                          .compact,
                                                                  shape:
                                                                      RoundedRectangleBorder(
                                                                    borderRadius:
                                                                        BorderRadius
                                                                            .circular(4),
                                                                  ),
                                                                ),
                                                              ),
                                                              const SizedBox(
                                                                  width: 4),
                                                              Icon(
                                                                Icons
                                                                    .calendar_today_rounded,
                                                                size: 14,
                                                                color: attachDateWithDate
                                                                    ? AppColor
                                                                        .primaryColor
                                                                    : Colors
                                                                        .grey
                                                                        .shade700,
                                                              ),
                                                              const SizedBox(
                                                                  width: 4),
                                                              const Text(
                                                                'بتاريخ اليوم',
                                                                style:
                                                                    TextStyle(
                                                                  fontFamily:
                                                                      'Cairo',
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600,
                                                                  fontSize: 13,
                                                                  color: Colors
                                                                      .black87,
                                                                ),
                                                              ),
                                                            ],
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
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      // ACTION BUTTONS
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(width: 32),
                            ListenableBuilder(
                              listenable: _controller,
                              builder: (context, _) {
                                return ElevatedButton.icon(
                                  icon: const Icon(
                                    Icons.save,
                                    size: 20,
                                  ),
                                  label: const Text('حفظ',
                                      style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16)),
                                  style: ElevatedButton.styleFrom(
                                    elevation: 0,
                                    shadowColor: Colors.transparent,
                                    backgroundColor: const Color(0xFF0D91E8),
                                    disabledBackgroundColor: style.isDark
                                        ? Colors.white12
                                        : Colors.grey.shade300,
                                    foregroundColor: Colors.white,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  onPressed: _controller.isNotEmpty
                                      ? () async {
                                          final combined =
                                              await buildCurrentSignatureBytes();
                                          if (combined == null ||
                                              combined.isEmpty) {
                                            showStatusSnackbar(
                                                'خطأ', 'التوقيع فارغ',
                                                isSuccess: false);
                                            return;
                                          }
                                          try {
                                            await _persistDrawnSignatureToLibrary(
                                              signatureBytes: combined,
                                              color: selectedSignatureColor,
                                              withDate: attachDateWithDate,
                                              dateStrokeWidth:
                                                  attachDateWithDate
                                                      ? selectedStrokeWidth
                                                      : null,
                                            );
                                          } catch (_) {
                                            showStatusSnackbar(
                                              'تنبيه',
                                              'تم حفظ التوقيع على المكاتبة، لكن تعذر إضافته للتوقيعات المحفوظة',
                                              isSuccess: false,
                                            );
                                          }

                                          applyPlacementMetaForSave();

                                          await _commitSignatureToPage(
                                            bytes: combined,
                                            dialogCanvasWidth:
                                                dialogCanvasWidth,
                                            dialogCanvasHeight:
                                                dialogCanvasHeight,
                                          );
                                          if (!mounted) return;
                                          Navigator.of(context).pop(true);
                                        }
                                      : null,
                                );
                              },
                            ),
                            const SizedBox(width: 48),
                            ElevatedButton.icon(
                                icon: const Icon(
                                  Icons.cancel_outlined,
                                  size: 20,
                                ),
                                label: const Text('إلغاء',
                                    style: TextStyle(
                                        fontFamily: "Cairo",
                                        fontWeight: FontWeight.bold,
                                        fontSize: 16)),
                                style: ElevatedButton.styleFrom(
                                  elevation: 0,
                                  backgroundColor: style.isDark
                                      ? const Color(0xFF243B4D)
                                      : Colors.white,
                                  foregroundColor: style.isDark
                                      ? const Color(0xFFF87171)
                                      : Colors.red,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                    side: BorderSide(
                                      color: style.borderColor,
                                      width: 1,
                                    ),
                                  ),
                                ),
                                onPressed: () {
                                  setState(() {
                                    isSignatureMode = false;
                                    showControlPanel = false;
                                    signatureImage = null;
                                  });
                                  _handleClear();
                                  Navigator.of(context).pop(false);
                                  widget.onStateChanged?.call();
                                }),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (result != true && signatureImage == null && mounted) {
      setState(() {
        isSignatureMode = false;
        showControlPanel = false;
      });
      _handleClear();
      widget.onStateChanged?.call();
    }
  }

  /// Apply quick signature using today's signature, last chosen signature, or default signature for sader
  void applyQuickSignature() async {
    finalizeCurrentStroke();
    logSignatureDate('sader applyQuickSignature start');

    // Second press while signature is on paper → hide.
    if (signatureImage != null) {
      logSignatureDate('sader applyQuickSignature toggle hide');
      setState(() {
        signatureImage = null;
        _clearSignaturePlacementMeta();
        isSignatureMode = false;
        isSignatureEditingMode = false;
        isSignatureAdded = false;
        isSignaturePlaced = false;
        absoluteSignaturePosition = null;
      });
      widget.onStateChanged?.call();
      return;
    }

    _resetPdfZoomToDefault();
    try {
      final todaySignatureBase64 =
          myServices.sharedPreferences.getString('sader_today_signature');
      if (todaySignatureBase64 != null && todaySignatureBase64.isNotEmpty) {
        try {
          final todaySignatureBytes = base64Decode(todaySignatureBase64);
          await _loadGlobalQuickSignatureMeta();
          await _applySignatureSizeFromDialogCanvas(todaySignatureBytes);
          if (!mounted) return;
          setState(() {
            signatureImage = todaySignatureBytes;
            lastAddedSignature = todaySignatureBytes;
            isSignatureAdded = true;
            isSignaturePlaced = false;
            isSignatureMode = true;
            isSignatureEditingMode = true;
            if (absoluteSignaturePosition == null) {
              _applyDefaultQuickSignaturePlacement();
            } else {
              _restoreQuickSignaturePlacement();
            }
          });
          _saveSignatureGlobally(todaySignatureBytes);
          widget.onStateChanged?.call();
          return;
        } catch (_) {}
      }

      if (lastAddedSignature != null) {
        await _applySignatureSizeFromDialogCanvas(lastAddedSignature!);
        if (!mounted) return;
        _applyPlacementMetaFromLastAdded();
        setState(() {
          signatureImage = lastAddedSignature;
          isSignatureAdded = true;
          isSignaturePlaced = false;
          isSignatureMode = true;
          isSignatureEditingMode = true;
          if (absoluteSignaturePosition == null) {
            _applyDefaultQuickSignaturePlacement();
          } else {
            _restoreQuickSignaturePlacement();
          }
        });
        _saveSignatureGlobally(lastAddedSignature!);
        widget.onStateChanged?.call();
        return;
      }

      final lastChosenSignature =
          importSignaturesController.lastChosenSignatureSader.value;
      final lastUsedSignature =
          importSignaturesController.getLastUsedSignatureSader();
      final defaultSignature =
          importSignaturesController.getDefaultSaderSignature();

      final signatureToUse =
          lastChosenSignature ?? lastUsedSignature ?? defaultSignature;

      if (signatureToUse != null) {
        final file = File(signatureToUse.signaturePath);
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          await _loadSignatureAspectRatio(bytes);
          _applySignatureDisplaySize();
          _applyPlacementMetaFromSignature(signatureToUse);
          setState(() {
            signatureImage = bytes;
            lastAddedSignature = bytes;
            isSignatureAdded = true;
            isSignaturePlaced = false;
            isSignatureMode = true;
            isSignatureEditingMode = true;
            if (absoluteSignaturePosition == null) {
              _applyDefaultQuickSignaturePlacement();
            } else {
              _restoreQuickSignaturePlacement();
            }
          });
          _saveSignatureGlobally(bytes);

          if (signatureToUse.id != null) {
            await importSignaturesController
                .updateSignatureLastUsed(signatureToUse.id!);
          }
          widget.onStateChanged?.call();
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text('ملف التوقيع غير موجود: ${signatureToUse.name}')),
          );
        }
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لا توجد توقيعات متاحة')),
        );
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('حدث خطأ أثناء تطبيق التوقيع: $e')),
      );
    }
  }

  Color _getSignatureColor(String colorHex) {
    try {
      if (colorHex.length == 6) {
        colorHex = 'FF$colorHex';
      }

      if (!colorHex.startsWith('0x')) {
        colorHex = '0x$colorHex';
      }

      return Color(int.parse(colorHex));
    } catch (e) {
      return Colors.grey;
    }
  }

  Future<Directory?> _getSaderDownloadsDirectory() async {
    if (Platform.isAndroid) {
      final path =
          myServices.sharedPreferences.getString("extracted_zip_path_sader") ??
              '';
      return Directory(
          '$path${widget.controller.documents[widget.controller.currentDocumentIndex.value].documentId}');
    }
    if (Platform.isWindows) {
      final userProfile = Platform.environment['USERPROFILE'];
      if (userProfile != null) {
        return Directory(path.join(userProfile, 'Downloads'));
      }
      return null;
    }
    return await getDownloadsDirectory();
  }

  Future<Uint8List?> _buildPdfWithPendingAnnotations() async {
    if (originalPdfBytes == null) return null;

    finalizeCurrentStroke();

    final pdfDoc = pdf.PdfDocument(inputBytes: originalPdfBytes!);
    final page = pdfDoc.pages[pdfViewerController.pageNumber - 1];

    if (signatureLines.isNotEmpty) {
      await _drawAllPenLinesOnPdfDocument(pdfDoc);
    }

    await PdfPageBurnFrame.run(page, (graphics, pdfPageSize) async {
      if (signatureImage != null) {
        _refreshPdfPageGeometry();
        final absolutePos =
            absoluteSignaturePosition ?? _viewportToContent(signaturePosition);
        const boxInset =
            _signatureOverlayPadding + _signatureOverlayBorderWidth;
        final imageContentPos = Offset(
          absolutePos.dx + boxInset,
          absolutePos.dy + boxInset,
        );
        final raster = await renderSignatureOverlayPng(
          signatureBytes: signatureImage!,
          imageBox: Size(signatureWidth, signatureHeight),
          withDate: signatureWithDate,
          dateColor: signatureDateColor,
          dateStrokeWidth: signatureDateStrokeWidth,
        );
        if (raster != null) {
          final widthDelta = raster.screenSize.width - signatureWidth;
          final placePos = Offset(
            imageContentPos.dx - widthDelta / 2,
            imageContentPos.dy,
          );
          final pdfPosition =
              await _convertAbsoluteToPdfCoordinates(placePos, pdfPageSize);
          final pdfSize = _screenBoxToPdfSize(raster.screenSize, pdfPageSize);
          logSignatureDate('sader signature burn', {
            'signatureWithDate': signatureWithDate,
            'screenW': raster.screenSize.width.toStringAsFixed(1),
            'screenH': raster.screenSize.height.toStringAsFixed(1),
            'widthDelta': widthDelta.toStringAsFixed(1),
            'outBytes': raster.bytes.length,
          });
          graphics.drawImage(
            pdf.PdfBitmap(raster.bytes),
            Rect.fromLTWH(
              pdfPosition.dx,
              pdfPosition.dy,
              pdfSize.width,
              pdfSize.height,
            ),
          );
        }
      }

      if (hasVisibleVoiceNote) {
        await _burnVoiceNoteOnPage(graphics, pdfPageSize);
      }
    });

    return Uint8List.fromList(pdfDoc.saveSync());
  }

  Future<void> _persistPdfBytesToDisk(Uint8List newPdfBytes) async {
    if (mounted && _showPdfViewer) {
      setState(() => _showPdfViewer = false);
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }

    final downloadsDirectory = await _getSaderDownloadsDirectory();
    if (downloadsDirectory == null) {
      throw Exception('Could not access Downloads directory');
    }

    final updatedDocsDir = Directory(downloadsDirectory.path);
    if (!await updatedDocsDir.exists()) {
      await updatedDocsDir.create(recursive: true);
    }

    final documentId = widget.controller
        .documents[widget.controller.currentDocumentIndex.value].documentId;
    final updatedFileName = '${documentId}_edited_sader.pdf';
    final updatedFilePath = path.join(updatedDocsDir.path, updatedFileName);
    final updatedFile = File(updatedFilePath);

    await updatedFile.writeAsBytes(newPdfBytes);
    logEditedPdfSaved(
      inbox: 'sader',
      documentId: documentId,
      filePath: updatedFilePath,
      fileName: updatedFileName,
      saveContext: 'persistPdfToDisk',
    );
    await _saveToDocumentFiles(documentId, updatedFilePath, updatedFileName);
    widget.controller.pdffi = updatedFile;
    await widget.controller.reloadLocalMainDocument();

    if (mounted) {
      setState(() {
        originalPdfBytes = Uint8List.fromList(newPdfBytes);
        pdfBytesForViewer = Uint8List.fromList(newPdfBytes);
        _showPdfViewer = true;
      });
    }
  }

  void _clearPendingAnnotations() {
    signatureImage = null;
    signatureLines.clear();
    currentLine.clear();
    _currentLineNotifier.value = [];
    isSignatureMode = false;
    isSignatureEditingMode = false;
    isDrawingMode = false;
    showControlPanel = false;
    isSignaturePlaced = false;
    selectedVoiceNoteText = null;
    isVoiceNoteInlineEditing = false;
    isVoiceNoteEditingMode = false;
    isVoiceNoteDragging = false;
    absoluteVoiceNotePosition = null;
    _topLevelExplicitlyChosen = false;
    selectedTopLevelId = null;
    selectedTopLevelName = null;
  }

  /// Writes the current PDF (burned overlays + [originalPdfBytes]) to disk before server sync.
  /// Always persists — same as [savePdfWithSignature] before sync.
  Future<bool> saveAllPendingItemsToPdf() async {
    if (isSaving || originalPdfBytes == null) return false;

    finalizeCurrentStroke();

    if (mounted) {
      setState(() => isSaving = true);
    }

    try {
      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      final newPdfBytes = await _buildPdfWithPendingAnnotations();
      if (newPdfBytes == null) return false;

      debugPrint(
        '[FILE-SAVE/sader] saveAllPendingItemsToPdf — '
        'doc=$documentId | pdf bytes=${newPdfBytes.length} (قبل الحفظ على القرص)',
      );
      await _persistPdfBytesToDisk(newPdfBytes);

      if (mounted) {
        setState(() {
          _clearPendingAnnotations();
          isSaving = false;
        });
      }
      widget.onStateChanged?.call();
      return true;
    } catch (e) {
      if (mounted) {
        setState(() => isSaving = false);
        showStatusSnackbar('خطأ', 'فشل حفظ التعديلات على الملف',
            isSuccess: false);
      }
      return false;
    }
  }

  Future<void> _applyReturnToSpecialistStatus() async {
    final documentId = widget.controller
        .documents[widget.controller.currentDocumentIndex.value].documentId;
    final exportDate = DateTime.now().toLocal().add(const Duration(hours: 3));

    await _db.updateData('''
      UPDATE documentsSader SET is_changed = 1, is_confirmed = 1, server_synced_at = NULL, last_modified = '$exportDate'
      WHERE document_id = '$documentId'
    ''');

    if (widget.controller.documents.isNotEmpty &&
        widget.controller.currentDocumentIndex.value <
            widget.controller.documents.length) {
      widget.controller.updateDocumentConfirmationStatus(
        widget.controller.currentDocumentIndex.value,
        1,
      );
    }

    try {
      final inboxController = Get.find<InboxControllerSader>();
      await inboxController.applyAllFilters();
    } catch (_) {}

    widget.onDocumentStatusChanged?.call();

    try {
      final mainPageController = Get.find<MainPageController>();
      await mainPageController.refreshBadgeCounts();
    } catch (_) {}
  }

  /// Auto-save pending work then mark document as returned to specialist.
  Future<void> returnToSpecialist() async {
    final documentId = widget.controller
        .documents[widget.controller.currentDocumentIndex.value].documentId;

    if (hasUnsavedChanges()) {
      final saved = await saveAllPendingItemsToPdf();
      if (!saved) {
        if (mounted) {
          showStatusSnackbar(
            'خطأ',
            'فشل حفظ تعديلات الملف قبل الإرسال للمختص',
            isSuccess: false,
          );
        }
        return;
      }
    }

    await _applyReturnToSpecialistStatus();
    widget.controller.enqueueSyncAfterSave(
        syncContext: 'إرجاع للمختص', explicitDocumentId: documentId);
    if (mounted) {
      setState(() {
        _clearPendingAnnotations();
      });
      widget.onStateChanged?.call();
      showStatusSnackbar('تم الحفظ', 'تم حفظ المكاتبة وإعادتها للمختص',
          isSuccess: true);
    }
  }

  bool _hasValidTopLevelSelection() {
    return selectedTopLevelId != null &&
        selectedTopLevelId!.isNotEmpty &&
        selectedTopLevelId != 'null';
  }

  String _normalizeTopLevelId(dynamic raw) {
    if (raw == null) return '';
    if (raw is num) {
      final n = raw;
      if (n == n.roundToDouble()) {
        return n.toInt().toString();
      }
      return n.toString();
    }
    final s = raw.toString().trim();
    if (s.endsWith('.0')) {
      final withoutSuffix = s.substring(0, s.length - 2);
      if (int.tryParse(withoutSuffix) != null) {
        return withoutSuffix;
      }
    }
    return s;
  }

  List<Map<String, dynamic>> _dedupeTopLevels(
    List<Map<String, dynamic>> data,
  ) {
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

  String? _resolvedTopLevelDropdownValue(
    List<Map<String, dynamic>> levels,
    String? currentId,
  ) {
    if (levels.isEmpty) return null;
    final ids = levels
        .map((row) => _normalizeTopLevelId(row['civ_id_card_no']))
        .where((id) => id.isNotEmpty)
        .toList();
    if (ids.isEmpty) return null;

    final normalizedCurrent = _normalizeTopLevelId(currentId);
    if (normalizedCurrent.isNotEmpty && ids.contains(normalizedCurrent)) {
      return normalizedCurrent;
    }

    try {
      final savedId = _normalizeTopLevelId(
        myServices.sharedPreferences.getString('last_selected_top_level_sader'),
      );
      if (savedId.isNotEmpty && ids.contains(savedId)) {
        return savedId;
      }
    } catch (_) {}

    return ids.first;
  }

  void _commitTopLevelSelection(String? id, String? name) {
    final normalized = _normalizeTopLevelId(id);
    if (normalized.isEmpty || normalized == 'null') {
      return;
    }
    selectedTopLevelId = normalized;
    selectedTopLevelName = name;
    _topLevelExplicitlyChosen = true;
    try {
      myServices.sharedPreferences
          .setString('last_selected_top_level_sader', normalized);
    } catch (_) {}
  }

  void _clearImplicitTopLevelSelection() {
    if (!_topLevelExplicitlyChosen) {
      selectedTopLevelId = null;
      selectedTopLevelName = null;
    }
  }

  Future<bool> _ensureTopLevelSelected() async {
    final data = await _db.readData('SELECT * FROM top_levels');
    final previewLevels =
        _dedupeTopLevels(List<Map<String, dynamic>>.from(data));
    debugPrint('═══════════════════════════════════════════════════════');
    debugPrint(
      '👑 [TOP-LEVELS][SADER-SAVE] عدد الأشخاص الظاهرين في المستوى الأعلى: ${previewLevels.length}',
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
      _commitTopLevelSelection(
        _normalizeTopLevelId(topLevels.first['civ_id_card_no']),
        topLevels.first['off_name']?.toString(),
      );
      return _hasValidTopLevelSelection();
    }

    final picked = await _showTopLevelPickerDialog(topLevels);
    if (picked == null) {
      return false;
    }

    _commitTopLevelSelection(
      _normalizeTopLevelId(picked['civ_id_card_no']),
      picked['off_name']?.toString(),
    );
    return _hasValidTopLevelSelection();
  }

  Future<Map<String, dynamic>?> _showTopLevelPickerDialog(
    List<Map<String, dynamic>> topLevels,
  ) async {
    final levels = _dedupeTopLevels(topLevels);
    String? pickedId =
        _resolvedTopLevelDropdownValue(levels, selectedTopLevelId);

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
                width: Get.width * 0.4,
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
                    final id = _normalizeTopLevelId(topLevel['civ_id_card_no']);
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
                    setDialogState(() {
                      pickedId = value;
                    });
                  },
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text(
                    'إلغاء',
                    style: TextStyle(color: Colors.red),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColor.primaryColor,
                  ),
                  onPressed: pickedId == null
                      ? null
                      : () {
                          final selected = levels.firstWhere(
                            (item) =>
                                _normalizeTopLevelId(item['civ_id_card_no']) ==
                                pickedId,
                            orElse: () => levels.first,
                          );
                          Navigator.of(dialogContext).pop(selected);
                        },
                  child: const Text(
                    'تأكيد',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<bool> savePdfWithSignature({
    bool allowManualSignature = false,
    bool notifyStatusChange = true,
  }) async {
    final doc = widget.controller.documents.isNotEmpty &&
            widget.controller.currentDocumentIndex.value <
                widget.controller.documents.length
        ? widget
            .controller.documents[widget.controller.currentDocumentIndex.value]
        : null;
    final documentId = doc?.documentId ?? '';

    // التحقق هل المكاتبة موقّعة أو معدّلة محلياً بالفعل
    var isAlreadyEditedLocally = false;
    if (doc != null) {
      if (doc.isChanged == 1 || doc.isConfirmed == 2 || doc.isConfirmed == 1) {
        isAlreadyEditedLocally = true;
      } else {
        try {
          final rows = await _db.readData(
            "SELECT is_changed, is_confirmed, server_synced_at FROM documentsSader WHERE document_id = '$documentId' LIMIT 1",
          );
          if (rows.isNotEmpty) {
            final ch = rows.first['is_changed'];
            final conf = rows.first['is_confirmed'];
            if (ch == 1 || ch == '1' || conf == 2 || conf == '2') {
              isAlreadyEditedLocally = true;
            }
          }
        } catch (_) {}
      }
    }

    if (!hasUnsavedChanges()) {
      if (isAlreadyEditedLocally) {
        // المكاتبة موقعة ومعدلة محلياً مسبقاً — لا نطلب توقيعاً ثانياً ونرفعها مباشرة
        final hasTopLevel = await _ensureTopLevelSelected();
        if (!hasTopLevel) return false;

        widget.controller.enqueueSyncAfterSave(
          syncContext: 'تصديق مسبق',
          explicitDocumentId: documentId,
        );

        if (mounted) {
          if (notifyStatusChange) {
            showStatusSnackbar(
              'تم بنجاح',
              'المكاتبة موقعة بالفعل — تم إرسالها للرفع إلى السيرفر',
              isSuccess: true,
            );
          }
        }
        return true;
      }

      if (mounted) {
        showStatusSnackbar(
          'تنبيه',
          'يجب إضافة توقيع أو تعديل بالقلم قبل التصديق',
          isSuccess: false,
        );
      }
      return false;
    }
    if (isSaving) return false;
    if (originalPdfBytes == null) {
      return false;
    }

    finalizeCurrentStroke();

    final hasTopLevel = await _ensureTopLevelSelected();
    if (!hasTopLevel) {
      return false;
    }

    if (mounted) {
      setState(() {
        isSaving = true;
      });
    }

    try {
      final newPdfBytes = await _buildPdfWithPendingAnnotations();
      if (newPdfBytes == null) {
        if (mounted) {
          setState(() {
            isSaving = false;
          });
        }
        return false;
      }

      await _persistPdfBytesToDisk(newPdfBytes);

      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;

      // Update document status - always use selected top level (default or explicit)
      var exportDate = DateTime.now().toLocal().add(const Duration(hours: 3));
      await _db.updateData('''
        UPDATE documentsSader SET is_confirmed = 2, is_changed = 1, server_synced_at = NULL, last_modified = '$exportDate', top_level = '$selectedTopLevelId'
        WHERE document_id = '$documentId'
      ''');

      // Update the controller's document status using the new method
      if (widget.controller.documents.isNotEmpty &&
          widget.controller.currentDocumentIndex.value <
              widget.controller.documents.length) {
        widget.controller.updateDocumentConfirmationStatus(
          widget.controller.currentDocumentIndex.value,
          2, // Confirmed status
          topLevel: selectedTopLevelId,
        );
      }

      if (mounted) {
        setState(() {
          originalPdfBytes = Uint8List.fromList(newPdfBytes);
          pdfBytesForViewer = Uint8List.fromList(newPdfBytes);
          signatureImage = null;
          signatureLines.clear();
          currentLine.clear();
          isSignaturePlaced = true;
          isSignatureMode = false;
          isDrawingMode = false;
          isSaving = false;
          showControlPanel = false;
          selectedVoiceNoteText = null;
          isVoiceNoteInlineEditing = false;
          isVoiceNoteEditingMode = false;
          isVoiceNoteDragging = false;
          absoluteVoiceNotePosition = null;
          _topLevelExplicitlyChosen = false;
          selectedTopLevelId = null;
          selectedTopLevelName = null;
        });

        // Notify parent widget about state change
        widget.onStateChanged?.call();

        // Notify parent widget about document status change
        if (notifyStatusChange) {
          widget.onDocumentStatusChanged?.call();
        }

        // تحديث الإنبوكس والشارات في الخلفية — لا يوقف النقل
        Future(() async {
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
        });
      }

      widget.controller.enqueueSyncAfterSave(
          syncContext: 'تصديق', explicitDocumentId: documentId);

      if (mounted) {
        pdfViewerController.jumpToPage(pdfViewerController.pageNumber);
        // لما التنقل من الزر (notifyStatusChange=false) الرسالة بتظهر من _navigateToNextDocument
        if (notifyStatusChange) {
          showStatusSnackbar('تم بنجاح', 'تم حفظ التوقيع والتصديق بنجاح',
              isSuccess: true);
        }
      }
      return true;
    } catch (e) {
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
      return false;
    }
  }

  Future<bool> _saveToDocumentFiles(
      String documentId, String filePath, String fileName) async {
    try {
      final escapedId = documentId.replaceAll("'", "''");
      final escapedPath = filePath.replaceAll("'", "''");
      final escapedName = fileName.replaceAll("'", "''");
      final ext =
          path.extension(filePath).replaceFirst('.', '').replaceAll("'", "''");

      await _db.deleteData(
        "DELETE FROM documentFilesSader "
        "WHERE document_id = '$escapedId' AND file_type = '2'",
      );
      await _db.deleteData(
        "DELETE FROM documentFilesSader WHERE file_path = '$escapedPath'",
      );

      await _db.insertData(
        '''
          INSERT INTO documentFilesSader (
            document_id, file_path, file_type, file_extention, file_name
          ) VALUES (
            '$escapedId', '$escapedPath', '2', '$ext', '$escapedName'
          )
        ''',
      );

      // Update the controller's mainDocument to reflect the new file
      if (widget.controller.mainDocument.isNotEmpty) {
        Map<String, dynamic> updatedDocInfo =
            Map.from(widget.controller.mainDocument.first);
        updatedDocInfo["file_path"] = filePath;
        updatedDocInfo["file_name"] = fileName;
        updatedDocInfo["file_type"] = "2";
        updatedDocInfo["file_extention"] =
            path.extension(filePath).replaceFirst('.', '');

        widget.controller.mainDocument.value = [updatedDocInfo];
      } else {
        widget.controller.mainDocument.value = [
          {
            'document_id': documentId,
            'file_path': filePath,
            'file_name': fileName,
            'file_type': '2',
            'file_extention': ext,
          }
        ];
      }

      logEditedPdfSaved(
        inbox: 'sader',
        documentId: documentId,
        filePath: filePath,
        fileName: fileName,
        saveContext: 'sqlite file_type=2',
      );
      return true;
    } catch (e) {
      print('Error saving to documentFilesSader database: $e');
      return false;
    }
  }

  Future<void> handleSave({bool showConfirmation = true}) async {
    // Only show confirmation popup if requested (from main save button)
    if (showConfirmation) {
      // Show confirmation popup for Sader documents
      var shouldConfirm = await showConfirmationDialog();

      if (shouldConfirm == null) {
        // User cancelled the dialog
        return;
      }

      if (shouldConfirm == 'return_specialist') {
        await returnToSpecialist();
        return;
      }

      int confirmationValue;
      String message;

      if (shouldConfirm == true) {
        if (!hasUnsavedChanges()) {
          if (mounted) {
            showStatusSnackbar(
              'ØªÙ†Ø¨ÙŠÙ‡',
              'ÙŠØ¬Ø¨ Ø¥Ø¶Ø§ÙØ© ØªÙˆÙ‚ÙŠØ¹ Ø£Ùˆ ØªØ¹Ø¯ÙŠÙ„ Ø¨Ø§Ù„Ù‚Ù„Ù… Ù‚Ø¨Ù„ Ø§Ù„ØªØµØ¯ÙŠÙ‚',
              isSuccess: false,
            );
          }
          return;
        }
        await savePdfWithSignature();
        return;
      } else if (shouldConfirm == false) {
        confirmationValue = 1; // لم يتم التصديق
        message = 'تم حفظ المكاتبة بدون تصديق';
      } else if (shouldConfirm == 'pending') {
        confirmationValue = 0; // منتظر التوقيع
        message = 'تم حفظ المكاتبة كمنتظر التوقيع';
      } else {
        // Unexpected value, treat as cancel
        return;
      }

      String documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      var exportDate = DateTime.now().toLocal().add(const Duration(hours: 3));
      await _db.updateData('''
        UPDATE documentsSader SET is_changed = 1, is_confirmed = $confirmationValue, server_synced_at = NULL, last_modified = '$exportDate'
        WHERE document_id = '$documentId'
      ''');

      // Immediately update the document's confirmation status in the controller
      if (widget.controller.documents.isNotEmpty &&
          widget.controller.currentDocumentIndex.value <
              widget.controller.documents.length) {
        // Update the controller's document status using the new method
        widget.controller.updateDocumentConfirmationStatus(
          widget.controller.currentDocumentIndex.value,
          confirmationValue,
        );
        // Also notify the parent inbox controller to refresh the document list
        Future(() async {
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
        });

        // Notify parent widget about document status change
        widget.onDocumentStatusChanged?.call();
      }
      if (confirmationValue == 1 || confirmationValue == 2) {
        final syncContext = confirmationValue == 2
            ? 'تصديق (is_confirmed=2)'
            : 'حفظ بدون تصديق (is_confirmed=1)';
        widget.controller.enqueueSyncAfterSave(
            syncContext: syncContext, explicitDocumentId: documentId);
      }
      // Show success message
      showStatusSnackbar('تم الحفظ', message, isSuccess: true);
    } else {
      // For control panel saves, save without confirmation dialog
      if (signatureImage != null) {
        await savePdfWithSignature();
        setState(() {
          signatureImage = null;
          isSignatureMode = false;
          showControlPanel = false;
        });
        widget.onStateChanged?.call();
      } else if (isDrawingMode || signatureLines.isNotEmpty) {
        await saveDrawing();
        setState(() {
          isDrawingMode = false;
          showControlPanel = false;
        });
        widget.onStateChanged?.call();
      }
    }
  }

  // Update the confirmation dialog method to accept hasSavedSignature parameter
  Future<dynamic> showConfirmationDialog() async {
    final doc = widget
        .controller.documents[widget.controller.currentDocumentIndex.value];

    return await AwesomeDialog(
            context: context,
            width: Get.width * 0.5,
            dialogType: DialogType.warning,
            animType: AnimType.bottomSlide,
            bodyHeaderDistance: 20,
            title: 'إعادة المكاتبة للمختص',
            desc: 'الفرع المختص: ${doc.fromDep}\nالمختص: ${doc.senderWithRank}',
            descTextStyle: TextStyle(
              color: Colors.black,
              fontSize: 16,
              height: 1.5,
            ),
            btnCancel: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade800,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () {
                Navigator.of(context).pop('return_specialist');
              },
              child: const Text('عودة للمختص',
                  style: TextStyle(color: Colors.white)),
            ),
            btnOk: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColor.secondaryColor,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('إلغاء', style: TextStyle(color: Colors.white)),
            ),
            btnOkOnPress: () {})
        .show();
  }

  Future<Uint8List?> handleSaveSignature() async {
    if (_controller.isNotEmpty) {
      final signature = await _controller.toPngBytes();
      if (signature != null) {
        // Convert the signature to have transparency
        final codec = await ui.instantiateImageCodec(signature);
        final frame = await codec.getNextFrame();
        final image = frame.image;

        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        final transparentSignature = byteData!.buffer.asUint8List();

        return transparentSignature;
      }
    } else {
      // Optionally, show a message that signature is empty
      showStatusSnackbar('خطأ', 'من فضلك اضف التوقيع اولا', isSuccess: false);
      return null;
    }
    return null;
  }

  // Function to handle clear action
  void _handleClear() {
    _controller.clear();
  }

  @override
  void dispose() {
    _showPdfViewer = false;
    scrollController.removeListener(_updateSignaturePositionOnScroll);
    scrollController.removeListener(_syncDrawingScrollOffset);
    scrollController.dispose();
    _currentLineNotifier.dispose();
    _drawingScrollOffsetNotifier.dispose();
    _controller.dispose();
    _voiceNoteEditController.dispose();
    super.dispose();
  }

  Widget _buildPenDrawingOverlay() {
    final pageRect = _getPdfPageBoundsInViewport();
    if (pageRect.isEmpty) return const SizedBox.shrink();

    return Positioned(
      left: pageRect.left,
      top: pageRect.top,
      width: pageRect.width,
      height: pageRect.height,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerSignal: (_) {},
        onPointerDown: _onDrawingPointerDown,
        onPointerMove: _onDrawingPointerMove,
        onPointerUp: _onDrawingPointerUp,
        onPointerCancel: _onDrawingPointerCancel,
        child: const SizedBox.expand(),
      ),
    );
  }

  Widget _buildStrokeOverlay() {
    return IgnorePointer(
      child: RepaintBoundary(
        child: ListenableBuilder(
          listenable: Listenable.merge([
            _currentLineNotifier,
            _drawingScrollOffsetNotifier,
          ]),
          builder: (context, _) {
            return CustomPaint(
              painter: SignaturePainterSader(
                lines: _linesForCurrentPage,
                currentLine:
                    isDrawingMode ? _currentLineNotifier.value : const [],
                currentLineColor: currentLineColor,
                currentLineStrokeWidth: currentLineStrokeWidth,
                scrollOffset: _drawingScrollOffsetNotifier.value,
                currentLineUsesViewportCoords: true,
              ),
              size: Size.infinite,
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    _schedulePdfPageGeometryRefresh();

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF002B46) : Colors.grey.shade200,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? Colors.white24 : Colors.grey.shade300,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Expanded(
                child: Stack(
                  key: _pdfAreaKey,
                  children: [
                    if (_showPdfViewer &&
                        widget.controller.pdffi.path.isNotEmpty)
                      Stack(
                        children: [
                          IgnorePointer(
                            ignoring: isDrawingMode,
                            child: NotificationListener<ScrollNotification>(
                              onNotification: _onPdfOuterScrollNotification,
                              child: SingleChildScrollView(
                                controller: scrollController,
                                physics: isDrawingMode
                                    ? const NeverScrollableScrollPhysics()
                                    : const AlwaysScrollableScrollPhysics(),
                                scrollDirection: Axis.vertical,
                                child: _buildPdfViewerScrollChild(),
                              ),
                            ),
                          ),
                          // Saved strokes + active stroke preview (always visible while drawing)
                          if (signatureLines.isNotEmpty || isDrawingMode)
                            _buildStrokeOverlay(),
                          // Interactive drawing layer — hit target limited to PDF page
                          if (isDrawingMode) _buildPenDrawingOverlay(),
                          if (isDrawingMode) _buildOutsidePaperScrollZones(),
                          if (isVoiceNoteInlineEditing)
                            Positioned.fill(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  _commitVoiceNoteInlineEdit();
                                },
                              ),
                            ),
                          // Signature overlay
                          if (signatureImage != null)
                            Positioned(
                              left: signaturePosition.dx,
                              top: signaturePosition.dy,
                              child: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  GestureDetector(
                                    onScaleStart: (details) {
                                      if (isSignatureEditingMode) {
                                        _signaturePinchBaseWidth =
                                            signatureWidth;
                                        _signaturePinchBaseHeight =
                                            signatureHeight;
                                        baseScale = scale;
                                        isDragging = true;
                                      }
                                    },
                                    onScaleUpdate: (details) {
                                      if (isSignatureEditingMode) {
                                        setState(() {
                                          if (details.scale != 1.0) {
                                            final pinchScale =
                                                details.scale.clamp(0.2, 8.0);
                                            signatureWidth =
                                                _signaturePinchBaseWidth *
                                                    pinchScale;
                                            signatureHeight =
                                                _signaturePinchBaseHeight *
                                                    pinchScale;
                                            _clampSignatureDimensionsToPage();
                                          }
                                          final nextContent =
                                              _clampSignatureContentPosition(
                                            _viewportToContent(Offset(
                                              signaturePosition.dx +
                                                  details.focalPointDelta.dx,
                                              signaturePosition.dy +
                                                  details.focalPointDelta.dy,
                                            )),
                                          );
                                          absoluteSignaturePosition =
                                              nextContent;
                                          signaturePosition =
                                              _contentToViewport(nextContent);
                                        });
                                      }
                                    },
                                    onScaleEnd: (details) {
                                      if (isSignatureEditingMode) {
                                        setState(() {
                                          isDragging = false;
                                          final refW = Get.width *
                                              _signatureBaseWidthFactor;
                                          if (refW > 0) {
                                            scale = _clampSignatureScale(
                                                signatureWidth / refW);
                                            baseScale = scale;
                                          }
                                        });
                                      }
                                    },
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: Colors.white.withOpacity(0.9),
                                        border: Border.all(
                                          color: isDragging
                                              ? Colors.red.withOpacity(0.5)
                                              : isSignatureEditingMode
                                                  ? Colors.blue.withOpacity(0.5)
                                                  : Colors.grey
                                                      .withOpacity(0.5),
                                          width: 1,
                                        ),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.all(8),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.center,
                                          children: [
                                            Image.memory(
                                              signatureImage!,
                                              width: signatureWidth,
                                              height: signatureHeight,
                                              fit: BoxFit.contain,
                                            ),
                                            if (signatureWithDate)
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                    top: 4),
                                                child: buildSignatureDateLabel(
                                                  strokeWidth:
                                                      resolveSignatureDateStrokeWidth(
                                                    signatureDateStrokeWidth,
                                                  ),
                                                  color: signatureDateColor,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  if (isSignatureEditingMode) ...[
                                    Positioned(
                                      top: -12,
                                      right: -12,
                                      child: _signatureOverlayCloseButton(
                                        onTap: dismissPendingSignature,
                                      ),
                                    ),
                                    // أزرار +/− للتكبير/التصغير — مُعطّلة؛ التكبير بالأصبعين
                                    // Positioned(
                                    //   bottom: -18,
                                    //   left: -18,
                                    //   child: _signatureOverlayScaleButton(
                                    //     enlarge: false,
                                    //     onTap: () =>
                                    //         _adjustSignatureScale(false),
                                    //   ),
                                    // ),
                                    // Positioned(
                                    //   bottom: -18,
                                    //   right: -18,
                                    //   child: _signatureOverlayScaleButton(
                                    //     enlarge: true,
                                    //     onTap: () =>
                                    //         _adjustSignatureScale(true),
                                    //   ),
                                    // ),
                                  ],
                                ],
                              ),
                            ),
                          if (selectedVoiceNoteText != null)
                            TextAnnotationOverlay(
                              text: selectedVoiceNoteText!,
                              position: voiceNotePosition,
                              scale: voiceNoteScale,
                              width: voiceNoteWidth,
                              height: voiceNoteHeight,
                              isDragging: isVoiceNoteDragging,
                              sizeToContent: true,
                              managerLevel: _currentMgrLevel(),
                              isInlineEditing: isVoiceNoteInlineEditing,
                              editController: _voiceNoteEditController,
                              onLongPress: _beginVoiceNoteInlineEdit,
                              onEditingComplete: _commitVoiceNoteInlineEdit,
                              onTextChanged: (value) {
                                setState(() {
                                  selectedVoiceNoteText = value;
                                  _remeasureVoiceNoteBox();
                                });
                              },
                              onScaleStart: (details) {
                                setState(() {
                                  voiceNoteBaseScale = voiceNoteScale;
                                });
                              },
                              onScaleUpdate: (details) {
                                setState(() {
                                  isVoiceNoteDragging = true;
                                  isVoiceNoteEditingMode = true;
                                  voiceNoteScale =
                                      (voiceNoteBaseScale * details.scale)
                                          .clamp(0.5, 3.0);
                                  _remeasureVoiceNoteBox();
                                  voiceNotePosition = Offset(
                                    voiceNotePosition.dx +
                                        details.focalPointDelta.dx,
                                    voiceNotePosition.dy +
                                        details.focalPointDelta.dy,
                                  );
                                  final scrollOffset =
                                      scrollController.hasClients
                                          ? scrollController.offset
                                          : 0.0;
                                  absoluteVoiceNotePosition = Offset(
                                    voiceNotePosition.dx,
                                    voiceNotePosition.dy + scrollOffset,
                                  );
                                });
                              },
                              onScaleEnd: (details) {
                                setState(() {
                                  isVoiceNoteDragging = false;
                                });
                              },
                            ),
                        ],
                      )
                    else
                      Center(
                        child: CircularProgressIndicator(
                          color: isDark ? Colors.white : Colors.blue.shade900,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),

          if (isDrawingMode) _buildDrawingPenPanel(),
          if (isDrawingMode) _buildDrawingScrollRail(),
          if (isPdfLoaded) _buildPdfPageBadge(),

          // Signature size slider on the right side
          // if (signatureImage != null && !isDrawingMode)
          //   Positioned(
          //     right: 8,
          //     top: 60,
          //     bottom: 100,
          //     child: _buildSignatureSideControls(),
          //   ),

          // Page navigator + manual zoom (top of panel)
          // if (isPdfLoaded)
          //   Positioned(
          //     bottom: 0,
          //     right: 0,
          //     child: _buildPdfPageNavigatorPanel(
          //       zoomAlign: CrossAxisAlignment.center,
          //     ),
          //   ),
        ],
      ),
    );
  }

  void _scrollByDragDelta(double delta, {double factor = 2.0}) {
    if (!scrollController.hasClients) return;
    final maxScroll = scrollController.position.maxScrollExtent;
    if (maxScroll <= 0) return;
    final nextOffset =
        (scrollController.offset - delta * factor).clamp(0.0, maxScroll);
    scrollController.jumpTo(nextOffset);
    if (mounted) setState(() {});
  }

  Widget _buildOutsidePaperScrollCapture() {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerSignal: (event) {
        if (event is PointerScrollEvent) {
          _scrollByDragDelta(-event.scrollDelta.dy, factor: 1.2);
        }
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: (details) {
          _scrollByDragDelta(details.delta.dy);
        },
        child: const SizedBox.expand(),
      ),
    );
  }

  Widget _buildOutsidePaperScrollZones() {
    final page = _getPdfPageBoundsInViewport();
    if (page.width <= 0 || page.height <= 0) {
      return const SizedBox.shrink();
    }

    const minZone = 8.0;
    final viewportW = _viewportWidth > 0 ? _viewportWidth : page.right;
    final rightReserve = _drawingPenPanelWidth + 4;
    final rightMarginW =
        (viewportW - page.right - rightReserve).clamp(0.0, viewportW);

    return Stack(
      children: [
        if (page.left >= minZone)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: page.left,
            child: _buildOutsidePaperScrollCapture(),
          ),
        if (rightMarginW >= minZone)
          Positioned(
            left: page.right,
            top: 0,
            bottom: 0,
            width: rightMarginW,
            child: _buildOutsidePaperScrollCapture(),
          ),
        if (page.top >= minZone)
          Positioned(
            left: page.left,
            top: 0,
            width: page.width,
            height: page.top,
            child: _buildOutsidePaperScrollCapture(),
          ),
        Positioned(
          left: page.left,
          top: page.bottom,
          width: page.width,
          bottom: 0,
          child: _buildOutsidePaperScrollCapture(),
        ),
      ],
    );
  }

  Widget _buildDrawingPenPanel() {
    return Positioned(
      right: _drawingScrollRailWidth + _drawingSideControlsGap + 2,
      top: 60,
      child: _buildPenSideControls(),
    );
  }

  Widget _buildPenSideControls() {
    const penColors = [
      AppColor.pdfBurnGreen,
      AppColor.pdfBurnRed,
      Colors.black,
      AppColor.pdfBurnBlue,
      Colors.white,
    ];
    final colors = isMarkerMode ? _markerColors : penColors;
    final selectedColor = isMarkerMode ? markerColor : drawingColor;

    return SizedBox(
      width: _drawingPenPanelWidth,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey.shade300),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.12),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [
            isMarkerMode
                ? const FaIcon(
                    FontAwesomeIcons.highlighter,
                    size: 13,
                    color: AppColor.primaryColor,
                  )
                : const Icon(
                    Icons.edit,
                    size: 14,
                    color: AppColor.primaryColor,
                  ),
            const SizedBox(height: 4),
            ...colors.map(
              (color) => Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: GestureDetector(
                  onTap: () {
                    setState(() {
                      if (isMarkerMode) {
                        markerColor = color;
                        currentLineColor =
                            color.withValues(alpha: _markerAlpha);
                      } else {
                        drawingColor = color;
                        currentLineColor = color;
                        _savePenSettings();
                      }
                      isEraserMode = false;
                    });
                  },
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color:
                          isMarkerMode ? color.withValues(alpha: 0.55) : color,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selectedColor.toARGB32() == color.toARGB32()
                            ? Colors.blue.shade900
                            : Colors.grey.shade400,
                        width: selectedColor.toARGB32() == color.toARGB32()
                            ? 2.5
                            : 1,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 2),
            Divider(height: 8, color: Colors.grey.shade300),
            const Text(
              'سمك',
              style: TextStyle(fontSize: 9, color: AppColor.primaryColor),
            ),
            _buildStrokeWidthButton(
              icon: Icons.add,
              enabled: drawingStrokeWidth < 10,
              onTap: () => _changeDrawingStrokeWidth(0.5),
            ),
            Container(
              width: 28,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                drawingStrokeWidth.toStringAsFixed(1),
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: Colors.blue.shade900,
                ),
              ),
            ),
            _buildStrokeWidthButton(
              icon: Icons.remove,
              enabled: drawingStrokeWidth > 0.5,
              onTap: () => _changeDrawingStrokeWidth(-0.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStrokeWidthButton({
    required IconData icon,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return IconButton(
      tooltip: icon == Icons.add ? 'زيادة سمك القلم' : 'تقليل سمك القلم',
      onPressed: enabled ? onTap : null,
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(width: 32, height: 30),
      icon: Icon(icon, size: 18),
      color: AppColor.primaryColor,
      disabledColor: Colors.grey.shade300,
    );
  }

  void _changeDrawingStrokeWidth(double delta) {
    final value = (drawingStrokeWidth + delta).clamp(0.5, 10.0).toDouble();
    if (value == drawingStrokeWidth) return;
    setState(() {
      drawingStrokeWidth = value;
      currentLineStrokeWidth =
          isMarkerMode ? value * _markerWidthFactor : value;
    });
    _savePenSettings();
  }

  Widget _buildDrawingScrollRail() {
    return Positioned(
      right: 2,
      top: 60,
      bottom: 100,
      width: _drawingScrollRailWidth,
      child: LayoutBuilder(
        builder: (context, constraints) {
          return AnimatedBuilder(
            animation: scrollController,
            builder: (context, _) {
              final hasScroll = scrollController.hasClients &&
                  scrollController.position.maxScrollExtent > 0;
              final maxScroll =
                  hasScroll ? scrollController.position.maxScrollExtent : 0.0;
              final viewport = hasScroll
                  ? scrollController.position.viewportDimension
                  : constraints.maxHeight;
              final contentExtent = viewport + maxScroll;
              final thumbHeight = (hasScroll
                      ? constraints.maxHeight * viewport / contentExtent
                      : constraints.maxHeight)
                  .clamp(36.0, constraints.maxHeight)
                  .toDouble();
              final travel = constraints.maxHeight - thumbHeight;
              final thumbTop = hasScroll && travel > 0
                  ? scrollController.offset / maxScroll * travel
                  : 0.0;

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onVerticalDragUpdate: !hasScroll || travel <= 0
                    ? null
                    : (details) {
                        final next = (scrollController.offset +
                                details.delta.dy / travel * maxScroll)
                            .clamp(0.0, maxScroll)
                            .toDouble();
                        scrollController.jumpTo(next);
                      },
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.black12),
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        left: 3,
                        right: 3,
                        top: thumbTop,
                        height: thumbHeight,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: hasScroll
                                ? AppColor.primaryColor
                                : Colors.grey.shade300,
                            borderRadius: BorderRadius.circular(9),
                            boxShadow: hasScroll
                                ? const [
                                    BoxShadow(
                                      color: Colors.black26,
                                      blurRadius: 3,
                                    ),
                                  ]
                                : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _savePenSettings() async {
    try {
      await myServices.sharedPreferences
          .setDouble('pen_stroke_width', drawingStrokeWidth);
      await myServices.sharedPreferences
          .setInt('sader_pen_color_value', drawingColor.value);
    } catch (_) {}
  }

  Future<void> _loadPenSettings() async {
    try {
      final prefs = myServices.sharedPreferences;
      // مفتاح موحّد مع الوارد — مع توافق للمفتاح القديم إن وُجد فقط.
      final savedStrokeWidth = prefs.getDouble('pen_stroke_width') ??
          prefs.getDouble('sader_pen_stroke_width');
      if (savedStrokeWidth != null && mounted) {
        setState(() {
          drawingStrokeWidth = savedStrokeWidth;
          currentLineStrokeWidth = savedStrokeWidth;
        });
      }
    } catch (_) {}
  }

  Widget _buildSignatureSideControls() {
    return Container(
      width: 48,
      padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.12),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Icon(Icons.draw, size: 14, color: Colors.blue.shade900),
          const SizedBox(height: 4),
          Text(
            scale.toStringAsFixed(1),
            style: TextStyle(
              fontSize: 9,
              fontWeight: FontWeight.bold,
              color: Colors.blue.shade900,
            ),
          ),
          Expanded(
            child: RotatedBox(
              quarterTurns: 3,
              child: Slider(
                value: _clampSignatureScale(scale),
                min: _signatureScaleMin,
                max: _signatureScaleMax,
                activeColor: Colors.blue.shade900,
                onChanged: (value) {
                  setState(() {
                    scale = value;
                    baseScale = value;
                    _applySignatureDisplaySize();
                  });
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  bool _isColorSelected(Color selectedColor, Color targetColor) {
    if (selectedColor == targetColor) return true;
    final redDiff = (selectedColor.red - targetColor.red).abs();
    final greenDiff = (selectedColor.green - targetColor.green).abs();
    final blueDiff = (selectedColor.blue - targetColor.blue).abs();
    return redDiff <= 15 && greenDiff <= 15 && blueDiff <= 15;
  }

  Future<void> _saveSignatureSettings(Color color, double strokeWidth) async {
    try {
      await myServices.sharedPreferences
          .setString('sader_last_signature_color', color.value.toString());
      await myServices.sharedPreferences
          .setDouble('sader_last_stroke_width', strokeWidth);
    } catch (e) {
      print('Error saving sader signature settings: $e');
    }
  }

  // Load the last selected color and stroke width for sader
  Future<Map<String, dynamic>> _loadSignatureSettings() async {
    final defaultSigColor = _defaultSignatureColor;
    try {
      final strokeWidth =
          myServices.sharedPreferences.getDouble('sader_last_stroke_width');
      return {'color': defaultSigColor, 'strokeWidth': strokeWidth ?? 10.0};
    } catch (e) {
      print('Error loading sader signature settings: $e');
      return {'color': defaultSigColor, 'strokeWidth': 10.0};
    }
  }
}
