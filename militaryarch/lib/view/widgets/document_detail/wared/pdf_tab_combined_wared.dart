// ignore_for_file: public_member_api_docs, sort_constructors_first
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/admin/import_signatures_controller.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/database/db_handler.dart';
import 'package:newmsdcarcheive/core/database/wared_inbox_scope.dart';
import 'package:newmsdcarcheive/core/sync/sync_pdf_file_resolver.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/core/services/app_settings_service.dart';
import 'package:newmsdcarcheive/core/services/connection_service.dart';
import 'package:newmsdcarcheive/core/api/app_mode.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/core/utils/signature_date_overlay.dart';
import 'package:newmsdcarcheive/model/branch_model.dart';
import 'package:newmsdcarcheive/model/document_model.dart';
import 'package:newmsdcarcheive/model/signature_model.dart' as sig_model;
import 'package:newmsdcarcheive/controller/document_details_controller_wared.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/document_action_dialog_style.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/manual_signature_confirm_dialog.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/distibution_dailog.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/tasherat_dialog.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/wared/document_wared.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as path;
import 'package:signature/signature.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as pdf;
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import 'package:image/image.dart' as img; // Add this import at the top
import 'package:newmsdcarcheive/view/widgets/document_detail/signature_library_card.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/signature_rename_dialog.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/pdf_page_burn_frame.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/stroke_rendering.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/text_annotation_overlay.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/voice_note_pdf.dart';
import 'package:newmsdcarcheive/view/widgets/voice_note_record_dialog.dart';

// 1. Add DrawnLine class at the top (after imports):
class DrawnLineWared {
  final List<Offset> points;
  final Color color;
  final double strokeWidth;

  /// رقم صفحة الـ PDF (1-based) اللي اتْرسم عليها الخط.
  final int pageNumber;
  DrawnLineWared({
    required this.points,
    required this.color,
    required this.strokeWidth,
    this.pageNumber = 1,
  });
}

class PdfTabCombinedWared extends StatefulWidget {
  final DocumentDetailsControllerWared controller;
  final VoidCallback? onStateChanged;
  final VoidCallback? onOpenFullscreen;

  const PdfTabCombinedWared({
    super.key,
    required this.controller,
    this.onStateChanged,
    this.onOpenFullscreen,
  });

  @override
  State<PdfTabCombinedWared> createState() => PdfTabCombinedState();
}

class PdfTabCombinedState extends State<PdfTabCombinedWared> {
  // Make this constructor globally accessible
  static PdfTabCombinedState? of(BuildContext context) =>
      context.findAncestorStateOfType<PdfTabCombinedState>();

  // Static reference to the current instance
  static PdfTabCombinedState? _currentInstance;
  final PdfViewerController pdfViewerController = PdfViewerController();
  double _manualZoomLevel = 1.0;
  bool _isSettingZoomProgrammatically = false;
  Uint8List? pdfBytesForViewer;
  Uint8List? originalPdfBytes;
  Uint8List? signatureImage;

  // Track the last signature that was actually added to the document
  Uint8List? lastAddedSignature;
  bool signatureWithDate = false;
  double? signatureDateStrokeWidth;
  Color? signatureDateColor;
  bool lastAddedSignatureWithDate = false;
  double? lastAddedSignatureDateStrokeWidth;
  Color? lastAddedSignatureDateColor;
  String? selectedBranchesText;
  String? selectedTasheratText;
  bool followUpEnabled = false;
  String? followUpDate;
  String? selectedManagerNotesText;
  Offset managerNotesPosition = const Offset(100, 100);
  Offset managerNotesBaseScale = const Offset(100, 200);

  // Deputy notes variables (for manager to see deputy's notes)
  String? selectedDeputyNotesText;
  Offset deputyNotesPosition = const Offset(100, 150);
  Offset deputyNotesBaseScale = const Offset(100, 250);

  Offset textPosition = const Offset(100, 200);
  Offset tasheratPosition = const Offset(100, 200);
  String? selectedVoiceNoteText;
  Offset voiceNotePosition = const Offset(100, 280);
  bool isVoiceNoteDragging = false;
  bool isVoiceNoteEditingMode = false;
  bool isVoiceNoteInlineEditing = false;
  final TextEditingController _voiceNoteEditController =
      TextEditingController();
  bool isTextDragging = false;
  bool isTextEditingMode = false;
  bool isTasheratDragging = false;
  bool isTasheratEditingMode = false;
  bool isTasheratInlineEditing = false;
  final TextEditingController _tasheratEditController = TextEditingController();
  bool isSignatureEditingMode = false;
  bool isManagerNotesDragging = true;

  double textWidth = 120;
  double textHeight = 60;
  double tasheratWidth = 120;
  double tasheratHeight = 60;
  double voiceNoteWidth = 120;
  double voiceNoteHeight = 60;
  double voiceNoteScale = 1.0;
  double voiceNoteBaseScale = 1.0;
  double managerNotesWidth = 120;
  double managerNotesHeight = 60;
  double deputyNotesWidth = 120;
  double deputyNotesHeight = 60;
  double textScale = 1.0;
  double textBaseScale = 1.0;
  double tasheratScale = 1.0;
  double tasheratBaseScale = 2.0;
  bool isSaving = false;
  final SqlDb _db = SqlDb();
  MyServices myServices = Get.find<MyServices>();

  static const Color _defaultDrawingColor = AppColor.pdfBurnRed;
  static const double _defaultDrawingStrokeWidth = 2.0;

  // Drawing mode variables
  List<DrawnLineWared> signatureLines = [];
  List<Offset> currentLine = [];
  final ValueNotifier<List<Offset>> _currentLineNotifier =
      ValueNotifier<List<Offset>>([]);
  final ValueNotifier<double> _drawingScrollOffsetNotifier =
      ValueNotifier<double>(0);
  int? _activeDrawingPointerId;
  Color currentLineColor = _defaultDrawingColor;
  double currentLineStrokeWidth = _defaultDrawingStrokeWidth;
  bool isDrawing = false;
  bool isDrawingMode = false;
  bool isEraserMode = false;

  /// false = قلم، true = ماركر (هايلايتر).
  bool isMarkerMode = false;
  Color drawingColor = _defaultDrawingColor;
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

  int get _viewerPageNumber {
    final n = pdfViewerController.pageNumber;
    final count = pdfViewerController.pageCount;
    if (n < 1) return 1;
    if (count > 0 && n > count) return count;
    return n;
  }

  List<DrawnLineWared> get _linesForCurrentPage =>
      signatureLines.where((l) => l.pageNumber == _viewerPageNumber).toList();

  Size? _pdfPageSize;
  Rect _pdfPageContentRect = Rect.zero;
  double _viewportWidth = 0;
  double _scrollContentHeight = 0;
  static const double _drawingPenPanelWidth = 48.0;
  static const double _drawingScrollRailWidth = 22.0;
  static const double _drawingSideControlsGap = 6.0;
  late SignatureController _controller;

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
  static const double _signatureDefaultScale = 0.12;
  static const double _signatureInitialPlacementFactor = 0.32;
  static const double _signatureBaseWidthFactor = 0.40;
  static const double _signatureBaseHeightFactor = 0.25;
  static const double _signatureMaxHeightCap = 200.0;
  static const double _signatureMaxPageWidthFraction = 0.45;
  static const double _signatureScaleMin = 0.10;
  static const double _signatureScaleMax = 8.0;
  // static const double _signatureScaleFactor = 1.12; // لأزرار +/− المعطّلة
  static const double _signatureMinDisplayWidth = 28.0;
  static const double _signatureMinDisplayHeight = 20.0;
  double scale = _signatureDefaultScale;
  double? _signatureAspectRatio;
  double _signaturePinchBaseWidth = 150;
  double _signaturePinchBaseHeight = 60;

  static const double _signatureDialogCanvasWidthFactor = 0.81;
  static const double _signatureDialogCanvasHeightFactor = 0.55;
  static const double _signatureOverlayPadding = 8.0;
  static const double _signatureOverlayBorderWidth = 1.0;
  double baseScale = _signatureDefaultScale;

  final ImportSignaturesController importSignaturesController =
      Get.put(ImportSignaturesController());

  final GlobalKey _pdfAreaKey = GlobalKey(); // Add this line

  // Add these variables at the top of the class
  bool isPdfLoaded = false; // Add this to track PDF loading state
  ScrollController scrollController = ScrollController();

  // Store the absolute position of the signature (relative to PDF content)
  Offset? absoluteSignaturePosition;

  // Store the absolute position of the text (relative to PDF content)
  Offset? absoluteTextPosition;

  // Store the absolute position of the tasherat (relative to PDF content)
  Offset? absoluteTasheratPosition;
  Offset? absoluteVoiceNotePosition;

  // Store the absolute position of the manager notes (relative to PDF content)
  Offset? absoluteManagerNotesPosition;
  Offset? absoluteDeputyNotesPosition;

  // Cache for pending functions to avoid repeated SharedPreferences calls
  bool? _cachedHasPendingText;
  bool? _cachedHasPendingSignature;
  bool? _cachedHasPendingDrawings;
  bool? _cachedHasPendingTasherat;
  bool? _cachedHasTemporaryTasherat;

  // Cache for decoded signature images to avoid repeated Image.memory decoding
  ui.Image? _cachedSignatureImage;
  ui.Image? _cachedTemporarySignatureImage;
  int? _cachedSignatureImageKey;

  int _signatureImageCacheKey(Uint8List bytes) => Object.hashAll(bytes);

  // Helper method to get cached signature image
  Future<ui.Image?> _getCachedSignatureImage() async {
    if (signatureImage == null) {
      return null;
    }

    final bytesKey = _signatureImageCacheKey(signatureImage!);
    if (_cachedSignatureImage != null && _cachedSignatureImageKey == bytesKey) {
      return _cachedSignatureImage;
    }

    _cachedSignatureImage?.dispose();
    _cachedSignatureImage = null;
    _cachedSignatureImageKey = null;

    try {
      final codec = await ui.instantiateImageCodec(signatureImage!);
      final frame = await codec.getNextFrame();
      _cachedSignatureImage = frame.image;
      _cachedSignatureImageKey = bytesKey;
      return _cachedSignatureImage;
    } catch (e) {
      print('Error decoding signature image: $e');
      return null;
    }
  }

  // Helper method to get cached temporary signature image
  Future<ui.Image?> _getCachedTemporarySignatureImage(
      Uint8List imageBytes) async {
    if (_cachedTemporarySignatureImage != null) {
      return _cachedTemporarySignatureImage;
    }

    try {
      final codec = await ui.instantiateImageCodec(imageBytes);
      final frame = await codec.getNextFrame();
      _cachedTemporarySignatureImage = frame.image;
      return _cachedTemporarySignatureImage;
    } catch (e) {
      print('Error decoding temporary signature image: $e');
      return null;
    }
  }

  // Method to clear image caches when signature changes
  void _clearSignatureImageCaches() {
    _cachedSignatureImage?.dispose();
    _cachedTemporarySignatureImage?.dispose();
    _cachedSignatureImage = null;
    _cachedTemporarySignatureImage = null;
    _cachedSignatureImageKey = null;
  }

  // Public method to clear signature image caches
  void clearSignatureImageCaches() {
    _clearSignatureImageCaches();
  }

  // Custom widget for cached signature image
  Widget _buildCachedSignatureImage({
    required Uint8List imageBytes,
    required double width,
    required double height,
    required BoxFit fit,
  }) {
    final bytesKey = _signatureImageCacheKey(imageBytes);
    // Image.memory avoids disposed-ui.Image blanks from FutureBuilder/CustomPaint cache.
    return Image.memory(
      imageBytes,
      key: ValueKey<int>(bytesKey),
      width: width,
      height: height,
      fit: fit,
      gaplessPlayback: true,
      filterQuality: FilterQuality.medium,
    );
  }

  // Custom widget for cached temporary signature image
  Widget _buildCachedTemporarySignatureImage({
    required Uint8List imageBytes,
    required double width,
    required double height,
    required BoxFit fit,
  }) {
    return FutureBuilder<ui.Image?>(
      future: _getCachedTemporarySignatureImage(imageBytes),
      builder: (context, snapshot) {
        if (snapshot.hasData && snapshot.data != null) {
          return CustomPaint(
            size: Size(width, height),
            painter: CachedImagePainter(snapshot.data!),
          );
        } else {
          // Fallback to Image.memory if caching fails
          return Image.memory(
            imageBytes,
            width: width,
            height: height,
            fit: fit,
          );
        }
      },
    );
  }

  // Temporary storage variables for signature and text
  bool isShowingTemporaryOverlay = false;
  String? temporaryOverlayType; // 'signature', 'text', or 'tasherat'

  // Fixed font size for all overlays and PDF
  static const double fixedTextFontSize = 12.0;

  // Add selectedSignatureId as class variable for signature dialog
  RxString selectedSignatureName = RxString(''); // Use name instead of ID

  // Variable to store last drawn signature for quick signature use
  Uint8List? lastDrawnSignatureBytes;

  @override
  void initState() {
    super.initState();
    _currentInstance = this; // Set static reference
    _loadPdf();
    applyDefaultPenSettings();
    _loadPenSettings();
    _loadFollowUpFromCurrentDocument();

    // Default color based on manager level: Red for manager (1) / unknown, Green for deputy (2)
    final defaultColor = widget.controller.isDeputyLevel
        ? AppColor.pdfBurnGreen
        : AppColor.pdfBurnRed;
    _controller = SignatureController(
      penStrokeWidth: 10,
      penColor: defaultColor,
      exportBackgroundColor: Colors.transparent,
    );

    scrollController.addListener(_updateSignaturePositionOnScroll);
    scrollController.addListener(_syncDrawingScrollOffset);
    scrollController.addListener(_onScrollRepaintPageOverlay);

    // Initialize dimensions using scaling methods
    signatureWidth = getScaledSignatureWidth(scale);
    signatureHeight = getScaledSignatureHeight(scale);
    // For text, reset to defaults since selectedBranchesText will be null
    textWidth = 120.0;
    textHeight = 60.0;
    _loadTemporarySignature();

    // أرشيف الوارد PDF يحتوي التوزيعات/التأشيرات "محروقة" داخل الملف،
    // فلا نعرض أو نحمل overlays الخاصة بهم.
    final bool isArchiveReadOnly = widget.controller.isReadOnly;
    if (isArchiveReadOnly) {
      selectedBranchesText = null;
      selectedTasheratText = null;
      selectedVoiceNoteText = null;
      selectedManagerNotesText = null;
      selectedDeputyNotesText = null;
      _cachedHasPendingText = false;
      _cachedHasPendingTasherat = false;
      _cachedHasTemporaryTasherat = false;
    } else {
      if (widget.controller.isLeadership) {
        _loadTemporaryText();
        _loadTemporaryTasherat();
      }
    }
    _loadTemporaryDrawings();

    // التوزيعات/التأشيرات متحرقة في الـ PDF — لا تُعرض overlays تلقائيًا عند الفتح.
    // المستخدم يفتحها بالنقر للتعديل فقط.
    // if (!isArchiveReadOnly) {
    //   _loadIsDistributed();
    // }
    // if (!isArchiveReadOnly) {
    //   _loadManagerLevelAndNotes();
    // }
    if (!isArchiveReadOnly) {
      _ensureManagerLevelLoaded();
    }
  }

  /// يضمن تحميل mgr_level قبل الألوان/الحفظ (مع تحديث لون القلم الافتراضي).
  Future<void> _ensureManagerLevelLoaded() async {
    await widget.controller.getManagerLevel();
    if (!mounted) return;
    setState(() {
      applyDefaultPenSettings();
    });
  }

  Future<void> _loadManagerLevelAndNotes() async {
    if (widget.controller.isReadOnly) return;
    await widget.controller.getManagerLevel();

    // Load notes based on manager level
    // Deputy (level 2) sees manager notes, Manager (level 1) sees deputy notes
    if (widget.controller.managerLevel.value == "2") {
      _loadManagerNotes();
    } else if (widget.controller.managerLevel.value == "1") {
      _loadDeputyNotes();
    }
  }

  void _loadFollowUpFromCurrentDocument() {
    if (widget.controller.documents.isEmpty) return;
    final idx = widget.controller.currentDocumentIndex.value;
    if (idx < 0 || idx >= widget.controller.documents.length) return;
    final doc = widget.controller.documents[idx];
    final draft = widget.controller.followUpDraftFor(doc.documentId);
    if (draft != null) {
      followUpEnabled = draft.enabled;
      followUpDate = draft.date;
      if (!followUpEnabled) followUpDate = null;
      return;
    }
    followUpEnabled = doc.followUpFlag == 1;
    followUpDate = doc.followUpDate;
    if (!followUpEnabled) followUpDate = null;
  }

  Future<void> _loadManagerNotes() async {
    if (widget.controller.isReadOnly) return;
    final doc = widget
        .controller.documents[widget.controller.currentDocumentIndex.value];
    var notes = doc.managerNotes.trim();
    if (notes.isEmpty) {
      final result = await _db.readData(
          "SELECT manager_notes FROM ${widget.controller.documentsTable} WHERE document_id = '${doc.documentId}'");
      if (result.isNotEmpty) {
        notes = result.first['manager_notes']?.toString().trim() ?? '';
      }
    }
    if (notes.isNotEmpty && notes != 'null') _autoShowManagerNotesText();
  }

  Future<void> _loadDeputyNotes() async {
    if (widget.controller.isReadOnly) return;
    final doc = widget
        .controller.documents[widget.controller.currentDocumentIndex.value];
    var notes = doc.deputyNotes.trim();
    if (notes.isEmpty) {
      final result = await _db.readData(
          "SELECT deputy_notes FROM ${widget.controller.documentsTable} WHERE document_id = '${doc.documentId}'");
      if (result.isNotEmpty) {
        notes = result.first['deputy_notes']?.toString().trim() ?? '';
      }
    }
    if (notes.isNotEmpty && notes != 'null') _autoShowDeputyNotesText();
  }

  Future<void> _loadIsDistributed() async {
    await widget.controller.getManagerLevel();
    final doc = widget
        .controller.documents[widget.controller.currentDocumentIndex.value];

    var isDistributed = doc.isDistributed;
    var isChanged = 0;
    String? serverSyncedAt;

    final result = await _db.readData(
        "SELECT is_distributed, is_changed, server_synced_at FROM ${widget.controller.documentsTable} WHERE document_id = '${doc.documentId}'");
    if (result.isNotEmpty) {
      final row = result.first;
      final value = row['is_distributed'];
      if (value is num) {
        isDistributed = value.toInt();
      } else {
        isDistributed = int.tryParse(value?.toString() ?? '') ?? isDistributed;
      }

      final changedValue = row['is_changed'];
      if (changedValue is num) {
        isChanged = changedValue.toInt();
      } else {
        isChanged = int.tryParse(changedValue?.toString() ?? '') ?? 0;
      }

      serverSyncedAt = row['server_synced_at']?.toString();
    }

    final shouldAutoShow = isDistributed == 0 ||
        await _shouldAutoShowServerDistributions(
          doc.documentId,
          isChanged: isChanged,
          serverSyncedAt: serverSyncedAt,
        );

    if (shouldAutoShow && widget.controller.isLeadership) {
      _autoShowDistributionText();
    }
  }

  /// Server-imported distributions are not burned into the downloaded PDF yet.
  /// Skip overlay only after the user saved locally (is_changed + no server_synced_at).
  Future<bool> _shouldAutoShowServerDistributions(
    String documentId, {
    required int isChanged,
    required String? serverSyncedAt,
  }) async {
    if (isChanged == 1 &&
        (serverSyncedAt == null || serverSyncedAt.trim().isEmpty)) {
      return false;
    }

    final rows = await _db.readData(
        "SELECT 1 FROM ${widget.controller.distributionsTable} WHERE document_id = '$documentId' LIMIT 1");
    return rows.isNotEmpty;
  }

  void _onScrollRepaintPageOverlay() {
    if (isDrawingMode && mounted) {
      setState(() {});
    }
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

  Widget _buildPdfPageControls() {
    // تم نقل أدوات تقليب الصفحات والوضع الرأسي لشريط الأدوات على اليسار في كافة الأوضاع (العادية والأرشيف)
    return const SizedBox.shrink();
  }

  double get _layoutWidth =>
      _viewportWidth > 0 ? _viewportWidth : Get.width * 0.76;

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
        '[PDF-ROTATION][WARED] reason=$reason file=$fileName pages=$pageCount',
      );
      var hasNonZero = false;
      for (var i = 0; i < pageCount; i++) {
        final page = doc.pages[i];
        final rotation = page.rotation;
        final size = page.size;
        final nonZero = rotation != pdf.PdfPageRotateAngle.rotateAngle0;
        if (nonZero) hasNonZero = true;
        print(
          '[PDF-ROTATION][WARED] page=${i + 1} '
          'size=${size.width.toStringAsFixed(1)}x${size.height.toStringAsFixed(1)} '
          'rotation=$rotation'
          '${nonZero ? ' ⚠ non-zero' : ''}',
        );
      }
      print(
        '[PDF-ROTATION][WARED] summary file=$fileName '
        '${hasNonZero ? 'HAS_ROTATION_ISSUE' : 'rotation_ok'}',
      );
      doc.dispose();
    } catch (e) {
      print('[PDF-ROTATION][WARED] failed: $e');
    }
  }

  void _logBurnDiag(String message) {
    print('[BURN-DIAG] $message');
  }

  /// MediaBox / CropBox / Rotate من بايتات الملف. الأرقام بس، من غير نص المكاتبة.
  void _debugLogPdfStructure(Uint8List bytes) {
    _logBurnDiag('========== START ==========');
    _logBurnDiag(
        'file=${path.basename(widget.controller.pdffi.path)} bytes=${bytes.length} doc=${_currentSaveDocId()}');
    try {
      final latin = latin1.decode(bytes, allowInvalid: true);
      final encrypted = latin.contains('/Encrypt');
      _logBurnDiag(
          'header=${latin.substring(0, math.min(8, latin.length))} encrypt=$encrypted');
      final boxRe = RegExp(
        r'/(MediaBox|CropBox|BleedBox|TrimBox)\s*(\[[^\]]{0,120}\]|\d+\s+\d+\s+R)',
      );
      final boxes = boxRe.allMatches(latin).take(24).toList();
      if (boxes.isEmpty) {
        _logBurnDiag('boxes=NONE (غالباً مراجع غير مباشرة)');
      } else {
        for (final match in boxes) {
          _logBurnDiag('box /${match.group(1)} ${match.group(2)}');
        }
        if (boxRe.allMatches(latin).length > boxes.length) {
          _logBurnDiag(
              'boxes truncated, total=${boxRe.allMatches(latin).length}');
        }
      }
      final rotateRe = RegExp(r'/Rotate\s+(-?\d+)');
      final rotates =
          rotateRe.allMatches(latin).take(12).map((m) => m.group(1)).toList();
      _logBurnDiag(
          'rotateEntries=${rotates.isEmpty ? 'NONE' : rotates.join(',')} count=${rotateRe.allMatches(latin).length}');
    } catch (e) {
      _logBurnDiag('structure parse failed: $e');
    }
  }

  void _logBurnPageContext({
    required pdf.PdfPage page,
    required int pageNumber,
    required int totalPages,
  }) {
    _refreshPdfPageGeometry();
    final scroll =
        scrollController.hasClients ? scrollController.offset : double.nan;
    final box = _pdfAreaKey.currentContext?.findRenderObject() as RenderBox?;
    Size? graphicsSize;
    try {
      graphicsSize = page.graphics.size;
    } catch (e) {
      _logBurnDiag('graphics.size failed: $e');
    }
    _logBurnDiag(
      'page=$pageNumber/$totalPages viewerPage=${pdfViewerController.pageNumber} '
      'pageSize=${page.size.width.toStringAsFixed(2)}x${page.size.height.toStringAsFixed(2)} '
      'rotation=${page.rotation} '
      'graphicsSize=${graphicsSize == null ? 'null' : '${graphicsSize.width.toStringAsFixed(2)}x${graphicsSize.height.toStringAsFixed(2)}'} '
      'cachedPdfSize=${_pdfPageSize == null ? 'null' : '${_pdfPageSize!.width.toStringAsFixed(2)}x${_pdfPageSize!.height.toStringAsFixed(2)}'} '
      'contentRect=${_pdfPageContentRect.left.toStringAsFixed(1)},${_pdfPageContentRect.top.toStringAsFixed(1)} ${_pdfPageContentRect.width.toStringAsFixed(1)}x${_pdfPageContentRect.height.toStringAsFixed(1)} '
      'viewport=${box == null || !box.hasSize ? 'null' : '${box.size.width.toStringAsFixed(1)}x${box.size.height.toStringAsFixed(1)}'} '
      'scroll=${scroll.isNaN ? 'none' : scroll.toStringAsFixed(1)} '
      'zoom=${pdfViewerController.zoomLevel.toStringAsFixed(2)}',
    );
  }

  void _logBurnPlacement({
    required String label,
    required Offset screen,
    required Offset pdfPos,
    required Size pdfSize,
    required Size visualPage,
  }) {
    final right = pdfPos.dx + pdfSize.width;
    final bottom = pdfPos.dy + pdfSize.height;
    final offPage = pdfPos.dx < -1 ||
        pdfPos.dy < -1 ||
        right > visualPage.width + 1 ||
        bottom > visualPage.height + 1 ||
        pdfSize.width <= 0 ||
        pdfSize.height <= 0;
    _logBurnDiag(
      'PLACE $label '
      'screen=(${screen.dx.toStringAsFixed(1)},${screen.dy.toStringAsFixed(1)}) '
      'pdf=(${pdfPos.dx.toStringAsFixed(1)},${pdfPos.dy.toStringAsFixed(1)}) '
      'draw=${pdfSize.width.toStringAsFixed(1)}x${pdfSize.height.toStringAsFixed(1)} '
      'visual=${visualPage.width.toStringAsFixed(1)}x${visualPage.height.toStringAsFixed(1)} '
      'offPage=$offPage',
    );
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
    _pdfPageContentRect = Rect.fromLTWH(left, 0, renderedW, renderedH);
  }

  Rect _getPdfPageContentRect() {
    if (_pdfPageContentRect.width <= 0) {
      _refreshPdfPageGeometry();
    }
    if (_pdfPageContentRect.width > 0) {
      return _pdfPageContentRect;
    }
    return Rect.fromLTWH(
      0,
      0,
      _layoutWidth,
      _scrollContentHeight > 0 ? _scrollContentHeight : Get.height * 1.5,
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

  /// تقييد موضع الصندوق ليكون بدقة داخل حدود ورقة الـ PDF فقط،
  /// ومنع تحركه فوق الـ tabs بالأعلى أو الـ tools على الجانبين.
  Offset _clampBoxToPdfBounds(
    Offset pos,
    double boxWidth,
    double boxHeight,
  ) {
    final pageBounds = _getPdfPageBoundsInViewport();
    final box = _pdfAreaKey.currentContext?.findRenderObject() as RenderBox?;
    final viewportH =
        (box != null && box.hasSize) ? box.size.height : Get.height;

    final double effectivePageLeft;
    final double effectivePageRight;
    final double effectivePageTop;
    final double effectivePageBottom;

    if (pageBounds.width > 0 && pageBounds.height > 0) {
      effectivePageLeft = pageBounds.left;
      effectivePageRight = pageBounds.right;
      effectivePageTop = pageBounds.top;
      effectivePageBottom = pageBounds.bottom;
    } else {
      effectivePageLeft = 0.0;
      effectivePageRight =
          (box != null && box.hasSize) ? box.size.width : (Get.width * 0.76);
      effectivePageTop = 0.0;
      effectivePageBottom = viewportH;
    }

    final minX = effectivePageLeft;
    final maxX = math.max(minX, effectivePageRight - boxWidth);

    final minY = math.max(0.0, effectivePageTop);
    final maxY =
        math.max(minY, math.min(viewportH, effectivePageBottom) - boxHeight);

    final clampedX = pos.dx.clamp(minX, maxX);
    final clampedY = pos.dy.clamp(minY, maxY);

    return Offset(clampedX, clampedY);
  }

  Offset _clampTasheratToPdfBounds(
    Offset pos, {
    double? customWidth,
    double? customHeight,
  }) {
    final double boxW;
    final double boxH;
    if (customWidth != null && customHeight != null) {
      boxW = customWidth;
      boxH = customHeight;
    } else if (isTasheratInlineEditing) {
      boxW = math.max(tasheratWidth, 260.0);
      boxH = math.max(120.0, tasheratHeight + 52.0);
    } else {
      boxW = tasheratWidth > 0 ? tasheratWidth : 200.0;
      boxH = tasheratHeight > 0 ? tasheratHeight : 100.0;
    }

    return _clampBoxToPdfBounds(pos, boxW, boxH);
  }

  void _schedulePdfPageGeometryRefresh() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final previous = _pdfPageContentRect;
      _refreshPdfPageGeometry();
      if (_pdfPageContentRect != previous && mounted) {
        setState(() {});
      }
    });
  }

  void applyDefaultPenSettings() {
    final defaultColor = widget.controller.isDeputyLevel
        ? AppColor.pdfBurnGreen
        : AppColor.pdfBurnRed;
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

  Future<bool> _shouldBurnDistributionsOnPdf() async {
    if (widget.controller.isRegularOfficer) return false;
    final registered = Get.isRegistered<AppSettingsService>();
    if (!registered) {
      print(
          '[OFFLINE-SAVE-BURN] AppSettingsService غير مسجّل → افتراضي burn=true');
      return true;
    }
    final value =
        await Get.find<AppSettingsService>().shouldBurnDistributionsOnPdf();
    print('[OFFLINE-SAVE-BURN] shouldBurnDistributionsOnPdf=$value');
    return value;
  }

  String _saveDiagMode() {
    if (!Get.isRegistered<ConnectionService>()) return 'unknown';
    return Get.find<ConnectionService>().currentMode.value == AppMode.offline
        ? 'offline'
        : 'online';
  }

  String _currentSaveDocId() {
    if (widget.controller.documents.isEmpty) return '(empty)';
    final idx = widget.controller.currentDocumentIndex.value;
    if (idx < 0 || idx >= widget.controller.documents.length) {
      return '(bad-index:$idx)';
    }
    return widget.controller.documents[idx].documentId;
  }

  /// مجلد كتابة PDF المعدّل — يطابق مسار فتح الملف (wared_docs) عند غياب extracted_zip_path_wared.
  Future<Directory> _resolveWaredEditedPdfDirectory(String documentId) async {
    if (Platform.isAndroid) {
      var baseFromPrefs =
          myServices.sharedPreferences.getString('extracted_zip_path_wared') ??
              myServices.sharedPreferences
                  .getString(WaredInboxScope.recent.storagePrefKey) ??
              '';
      baseFromPrefs = baseFromPrefs.trim();
      if (baseFromPrefs.isNotEmpty) {
        if (!baseFromPrefs.endsWith('/') && !baseFromPrefs.endsWith('\\')) {
          baseFromPrefs = '$baseFromPrefs/';
        }
        return Directory('$baseFromPrefs$documentId');
      }

      final pdffiPath = widget.controller.pdffi.path.trim();
      if (pdffiPath.isNotEmpty) {
        return Directory(path.dirname(pdffiPath));
      }
      if (widget.controller.mainDocument.isNotEmpty) {
        final filePath = widget.controller.mainDocument.first['file_path']
            ?.toString()
            .trim();
        if (filePath != null && filePath.isNotEmpty) {
          return Directory(path.dirname(filePath));
        }
      }
      final appDir = await getApplicationDocumentsDirectory();
      return Directory(path.join(appDir.path, 'wared_docs', documentId));
    }
    if (Platform.isWindows) {
      final userProfile = Platform.environment['USERPROFILE'];
      if (userProfile != null) {
        return Directory(path.join(userProfile, 'Downloads'));
      }
      throw Exception('Could not access Downloads directory');
    }
    final downloads = await getDownloadsDirectory();
    if (downloads == null) {
      throw Exception('Could not access Downloads directory');
    }
    return downloads;
  }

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
    if ((details.newZoomLevel - _pdfZoomMin).abs() > 0.001) {
      _forcePdfZoomToMinimum();
    }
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
      pageLayoutMode: PdfPageLayoutMode.single,
      widget.controller.pdffi,
      controller: pdfViewerController,
      scrollDirection: PdfScrollDirection.horizontal,
      maxZoomLevel: _pdfZoomMin,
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

  void finalizeCurrentStroke() {
    if (_currentLineNotifier.value.isNotEmpty || isDrawing) {
      _endDrawing();
    }
  }

  void _loadPenSettings() async {
    try {
      // Load stroke width
      final savedStrokeWidth =
          myServices.sharedPreferences.getDouble('pen_stroke_width');
      if (savedStrokeWidth != null && mounted) {
        setState(() {
          drawingStrokeWidth = savedStrokeWidth;
          currentLineStrokeWidth = savedStrokeWidth;
        });
      }

      // Load color
      final savedColorValue =
          myServices.sharedPreferences.getInt('pen_color_value');
      if (savedColorValue != null) {
        if (!mounted) return;
        setState(() {
          final color = AppColor.migrateLegacyInk(Color(savedColorValue));
          drawingColor = color;
          currentLineColor = color;
        });
      } else {
        // If no saved color, use default based on manager level
        final defaultColor = widget.controller.isDeputyLevel
            ? AppColor.pdfBurnGreen
            : AppColor.pdfBurnRed;
        drawingColor = defaultColor;
        currentLineColor = defaultColor;
      }

      print(
          'Loaded pen settings: stroke=$drawingStrokeWidth, color=${drawingColor.value}');
    } catch (e) {
      print('Error loading pen settings: $e');
    }
  }

  // Update signature position when scrolling to keep it relative to PDF content
  void _updateSignaturePositionOnScroll() {
    if (signatureImage != null &&
        absoluteSignaturePosition != null &&
        mounted) {
      final currentScrollOffset =
          scrollController.hasClients ? scrollController.offset : 0.0;

      // Convert absolute position back to viewport position
      final viewportPosition = Offset(
        absoluteSignaturePosition!.dx,
        absoluteSignaturePosition!.dy - currentScrollOffset,
      );

      setState(() {
        signaturePosition = viewportPosition;
      });
    }

    // Update text position when scrolling to keep it relative to PDF content
    if (selectedBranchesText != null &&
        absoluteTextPosition != null &&
        mounted) {
      final currentScrollOffset =
          scrollController.hasClients ? scrollController.offset : 0.0;

      // Convert absolute position back to viewport position
      final viewportTextPosition = Offset(
        absoluteTextPosition!.dx,
        absoluteTextPosition!.dy - currentScrollOffset,
      );

      setState(() {
        textPosition = viewportTextPosition;
      });
    }

    // Update tasherat position when scrolling to keep it relative to PDF content
    if (selectedTasheratText != null &&
        absoluteTasheratPosition != null &&
        mounted) {
      final currentScrollOffset =
          scrollController.hasClients ? scrollController.offset : 0.0;

      // Convert absolute position back to viewport position
      final viewportTasheratPosition = Offset(
        absoluteTasheratPosition!.dx,
        absoluteTasheratPosition!.dy - currentScrollOffset,
      );

      setState(() {
        tasheratPosition = viewportTasheratPosition;
      });
    }

    if (selectedVoiceNoteText != null &&
        absoluteVoiceNotePosition != null &&
        mounted) {
      final currentScrollOffset =
          scrollController.hasClients ? scrollController.offset : 0.0;
      setState(() {
        voiceNotePosition = Offset(
          absoluteVoiceNotePosition!.dx,
          absoluteVoiceNotePosition!.dy - currentScrollOffset,
        );
      });
    }
  }

  void _savePenSettings() async {
    try {
      await myServices.sharedPreferences
          .setDouble('pen_stroke_width', drawingStrokeWidth);
      await myServices.sharedPreferences
          .setInt('pen_color_value', drawingColor.value);
      print(
          'Saved pen settings: stroke=$drawingStrokeWidth, color=${drawingColor.value}');
    } catch (e) {
      print('Error saving pen settings: $e');
    }
  }

  // Add temporary drawing storage methods
  void saveDrawingLinesTemporarily() async {
    print('saveDrawingLinesTemporarily called');
    print('signatureLines.isNotEmpty: ${signatureLines.isNotEmpty}');
    print('signatureLines count: ${signatureLines.length}');
    try {
      if (signatureLines.isNotEmpty) {
        final documentId = widget.controller
            .documents[widget.controller.currentDocumentIndex.value].documentId;
        print('Document ID: $documentId');

        // Convert drawing lines to JSON-serializable format
        // Note: Lines are now stored with absolute coordinates, no need for scroll offset
        final List<Map<String, dynamic>> linesData = signatureLines.map((line) {
          return {
            'points': line.points
                .map((point) => {
                      'dx': point.dx,
                      'dy': point.dy,
                    })
                .toList(),
            'color': line.color.value,
            'strokeWidth': line.strokeWidth,
            'pageNumber': line.pageNumber,
          };
        }).toList();

        final drawingData = {
          'lines': linesData,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
        };

        final String drawingJson = jsonEncode(drawingData);
        await myServices.sharedPreferences
            .setString('temp_drawing_$documentId', drawingJson);

        // Invalidate cache since we now have pending drawings
        _cachedHasPendingDrawings = true;

        print(
            'Saved ${signatureLines.length} drawing lines temporarily for document $documentId');
        print('Drawing data size: ${drawingJson.length} characters');
      } else {
        print(
            'No signature lines to save temporarily - clearing SharedPreferences');
        // Clear SharedPreferences when no lines exist
        final documentId = widget.controller
            .documents[widget.controller.currentDocumentIndex.value].documentId;
        await myServices.sharedPreferences.remove('temp_drawing_$documentId');

        // Invalidate cache since no drawings exist
        _cachedHasPendingDrawings = false;

        print('Cleared temporary drawing data for document $documentId');
      }
    } catch (e) {
      print('Error saving drawing lines temporarily: $e');
    }
  }

  bool hasPendingDrawings() {
    // Return cached value if available
    if (_cachedHasPendingDrawings != null) {
      return _cachedHasPendingDrawings!;
    }

    try {
      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      final savedDrawingJson =
          myServices.sharedPreferences.getString('temp_drawing_$documentId');
      final hasPending =
          savedDrawingJson != null && savedDrawingJson.isNotEmpty;

      // Cache the result
      _cachedHasPendingDrawings = hasPending;

      print(
          '_hasPendingDrawings - documentId: $documentId, hasPending: $hasPending');
      return hasPending;
    } catch (e) {
      print('Error checking pending drawings: $e');
      _cachedHasPendingDrawings = false;
      return false;
    }
  }

  void clearTemporaryDrawings() async {
    try {
      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      await myServices.sharedPreferences.remove('temp_drawing_$documentId');

      // Invalidate cache
      _cachedHasPendingDrawings = false;

      print('Cleared temporary drawings for document $documentId');
    } catch (e) {
      print('Error clearing temporary drawings: $e');
    }
  }

  /// Clears all pen strokes, exits drawing mode, and removes temp storage.
  void clearAllDrawings() {
    _currentLineNotifier.value = [];
    setState(() {
      signatureLines.clear();
      currentLine.clear();
      isDrawing = false;
      isEraserMode = false;
      isMarkerMode = false;
      isDrawingMode = false;
    });
    clearTemporaryDrawings();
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
    saveDrawingLinesTemporarily();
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
      absoluteSignaturePosition = null;
    });
    _clearSignatureImageCaches();
    clearTemporarySignature();
    widget.onStateChanged?.call();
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
              child: const Text(
                'نعم',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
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
              child: const Text(
                'لا',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  // Temporary storage methods for signature
  void saveSignatureTemporarily() async {
    print('_saveSignatureTemporarily called');
    try {
      if (signatureImage != null) {
        final documentId = widget.controller
            .documents[widget.controller.currentDocumentIndex.value].documentId;

        // Get current scroll offset with better error handling
        double scrollOffset = 0.0;
        if (scrollController.hasClients) {
          try {
            scrollOffset = scrollController.offset;
            print('Current scroll offset: $scrollOffset');
          } catch (e) {
            print('Error getting scroll offset: $e, using 0.0');
            scrollOffset = 0.0;
          }
        } else {
          print('Scroll controller not ready, using 0.0');
        }

        // Convert signature position to absolute coordinates (relative to full page)
        final absolutePos = Offset(
          signaturePosition.dx,
          signaturePosition.dy + scrollOffset,
        );

        // Store the absolute position for scroll tracking
        absoluteSignaturePosition = absolutePos;

        print(
            'Signature position - Viewport: $signaturePosition, Absolute: $absolutePos');

        final signatureData = {
          'signatureImage': base64Encode(signatureImage!),
          'signaturePosition': {
            'dx': absolutePos.dx,
            'dy': absolutePos.dy,
          },
          'signatureWidth': signatureWidth,
          'signatureHeight': signatureHeight,
          'signatureScale': scale,
          'scrollOffset': scrollOffset,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
          'withDate': signatureWithDate,
          if (signatureDateStrokeWidth != null)
            'dateStrokeWidth': signatureDateStrokeWidth,
          if (signatureDateColor != null)
            'dateColor': signatureDateColor!.value,
        };

        final String signatureJson = jsonEncode(signatureData);
        await myServices.sharedPreferences
            .setString('temp_signature_$documentId', signatureJson);

        // Invalidate cache since we now have pending signature
        _cachedHasPendingSignature = true;

        print(
            'Saved signature temporarily for document $documentId with absolute position: $absoluteSignaturePosition');
      } else {
        print('No signature to save temporarily');
      }
    } catch (e) {
      print('Error saving signature temporarily: $e');
    }
  }

  bool _hasPendingSignature() {
    // Check if there's a current signature image first
    if (signatureImage != null) {
      return true;
    }

    // Return cached value if available
    if (_cachedHasPendingSignature != null) {
      return _cachedHasPendingSignature!;
    }

    try {
      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      final savedSignatureJson =
          myServices.sharedPreferences.getString('temp_signature_$documentId');
      final hasPending =
          savedSignatureJson != null && savedSignatureJson.isNotEmpty;

      // Cache the result
      _cachedHasPendingSignature = hasPending;
      return hasPending;
    } catch (e) {
      print('Error checking pending signature: $e');
      _cachedHasPendingSignature = false;
      return false;
    }
  }

  void _clearTemporarySignature() {
    _cachedHasPendingSignature = false;
    try {
      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      myServices.sharedPreferences.remove('temp_signature_$documentId');
      print('Cleared temporary signature for document $documentId');
    } catch (e) {
      print('Error clearing temporary signature: $e');
    }
  }

  Future<void> _loadTemporarySignature() async {
    print('_loadTemporarySignature called');
    try {
      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      final savedSignatureJson =
          myServices.sharedPreferences.getString('temp_signature_$documentId');

      if (savedSignatureJson != null && savedSignatureJson.isNotEmpty) {
        final signatureData = jsonDecode(savedSignatureJson);

        // Get current scroll offset with better error handling
        double currentScrollOffset = 0.0;
        if (scrollController.hasClients) {
          try {
            currentScrollOffset = scrollController.offset;
            print('Current scroll offset when loading: $currentScrollOffset');
          } catch (e) {
            print('Error getting scroll offset when loading: $e, using 0.0');
            currentScrollOffset = 0.0;
          }
        } else {
          print('Scroll controller not ready when loading, using 0.0');
        }

        // Get the stored scroll offset for debugging
        final storedScrollOffset = signatureData['scrollOffset'] ?? 0.0;
        print('Stored scroll offset: $storedScrollOffset');

        // Store the absolute position for scroll tracking
        absoluteSignaturePosition = Offset(
          signatureData['signaturePosition']['dx'],
          signatureData['signaturePosition']['dy'],
        );

        // Convert absolute coordinates back to viewport-relative coordinates
        final viewportSignaturePosition = Offset(
          signatureData['signaturePosition']['dx'],
          signatureData['signaturePosition']['dy'] - currentScrollOffset,
        );

        print(
            'Loaded signature position - Absolute: (${signatureData['signaturePosition']['dx']}, ${signatureData['signaturePosition']['dy']}), Viewport: $viewportSignaturePosition');

        void applyLoadedData() {
          _clearSignatureImageCaches();
          signatureImage = base64Decode(signatureData['signatureImage']);
          lastAddedSignature = base64Decode(signatureData['signatureImage']);
          signaturePosition = viewportSignaturePosition;
          signatureWidth = signatureData['signatureWidth'];
          signatureHeight = signatureData['signatureHeight'];
          scale = signatureData['signatureScale'];
          isSignatureMode = true;
          isSignatureEditingMode = true;
          final withDate = signatureData['withDate'] == true;
          final dateStroke = signatureData['dateStrokeWidth'] as double?;
          final dateColorVal = signatureData['dateColor'] as int?;
          _setSignaturePlacementMeta(
            withDate: withDate,
            dateStrokeWidth: dateStroke,
            dateColor: dateColorVal != null ? Color(dateColorVal) : null,
          );
        }

        if (mounted) {
          setState(() {
            applyLoadedData();
          });
          print('Loaded temporary signature for document $documentId');
        } else {
          applyLoadedData();
        }

        // Update cache since we loaded signature
        _cachedHasPendingSignature = true;
      } else {
        print('No saved signature JSON found');
        // Update cache since no signature was found
        _cachedHasPendingSignature = false;
      }
    } catch (e) {
      print('Error loading temporary signature: $e');
    }
  }

  // Temporary storage methods for text
  void saveTextTemporarily() async {
    print('_saveTextTemporarily called');
    try {
      if (selectedBranchesText != null) {
        final documentId = widget.controller
            .documents[widget.controller.currentDocumentIndex.value].documentId;

        // Convert text position to absolute coordinates (relative to full page)
        final scrollOffset =
            scrollController.hasClients ? scrollController.offset : 0.0;
        final absolutePos = Offset(
          textPosition.dx,
          textPosition.dy + scrollOffset,
        );

        // Store the absolute position for scroll tracking
        absoluteTextPosition = absolutePos;

        final textData = {
          'textContent': selectedBranchesText!,
          'textPosition': {
            'dx': absolutePos.dx,
            'dy': absolutePos.dy,
          },
          'textWidth': textWidth,
          'textHeight': textHeight,
          'textScale': textScale,
          'timestamp': DateTime.now().millisecondsSinceEpoch,
        };

        final String textJson = jsonEncode(textData);
        await myServices.sharedPreferences
            .setString('temp_text_$documentId', textJson);

        // Invalidate cache since we now have pending text
        _cachedHasPendingText = true;

        print('Saved text temporarily for document $documentId');
      } else {
        print('No text to save temporarily');
      }
    } catch (e) {
      print('Error saving text temporarily: $e');
    }
  }

  bool _hasPendingText() {
    // Return cached value if available
    if (_cachedHasPendingText != null) {
      return _cachedHasPendingText!;
    }

    try {
      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      final savedTextJson =
          myServices.sharedPreferences.getString('temp_text_$documentId');
      final hasPending = savedTextJson != null && savedTextJson.isNotEmpty;

      // Cache the result
      _cachedHasPendingText = hasPending;
      return hasPending;
    } catch (e) {
      print('Error checking pending text: $e');
      _cachedHasPendingText = false;
      return false;
    }
  }

  void _clearTemporaryText() {
    _cachedHasPendingText = false;
    try {
      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      myServices.sharedPreferences.remove('temp_text_$documentId');
      print('Cleared temporary text for document $documentId');
    } catch (e) {
      print('Error clearing temporary text: $e');
    }
  }

  Future<void> _loadTemporaryText() async {
    if (widget.controller.isRegularOfficer) return;
    print('_loadTemporaryText called');
    try {
      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      final savedTextJson =
          myServices.sharedPreferences.getString('temp_text_$documentId');

      if (savedTextJson != null && savedTextJson.isNotEmpty) {
        final textData = jsonDecode(savedTextJson);

        // Store the absolute position for scroll tracking
        absoluteTextPosition = Offset(
          textData['textPosition']['dx'],
          textData['textPosition']['dy'],
        );

        // Convert absolute coordinates back to viewport-relative coordinates
        final scrollOffset =
            scrollController.hasClients ? scrollController.offset : 0.0;
        final viewportTextPosition = Offset(
          textData['textPosition']['dx'],
          textData['textPosition']['dy'] - scrollOffset,
        );

        if (mounted) {
          setState(() {
            selectedBranchesText = textData['textContent'];
            textPosition = viewportTextPosition;
            textWidth = textData['textWidth'];
            textHeight = textData['textHeight'];
            textScale = textData['textScale'];
            isTextEditingMode = true; // Make text draggable when loaded
          });

          print('Loaded temporary text for document $documentId');
        } else {
          print('Widget not mounted, loading text data without setState');
          // Load data without setState if widget is disposed
          selectedBranchesText = textData['textContent'];
          textPosition = viewportTextPosition;
          textWidth = textData['textWidth'];
          textHeight = textData['textHeight'];
          textScale = textData['textScale'];
          isTextEditingMode = true; // Make text draggable when loaded
        }

        // Update cache since we loaded text
        _cachedHasPendingText = true;
      } else {
        print('No saved text JSON found');
        // Update cache since no text was found
        _cachedHasPendingText = false;
      }
    } catch (e) {
      print('Error loading temporary text: $e');
    }
  }

  // Overlay preview methods
  void _showTemporaryOverlay(String type) {
    print('_showTemporaryOverlay called for type: $type');
    setState(() {
      isShowingTemporaryOverlay = true;
      temporaryOverlayType = type;
    });
  }

  void _hideTemporaryOverlay() {
    print('_hideTemporaryOverlay called');
    setState(() {
      isShowingTemporaryOverlay = false;
      temporaryOverlayType = null;
    });
  }

  // Public methods for external access
  void showTemporaryOverlay(String type) => _showTemporaryOverlay(type);
  void hideTemporaryOverlay() => _hideTemporaryOverlay();
  bool hasPendingSignature() => _hasPendingSignature();

  /// التأشيرات مختارة في النظام (سواء ظاهرة على الورقة أو محفوظة في النظام فقط).
  bool get hasChosenTasherat {
    final docs = widget.controller.documents;
    final idx = widget.controller.currentDocumentIndex.value;
    if (idx >= 0 && idx < docs.length) {
      final docId = docs[idx].documentId;
      final notes = widget.controller.chosenTasheratNotesFor(docId);
      if (notes != null && notes.trim().isNotEmpty) return true;
      final stored = widget.controller.tasheratSelectionFor(docId);
      if (stored.isNotEmpty) return true;
    }
    return false;
  }

  /// هل توجد تعديلات لم تُحفظ بعد على الملف؟
  bool hasUnsavedChanges() {
    return signatureLines.isNotEmpty ||
        _currentLineNotifier.value.isNotEmpty ||
        signatureImage != null ||
        (selectedBranchesText != null && selectedBranchesText!.isNotEmpty) ||
        (selectedTasheratText != null && selectedTasheratText!.isNotEmpty) ||
        (selectedVoiceNoteText != null && selectedVoiceNoteText!.isNotEmpty) ||
        hasChosenTasherat ||
        hasPendingDrawings() ||
        hasPendingSignature() ||
        hasPendingText() ||
        hasPendingTasherat();
  }

  bool hasPendingText() {
    if (widget.controller.isRegularOfficer) return false;
    final hasCurrentText =
        selectedBranchesText != null && selectedBranchesText!.isNotEmpty;
    final hasTemporaryText = _hasPendingText();
    final result = hasCurrentText || hasTemporaryText;
    print(
        'hasPendingText: current=$hasCurrentText, temporary=$hasTemporaryText, result=$result');
    return result;
  }

  /// الصندوق ظاهر على الورقة — مش مجرد temp في SharedPreferences.
  bool get hasVisibleTasherat =>
      selectedTasheratText != null && selectedTasheratText!.isNotEmpty;

  bool get hasVisibleVoiceNote =>
      selectedVoiceNoteText != null && selectedVoiceNoteText!.isNotEmpty;

  bool get hasVisibleDistributionText =>
      selectedBranchesText != null && selectedBranchesText!.isNotEmpty;

  bool get hasVisibleSignature => signatureImage != null;

  // Toggle methods for signature and text with temporary saving
  void toggleSignatureMode() {
    print(
        'toggleSignatureMode called - current isSignatureMode: $isSignatureMode');
    setState(() {
      if (isSignatureMode) {
        // Turning OFF signature mode - save temporarily and hide
        print('Turning OFF signature mode - saving signature temporarily');
        saveSignatureTemporarily();
        isSignatureMode = false;
        isSignatureEditingMode = false; // Reset editing mode
        // Don't clear image caches or set signatureImage to null
        // Keep the signature visible for the delete button to work
        // The signature will be hidden by the isSignatureMode = false condition
      } else {
        // Turning ON signature mode
        print('Turning ON signature mode');
        _resetPdfZoomToDefault();
        isSignatureMode = true;
        // Notify parent widget about state change
        widget.onStateChanged?.call();
      }
    });
  }

  void toggleTextMode() {
    print(
        'toggleTextMode called - current selectedBranchesText: ${selectedBranchesText != null}');
    setState(() {
      if (selectedBranchesText != null) {
        // Turning OFF text mode - save temporarily and hide
        print('Turning OFF text mode - saving text temporarily');
        saveTextTemporarily();
        selectedBranchesText = null; // Hide from view
        isTextEditingMode = false; // Reset editing mode
      }
    });

    // Notify parent widget about state change
    widget.onStateChanged?.call();
  }

  // Method to toggle drawing mode and save temporarily when turning off
  void toggleDrawingMode() {
    if (widget.controller.isRegularOfficer) return;
    if (isDrawingMode && !isMarkerMode) {
      turnOffDrawingMode();
      return;
    }
    activatePenDrawing();
  }

  /// تشغيل وضع القلم (أداة منفصلة عن الماركر).
  void activatePenDrawing() {
    if (widget.controller.isRegularOfficer) return;
    setState(() {
      if (!isDrawingMode) {
        _resetPdfZoomToDefault();
        applyDefaultPenSettings();
        if (hasPendingDrawings()) {
          _loadTemporaryDrawings();
        }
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

  /// تشغيل وضع الماركر (أداة منفصلة عن القلم).
  void activateMarkerDrawing() {
    if (widget.controller.isRegularOfficer) return;
    setState(() {
      if (!isDrawingMode) {
        _resetPdfZoomToDefault();
        if (hasPendingDrawings()) {
          _loadTemporaryDrawings();
        }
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
    if (widget.controller.isRegularOfficer) return;
    if (isDrawingMode && isMarkerMode) {
      turnOffDrawingMode();
      return;
    }
    activateMarkerDrawing();
  }

  // Method to turn off drawing mode and save temporarily
  void turnOffDrawingMode() {
    print('turnOffDrawingMode called - current isDrawingMode: $isDrawingMode');
    print('Current signatureLines count: ${signatureLines.length}');
    if (isDrawingMode && signatureLines.isNotEmpty) {
      print('Turning OFF drawing mode - saving lines temporarily');
      finalizeCurrentStroke();
      saveDrawingLinesTemporarily();
    }
    setState(() {
      isDrawingMode = false;
      isMarkerMode = false;
    });
    widget.onStateChanged?.call();
  }

  // Method to auto-save all pending items before navigation
  Future<void> autoSavePendingItems() async {
    print('autoSavePendingDrawings called');
    final hasPendingDrawingsflag = hasPendingDrawings();
    final hasPendingSignature = _hasPendingSignature();
    final hasPendingText = _hasPendingText();
    final hasTemporaryTasherat = _hasTemporaryTasherat();
    print('Has pending drawings: $hasPendingDrawings');
    print('Has pending signature: $hasPendingSignature');
    print('Has pending text: $hasPendingText');
    print('Has temporary tasherat: $hasTemporaryTasherat');

    if (hasPendingDrawingsflag ||
        hasPendingSignature ||
        hasPendingText ||
        hasTemporaryTasherat) {
      print('Auto-saving pending items before navigation');
      await handleSave();
    } else {
      print('No pending items to save');
    }
  }

  // Method to save all current items (lines, signature, text) regardless of mode
  Future<bool> saveAllCurrentItems({
    bool showSuccessMessage = true,
    bool isSendToManager = false,
  }) async {
    print('saveAllCurrentItems called (isSendToManager: $isSendToManager)');
    print('Current signatureLines.length: ${signatureLines.length}');
    print('Current signatureImage != null: ${signatureImage != null}');
    print(
        'Current selectedBranchesText != null: ${selectedBranchesText != null}');
    print(
        'Current selectedBranchesText content: ${selectedBranchesText ?? "null"}');
    print(
        'Current selectedTasheratText != null: ${selectedTasheratText != null}');
    print(
        'Current selectedTasheratText content: ${selectedTasheratText ?? "null"}');
    print('Current isSaving: $isSaving');
    print('Current page number: ${pdfViewerController.pageNumber}');
    print('Total page count: ${pdfViewerController.pageCount}');

    int originalPageNumber = 1;
    try {
      originalPageNumber = pdfViewerController.pageNumber;
      print('Storing original page number: $originalPageNumber');

      if (pdfViewerController.pageNumber < 1 ||
          pdfViewerController.pageNumber > pdfViewerController.pageCount) {
        print(
            'Warning: Page number ${pdfViewerController.pageNumber} is invalid, resetting to page 1');
        pdfViewerController.jumpToPage(1);
      }
    } catch (e) {
      print('Warning: Error inspecting page number: $e');
    }

    // Check for both current items and pending items
    final hasCurrentItems = signatureLines.isNotEmpty ||
        signatureImage != null ||
        selectedBranchesText != null ||
        selectedTasheratText != null ||
        selectedVoiceNoteText != null;
    final hasPendingItems = hasPendingDrawings() ||
        _hasPendingSignature() ||
        _hasPendingText() ||
        _hasPendingTasherat();

    print(
        'hasCurrentItems: $hasCurrentItems, hasPendingItems: $hasPendingItems');

    if (hasCurrentItems || hasPendingItems) {
      print('Saving all items (current and/or pending)');
      final saved = await handleSave(
        showSuccessMessage: showSuccessMessage,
        isSendToManager: isSendToManager,
      );

      try {
        if (originalPageNumber >= 1 &&
            originalPageNumber <= pdfViewerController.pageCount) {
          print('Restoring original page number: $originalPageNumber');
          pdfViewerController.jumpToPage(originalPageNumber);
        }
      } catch (e) {
        print('Warning: Could not restore page number: $e');
      }
      return saved;
    }
    print('No items to save (current or pending)');
    return true;
  }

  /// حفظ من زر «حفظ الكل» في الشريط الأيمن — محلي ثم POST Insertwaredafteredit أو Sendtomgr.
  /// لا يعرض snackbar هنا؛ الصفحة تعرضه بعد التنقّل عشان يظهر من فوق بوضوح.
  Future<bool> saveFromRightToolbar(
    Future<bool?> Function() confirmManualSignature, {
    bool isSendToManager = false,
  }) async {
    if (!mounted) return false;

    final unsaved = hasUnsavedChanges();
    final pendingSignature = hasPendingSignature();
    var reminderEnabled = false;
    if (widget.controller.isLeadership &&
        Get.isRegistered<AppSettingsService>()) {
      reminderEnabled =
          await Get.find<AppSettingsService>().isSignatureReminderEnabled();
    }
    if (!mounted) return false;

    // تنبيه «هل تم التوقيع يدوياً؟» حسب إعداد «التذكير بالتوقيع في الوارد».
    if (shouldAskForSignature(
      reminderEnabled: reminderEnabled,
      isSendToManager: isSendToManager,
      hasPendingSignature: pendingSignature,
      hasUnsavedChanges: unsaved,
    )) {
      final signedManually = await confirmManualSignature();
      if (signedManually != true) return false;
    }

    if (!unsaved) {
      return await handleSave(
        showSuccessMessage: false,
        isSendToManager: isSendToManager,
      );
    }

    if (pendingSignature) {
      return await saveAllCurrentItems(
        showSuccessMessage: false,
        isSendToManager: isSendToManager,
      );
    }

    return await handleSave(
      showSuccessMessage: false,
      isSendToManager: isSendToManager,
    );
  }

  // Static method to access current instance
  static Future<void> autoSaveCurrentItems() async {
    print('autoSaveCurrentItems called - _currentInstance: $_currentInstance');
    if (_currentInstance != null) {
      print('Calling autoSavePendingItems on current instance');
      await _currentInstance!.autoSavePendingItems();
    } else {
      print('No current instance found - PDF tab might not be initialized');
    }
  }

  // Static method to save all current items
  static Future<void> saveAllCurrentItemsStatic() async {
    print(
        'saveAllCurrentItemsStatic called - _currentInstance: $_currentInstance');
    if (_currentInstance != null) {
      print('Calling saveAllCurrentItems on current instance');
      await _currentInstance!.saveAllCurrentItems();
    } else {
      print('No current instance found - PDF tab might not be initialized');
    }
  }

  // Static method to turn off drawing mode and save temporarily
  static void turnOffDrawingModeAndSave() {
    print(
        'turnOffDrawingModeAndSave called - _currentInstance: $_currentInstance');
    if (_currentInstance != null) {
      print('Calling turnOffDrawingMode on current instance');
      _currentInstance!.turnOffDrawingMode();
    } else {
      print('No current instance found - PDF tab might not be initialized');
    }
  }

  // Method to load temporary drawings
  Future<void> _loadTemporaryDrawings() async {
    print('_loadTemporaryDrawings called');
    try {
      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      final savedDrawingJson =
          myServices.sharedPreferences.getString('temp_drawing_$documentId');
      print('Document ID: $documentId');
      print('Saved drawing JSON length: ${savedDrawingJson?.length ?? 0}');

      if (savedDrawingJson != null && savedDrawingJson.isNotEmpty) {
        final drawingData = jsonDecode(savedDrawingJson);
        final List<dynamic> linesData = drawingData['lines'];
        print('Loaded drawing data - lines count: ${linesData.length}');

        // Restore drawing lines (coordinates are already absolute)
        final loadedLines = linesData.map((lineData) {
          final List<Offset> points =
              (lineData['points'] as List).map((pointData) {
            return Offset(
              (pointData['dx'] as num).toDouble(),
              (pointData['dy'] as num).toDouble(),
            );
          }).toList();

          return DrawnLineWared(
            points: points,
            color: Color(lineData['color'] as int),
            strokeWidth: (lineData['strokeWidth'] as num).toDouble(),
            pageNumber: (lineData['pageNumber'] as num?)?.toInt() ?? 1,
          );
        }).toList();

        if (mounted) {
          setState(() {
            signatureLines = loadedLines;
          });
          print(
              'Loaded ${signatureLines.length} temporary drawing lines for document $documentId');
        } else {
          print('Widget not mounted, loading drawing data without setState');
          signatureLines = loadedLines;
        }

        // Update cache since we loaded drawings
        _cachedHasPendingDrawings = true;
      } else {
        print('No saved drawing JSON found');
        // Update cache since no drawings were found
        _cachedHasPendingDrawings = false;
      }
    } catch (e) {
      print('Error loading temporary drawings: $e');
    }
  }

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
            print("Error: PDF file is empty");
            if (mounted) {
              showStatusSnackbar('خطأ', 'الملف PDF فارغ', isSuccess: false);
            }
          }
        } else {
          print(
              "Error: PDF file does not exist at path: ${widget.controller.pdffi.path}");
          if (mounted) {
            showStatusSnackbar('خطأ', 'الملف PDF غير موجود', isSuccess: false);
          }
        }
      } catch (e) {
        print("Error loading PDF: $e");
        if (mounted) {
          showStatusSnackbar('خطأ', 'حدث خطأ أثناء تحميل الملف PDF',
              isSuccess: false);
        }
      }
    } else {
      print("Error: PDF file path is empty");
      if (mounted) {
        showStatusSnackbar('خطأ', 'لم يتم تحديد مسار الملف PDF',
            isSuccess: false);
      }
    }
  }

  /// إعادة تحميل الـ PDF من الديسك بعد وضع الـ fullscreen / الحفظ الخارجي.
  Future<void> reloadPdfFromDisk() async {
    _loadPdf();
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
            "DELETE FROM ${widget.controller.filesTable} WHERE document_id = '${widget.controller.documents[widget.controller.currentDocumentIndex.value].documentId}' AND file_type = 2");
        await _db.updateData(
            "UPDATE ${widget.controller.documentsTable} SET bool_handwrite = 0 WHERE document_id = '${widget.controller.documents[widget.controller.currentDocumentIndex.value].documentId}'");
        widget.controller.clearTasheratSelectionFor(widget
            .controller
            .documents[widget.controller.currentDocumentIndex.value]
            .documentId);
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
                  selectedBranchesText = null;
                  textPosition = const Offset(100, 200);
                  isTextDragging = false;

                  // Clear tasherat annotations
                  selectedTasheratText = null;
                  followUpEnabled = false;
                  followUpDate = null;
                  isTasheratInlineEditing = false;
                  tasheratPosition = const Offset(100, 200);
                  isTasheratDragging = false;
                  tasheratWidth = 120.0;
                  tasheratHeight = 60.0;
                  tasheratScale = 2.0;
                  tasheratBaseScale = 2.0;
                  selectedVoiceNoteText = null;
                  isVoiceNoteInlineEditing = false;
                  isVoiceNoteEditingMode = false;
                  isVoiceNoteDragging = false;
                  voiceNotePosition = const Offset(100, 280);
                  voiceNoteWidth = 120.0;
                  voiceNoteHeight = 60.0;
                  voiceNoteScale = 1.0;
                  voiceNoteBaseScale = 1.0;
                  absoluteVoiceNotePosition = null;

                  // Clear temporary tasherat
                  _clearTemporaryTasherat();

                  // Reset zoom and view settings
                  textScale = 1.0;
                  textBaseScale = 1.0;
                  scale = _signatureDefaultScale;
                  baseScale = _signatureDefaultScale;

                  // Reset dimensions using scaling methods
                  signatureWidth = getScaledSignatureWidth(scale);
                  signatureHeight = getScaledSignatureHeight(scale);
                  // For text, reset to defaults since selectedBranchesText will be null
                  textWidth = 120.0;
                  textHeight = 60.0;

                  // Reset other states
                  isSaving = false;
                });

                // Reset PDF viewer controller to first page
                if (pdfViewerController.pageNumber != 1) {
                  pdfViewerController.jumpToPage(1);
                }

                showStatusSnackbar(
                  'تم بنجاح',
                  'تم إعادة تعيين المستند إلى حالته الأصلية',
                  isSuccess: true,
                );
              }
            } else {
              print("Error: PDF file is empty after reset");
              if (mounted) {
                showStatusSnackbar('خطأ', 'الملف PDF فارغ بعد إعادة التعيين',
                    isSuccess: false);
              }
            }
          } else {
            print("Error: Original PDF file does not exist after reset");
            if (mounted) {
              showStatusSnackbar(
                  'خطأ', 'الملف الأصلي غير موجود بعد إعادة التعيين',
                  isSuccess: false);
            }
          }
        } else {
          print("Error: No main document found after loadAttachments");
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
      print("Error resetting PDF: $e");
      if (mounted) {
        showStatusSnackbar('خطأ', 'حدث خطأ أثناء إعادة تعيين الملف: $e',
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

  double getScaledTextWidth(double scale) {
    if (selectedBranchesText == null) return 120.0;
    final measured = _measureTextSize(
      selectedBranchesText!,
      _distributionOverlayFontSize * scale,
    );
    return measured.width.clamp(60.0, double.infinity);
  }

  double getScaledTextHeight(double scale) {
    if (selectedBranchesText == null) return 60.0;
    final measured = _measureTextSize(
      selectedBranchesText!,
      _distributionOverlayFontSize * scale,
    );
    return measured.height.clamp(30.0, Get.height * 1.5);
  }

  double getScaledTasheratWidth(double scale) {
    if (selectedTasheratText == null) return 120.0;

    // Strip formatting markers for dimension calculation
    final cleanText = selectedTasheratText!
        .replaceAll('__', '') // Remove underline markers
        .replaceAll('**', '') // Remove bold markers
        .replaceAll('*', ''); // Remove italic markers

    final lines = cleanText.split('\n');
    double maxWidth = 0.0;

    for (final line in lines) {
      if (line.trim().isNotEmpty) {
        // Estimate character width (approximate for Arabic text)
        const charWidth = 8.0; // Approximate character width
        final lineWidth = line.length * charWidth;
        maxWidth = math.max(maxWidth, lineWidth);
      }
    }

    return math.max(120.0, maxWidth) * scale;
  }

  double getScaledTasheratHeight(double scale) {
    if (selectedTasheratText == null) return 60.0;

    // Strip formatting markers for dimension calculation
    final cleanText = selectedTasheratText!
        .replaceAll('__', '') // Remove underline markers
        .replaceAll('**', '') // Remove bold markers
        .replaceAll('*', ''); // Remove italic markers

    // Calculate height based on text content
    final lines = cleanText.split('\n');
    final lineHeight = 20.0 * scale; // Base line height * scale
    final estimatedHeight = lines.length * lineHeight;

    const minHeight = 30.0;
    final maxHeight = Get.height * 1.5;
    return estimatedHeight.clamp(minHeight, maxHeight);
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
    if (!_getPdfPageContentRect().contains(contentPoint)) return;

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

    var absolutePoints = viewportPoints.map(_viewportToContent).toList();
    if (absolutePoints.length == 1) {
      absolutePoints.add(absolutePoints.first);
    }
    absolutePoints = StrokeRendering.densifyPoints(absolutePoints);

    signatureLines.add(DrawnLineWared(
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

  // Eraser functionality - remove lines near the given point (current page only)
  void _eraseNearPoint(Offset point) {
    const eraserTolerance = 20.0; // Distance within which to erase lines
    bool changed = false;
    final page = _viewerPageNumber;

    // Look through all existing lines on the current page
    for (int i = signatureLines.length - 1; i >= 0; i--) {
      DrawnLineWared line = signatureLines[i];
      if (line.pageNumber != page) continue;
      List<Offset> newPoints = [];
      bool lineModified = false;

      // Check each segment of the line
      for (int j = 0; j < line.points.length - 1; j++) {
        Offset p1 = line.points[j];
        Offset p2 = line.points[j + 1];

        // If this segment is near the eraser point, remove it
        if (_distanceToLineSegment(point, p1, p2) <= eraserTolerance) {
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
          signatureLines[i] = DrawnLineWared(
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

  Future<void> saveDrawing() async {
    finalizeCurrentStroke();
    // Load temporary drawings if they exist and current lines are empty
    if (signatureLines.isEmpty && hasPendingDrawings()) {
      await _loadTemporaryDrawings();
    }

    if (signatureLines.isEmpty || isSaving) {
      return;
    }

    if (mounted) {
      setState(() {
        isSaving = true;
      });
    }

    try {
      final pdfDoc = pdf.PdfDocument(inputBytes: originalPdfBytes);
      final totalPages = pdfDoc.pages.count;
      print('Processing ${signatureLines.length} lines for PDF save');

      final linesByPage = <int, List<DrawnLineWared>>{};
      for (final line in signatureLines) {
        final pageNo = line.pageNumber.clamp(1, totalPages);
        linesByPage.putIfAbsent(pageNo, () => []).add(line);
      }

      for (final entry in linesByPage.entries) {
        final page = pdfDoc.pages[entry.key - 1];
        await PdfPageBurnFrame.run(page, (graphics, pdfPageSize) async {
          for (int i = 0; i < entry.value.length; i++) {
            final line = entry.value[i];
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
              line.points.map((point) =>
                  _convertAbsoluteToPdfCoordinates(point, pdfPageSize)),
            );
            StrokeRendering.drawSmoothStrokeOnPdf(graphics, pdfPoints, pen);
          }
        });
      }
      final newPdfBytes = pdfDoc.saveSync();

      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      final updatedDocsDir = await _resolveWaredEditedPdfDirectory(documentId);
      if (!await updatedDocsDir.exists()) {
        await updatedDocsDir.create(recursive: true);
      }
      final updatedFileName = '${documentId}_edited.pdf';
      final updatedFilePath = path.join(updatedDocsDir.path, updatedFileName);
      final updatedFile = File(updatedFilePath);

      await updatedFile.writeAsBytes(newPdfBytes);

      await _saveToDocumentFiles(documentId, updatedFilePath, updatedFileName);

      // Update the controller's file reference to point to the new file
      widget.controller.pdffi = updatedFile;
      await widget.controller.reloadLocalMainDocument();

      // Update originalPdfBytes with the new PDF that contains drawings
      originalPdfBytes = Uint8List.fromList(newPdfBytes);
      print(
          'Drawing Save Debug - Updated originalPdfBytes with ${originalPdfBytes?.length} bytes');

      // Reset isSaving immediately after successful save
      isSaving = false;
      print(
          'Drawing Save Debug - Successfully completed, isSaving reset to: $isSaving');

      // Update both the original bytes and viewer bytes to show the new document
      if (mounted) {
        setState(() {
          pdfBytesForViewer = Uint8List.fromList(newPdfBytes);
          signatureLines.clear();
          currentLine.clear();
          isDrawingMode = false;
        });
      }

      // Notify parent widget about state change
      widget.onStateChanged?.call();

      // Refresh the inbox controller to reflect changes
      try {
        await widget.controller.refreshSourceInbox();
        print('Refreshed inbox controller after drawing save');
      } catch (e) {
        print('Could not refresh inbox controller: $e');
      }

      // Removed individual snackbar - will show final success message in handleSave
    } catch (e) {
      print("Error saving drawing: $e");
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
    }
  }

  /// Maps exported signature pixels (dialog canvas coords) to PDF viewport size.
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
    } catch (e) {
      print('Error applying signature size from dialog canvas: $e');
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
  //   });
  //   saveSignatureTemporarily();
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
    return Material(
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
    );
  }

  Future<void> _drawSignatureOnPdfPage(
    pdf.PdfGraphics graphics,
    Size pdfPageSize,
  ) async {
    if (signatureImage == null) return;

    _refreshPdfPageGeometry();
    final scrollOffset =
        scrollController.hasClients ? scrollController.offset : 0.0;
    final absolutePos = absoluteSignaturePosition ??
        Offset(signaturePosition.dx, signaturePosition.dy + scrollOffset);
    const boxInset = _signatureOverlayPadding + _signatureOverlayBorderWidth;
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
    if (raster == null) {
      _logBurnDiag('PLACE signature SKIP raster=null');
      return;
    }
    // وسّع الكانفس عن عرض التوقيع — ركّز الزيادة يمين/شمال عشان المحاذاة تفضل صح.
    final widthDelta = raster.screenSize.width - signatureWidth;
    final placePos = Offset(
      imageContentPos.dx - widthDelta / 2,
      imageContentPos.dy,
    );
    final pdfPosition =
        await _convertAbsoluteToPdfCoordinates(placePos, pdfPageSize);
    final pdfSize = _screenBoxToPdfSize(raster.screenSize, pdfPageSize);
    _logBurnPlacement(
      label: 'signature',
      screen: placePos,
      pdfPos: pdfPosition,
      pdfSize: pdfSize,
      visualPage: pdfPageSize,
    );
    logSignatureDate('wared _drawSignatureOnPdfPage', {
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

  // --- New signature dialog logic ---

  /// Export drawn signature including tap dots (e.g. Arabic zero).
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

  /// حفظ رسم توقيع جديد في مكتبة التوقيعات أوفلاين (مثل صفحة التوقيعات).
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

  void _setSignaturePlacementMeta({
    required bool withDate,
    double? dateStrokeWidth,
    Color? dateColor,
  }) {
    signatureWithDate = withDate;
    signatureDateStrokeWidth =
        withDate ? resolveSignatureDateStrokeWidth(dateStrokeWidth) : null;
    signatureDateColor = withDate ? dateColor : null;
    logSignatureDate('wared _setSignaturePlacementMeta', {
      'withDate': signatureWithDate,
      'strokeWidth': signatureDateStrokeWidth,
      'color': signatureDateColor?.value,
    });
  }

  void _clearSignaturePlacementMeta() {
    logSignatureDate('wared _clearSignaturePlacementMeta');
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
    logSignatureDate('wared _applyPlacementMetaFromSignature', {
      'name': signature.name,
      'id': signature.id,
      'withDate': signature.withDate,
      'dateStrokeWidth': signature.dateStrokeWidth,
      'color': signature.color,
    });
    _setSignaturePlacementMeta(
      withDate: signature.withDate,
      dateStrokeWidth: signature.dateStrokeWidth,
      dateColor: _getSignatureColor(signature.color),
    );
  }

  Future<void> _loadGlobalQuickSignatureMeta() async {
    signatureWithDate = myServices.sharedPreferences
            .getBool('wared_today_signature_with_date') ??
        false;
    signatureDateStrokeWidth = myServices.sharedPreferences
        .getDouble('wared_today_signature_date_stroke_width');
    final colorValue = myServices.sharedPreferences
        .getString('wared_today_signature_date_color');
    if (colorValue != null) {
      signatureDateColor = Color(int.parse(colorValue));
    } else {
      signatureDateColor = null;
    }
    logSignatureDate('wared _loadGlobalQuickSignatureMeta', {
      'withDate': signatureWithDate,
      'strokeWidth': signatureDateStrokeWidth,
      'color': signatureDateColor?.value,
    });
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

    _clearSignatureImageCaches();
    setState(() {
      signatureImage = bytes;
      lastAddedSignature = bytes;
      _copyPlacementMetaToLastAdded();

      if (absoluteSignaturePosition == null) {
        signaturePosition = Offset(
          Get.width * 0.1,
          Get.height * 0.4,
        );
        final scrollOffset =
            scrollController.hasClients ? scrollController.offset : 0.0;
        absoluteSignaturePosition = Offset(
          Get.width * 0.1,
          Get.height * 0.4 + scrollOffset,
        );
      } else {
        final scrollOffset =
            scrollController.hasClients ? scrollController.offset : 0.0;
        signaturePosition = Offset(
          absoluteSignaturePosition!.dx,
          absoluteSignaturePosition!.dy - scrollOffset,
        );
      }

      isSignatureMode = true;
      isSignatureEditingMode = true;
    });

    _saveSignatureGlobally(bytes);
    widget.onStateChanged?.call();
  }

  void showSignatureDialog() async {
    if (widget.controller.isRegularOfficer) return;
    _resetPdfZoomToDefault();
    Uint8List? signatureImageBg;
    var isCleared = false;
    // Reset selectedSignatureId when dialog opens
    selectedSignatureName.value = '';

    // سمك الخط من الإعدادات المحفوظة — اللون حسب مستوى المستخدم (نائب=أخضر، مدير=أحمر)
    final defaultColor = widget.controller.isDeputyLevel
        ? AppColor.pdfBurnGreen
        : AppColor.pdfBurnRed;
    final savedSettings = await _loadSignatureSettings();
    Color selectedSignatureColor = defaultColor;
    double selectedStrokeWidth =
        (savedSettings['strokeWidth'] as double?) ?? 10.0;
    await _saveSignatureSettings(selectedSignatureColor, selectedStrokeWidth);

    // Recreate controller with loaded settings
    _controller.dispose();
    _controller = SignatureController(
      penStrokeWidth: selectedStrokeWidth,
      penColor: selectedSignatureColor,
      exportBackgroundColor: Colors.transparent,
    );
    print(
        '🎨 Initialized SignatureController with color: ${selectedSignatureColor.value}, stroke: $selectedStrokeWidth');

    // Variable to store the listener
    final hostContext = context;
    double dialogCanvasWidth = Get.width * _signatureDialogCanvasWidthFactor;
    double dialogCanvasHeight = Get.height * _signatureDialogCanvasHeightFactor;
    var attachDateWithDate = false;
    sig_model.Signature? selectedLibrarySignature;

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
                    'wared dialog applyPlacementMetaForSave library', {
                  'name': selectedLibrarySignature!.name,
                  'withDate': selectedLibrarySignature!.withDate,
                });
                _applyPlacementMetaFromSignature(selectedLibrarySignature!);
                return;
              }
              logSignatureDate('wared dialog applyPlacementMetaForSave drawn', {
                'attachDateWithDate': attachDateWithDate,
                'strokeWidth': selectedStrokeWidth,
              });
              _setSignaturePlacementMeta(
                withDate: attachDateWithDate,
                dateStrokeWidth:
                    attachDateWithDate ? selectedStrokeWidth : null,
                dateColor: attachDateWithDate ? selectedSignatureColor : null,
              );
            }

            // Dialog UI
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
                      // HEADER (ثابت)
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
                                signatureImage = null;
                                selectedBranchesText = null;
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
                                                      .lastChosenSignatureWared
                                                      .value = signature;
                                                }

                                                _applyPlacementMetaFromSignature(
                                                    signature);
                                                logSignatureDate(
                                                  'wared dialog library placed',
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
                                  color: style.borderColor,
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
                                                        const Color(0xFF3500FA);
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
                                                            Color(0xFF3500FA),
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
                                                                const Color(
                                                                    0xFF3500FA))
                                                            ? const Color(
                                                                0xFF3500FA)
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
                            ElevatedButton.icon(
                              icon: const Icon(
                                Icons.save,
                                size: 20,
                              ),
                              label: const Text('حفظ',
                                  style: TextStyle(
                                      fontFamily: "Cairo",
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
                              onPressed: () async {
                                if (!_controller.isNotEmpty) {
                                  showStatusSnackbar(
                                    'تنبيه',
                                    'ارسم توقيعًا جديدًا أولاً أو اختر من المكتبة',
                                    isSuccess: false,
                                  );
                                  return;
                                }
                                final combined =
                                    await buildCurrentSignatureBytes();
                                if (combined == null || combined.isEmpty) {
                                  showStatusSnackbar('تنبيه', 'التوقيع فارغ',
                                      isSuccess: false);
                                  return;
                                }
                                try {
                                  await _persistDrawnSignatureToLibrary(
                                    signatureBytes: combined,
                                    color: selectedSignatureColor,
                                    withDate: attachDateWithDate,
                                    dateStrokeWidth: attachDateWithDate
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

                                logSignatureDate('wared dialog saved to page', {
                                  'signatureWithDate': signatureWithDate,
                                  'hadNewDrawing': true,
                                });

                                await _commitSignatureToPage(
                                  bytes: combined,
                                  dialogCanvasWidth: dialogCanvasWidth,
                                  dialogCanvasHeight: dialogCanvasHeight,
                                );
                                if (!mounted) return;
                                Navigator.of(context).pop(true);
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
                                    signatureImage = null;
                                    selectedBranchesText = null;
                                  });
                                  Navigator.of(context).pop(false);
                                  widget.onStateChanged?.call();
                                }),
                            const SizedBox(width: 32),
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
        selectedBranchesText = null;
      });
      widget.onStateChanged?.call();
    }
  }

  /// Apply quick signature using global signature storage (across all documents)
  void applyQuickSignature() async {
    if (widget.controller.isRegularOfficer) return;
    finalizeCurrentStroke();
    logSignatureDate('wared applyQuickSignature start');

    // Second press while signature is on paper → hide (matches tooltip).
    if (signatureImage != null) {
      logSignatureDate('wared applyQuickSignature toggle hide');
      dismissPendingSignature();
      return;
    }

    _resetPdfZoomToDefault();
    try {
      // First priority: Get today's signature from global storage
      final todaySignatureBase64 =
          myServices.sharedPreferences.getString('wared_today_signature');
      if (todaySignatureBase64 != null && todaySignatureBase64.isNotEmpty) {
        logSignatureDate('wared applyQuickSignature using global prefs');
        try {
          final todaySignatureBytes = base64Decode(todaySignatureBase64);
          await _loadGlobalQuickSignatureMeta();

          await _applySignatureSizeFromDialogCanvas(todaySignatureBytes);
          if (!mounted) return;

          setState(() {
            // Clear image caches before setting new signature
            _clearSignatureImageCaches();
            signatureImage = todaySignatureBytes;
            lastAddedSignature = todaySignatureBytes; // Save as last added
            isSignatureAdded = true;
            isSignaturePlaced = false;
            isSignatureMode = true;
            isSignatureEditingMode = true; // Set to editing mode (draggable)

            // Only set default position if no signature exists yet
            if (absoluteSignaturePosition == null) {
              // Position signature in the center of the screen
              signaturePosition = Offset(
                Get.width * 0.1,
                Get.height * 0.4,
              );

              // Store absolute position for scroll tracking
              final scrollOffset =
                  scrollController.hasClients ? scrollController.offset : 0.0;
              absoluteSignaturePosition = Offset(
                Get.width * 0.1,
                Get.height * 0.4 + scrollOffset,
              );
            } else {
              // Preserve existing position - convert absolute position to viewport position
              final scrollOffset =
                  scrollController.hasClients ? scrollController.offset : 0.0;
              signaturePosition = Offset(
                absoluteSignaturePosition!.dx,
                absoluteSignaturePosition!.dy - scrollOffset,
              );
            }
          });

          // Save signature globally for future fast signature use
          _saveSignatureGlobally(todaySignatureBytes);

          // Clear any temporary signature data to prevent overlay conflicts
          clearTemporarySignature();

          print('Applied today\'s global signature');
          logSignatureDate('wared applyQuickSignature global applied', {
            'signatureWithDate': signatureWithDate,
          });
          // Notify parent widget about state change
          widget.onStateChanged?.call();
          return;
        } catch (e) {
          print('Error decoding today\'s signature: $e');
        }
      }

      // Second priority: Use the last signature that was actually added to the document
      if (lastAddedSignature != null) {
        logSignatureDate('wared applyQuickSignature using lastAdded');
        await _applySignatureSizeFromDialogCanvas(lastAddedSignature!);
        if (!mounted) return;
        _applyPlacementMetaFromLastAdded();

        setState(() {
          // Clear image caches before setting new signature
          _clearSignatureImageCaches();
          signatureImage = lastAddedSignature;
          isSignatureAdded = true;
          isSignaturePlaced = false;
          isSignatureMode = true;
          isSignatureEditingMode = true; // Set to editing mode (draggable)

          // Only set default position if no signature exists yet
          if (absoluteSignaturePosition == null) {
            // Position signature in the center of the screen
            signaturePosition = Offset(
              Get.width * 0.1,
              Get.height * 0.4,
            );

            // Store absolute position for scroll tracking
            final scrollOffset =
                scrollController.hasClients ? scrollController.offset : 0.0;
            absoluteSignaturePosition = Offset(
              Get.width * 0.1,
              Get.height * 0.4 + scrollOffset,
            );
          } else {
            // Preserve existing position - convert absolute position to viewport position
            final scrollOffset =
                scrollController.hasClients ? scrollController.offset : 0.0;
            signaturePosition = Offset(
              absoluteSignaturePosition!.dx,
              absoluteSignaturePosition!.dy - scrollOffset,
            );
          }
        });

        // Save signature globally for future fast signature use
        _saveSignatureGlobally(lastAddedSignature!);

        // Clear any temporary signature data to prevent overlay conflicts
        clearTemporarySignature();

        print('Applied last added signature');
        logSignatureDate('wared applyQuickSignature lastAdded applied', {
          'signatureWithDate': signatureWithDate,
          'lastAddedSignatureWithDate': lastAddedSignatureWithDate,
        });
        // Notify parent widget about state change
        widget.onStateChanged?.call();
        return; // Exit early since we found the last added signature
      }

      // Final fallback: Get the last chosen signature for wared, last used signature for wared, or default signature
      final lastChosenSignature =
          importSignaturesController.lastChosenSignatureWared.value;
      final lastUsedSignature =
          importSignaturesController.getLastUsedSignatureWared();
      final defaultSignature =
          importSignaturesController.getDefaultWaredSignature();

      // Priority: last chosen > last used > default
      final signatureToUse =
          lastChosenSignature ?? lastUsedSignature ?? defaultSignature;

      if (signatureToUse != null) {
        logSignatureDate('wared applyQuickSignature using library', {
          'name': signatureToUse.name,
          'withDate': signatureToUse.withDate,
        });
        // Load the signature image
        final file = File(signatureToUse.signaturePath);
        if (await file.exists()) {
          final bytes = await file.readAsBytes();

          await _loadSignatureAspectRatio(bytes);
          _applySignatureDisplaySize();
          _applyPlacementMetaFromSignature(signatureToUse);

          setState(() {
            // Clear image caches before setting new signature
            _clearSignatureImageCaches();
            signatureImage = bytes;
            lastAddedSignature = bytes; // Save as last added
            isSignatureAdded = true;
            isSignaturePlaced = false;
            isSignatureMode = true;
            isSignatureEditingMode = true; // Set to editing mode (draggable)

            // Only set default position if no signature exists yet
            if (absoluteSignaturePosition == null) {
              // Position signature in the center of the screen
              signaturePosition = Offset(
                Get.width * 0.1,
                Get.height * 0.4,
              );

              // Store absolute position for scroll tracking
              final scrollOffset =
                  scrollController.hasClients ? scrollController.offset : 0.0;
              absoluteSignaturePosition = Offset(
                Get.width * 0.1,
                Get.height * 0.4 + scrollOffset,
              );
            } else {
              // Preserve existing position - convert absolute position to viewport position
              final scrollOffset =
                  scrollController.hasClients ? scrollController.offset : 0.0;
              signaturePosition = Offset(
                absoluteSignaturePosition!.dx,
                absoluteSignaturePosition!.dy - scrollOffset,
              );
            }
          });

          // Save signature globally for future fast signature use
          _saveSignatureGlobally(bytes);

          // Clear any temporary signature data to prevent overlay conflicts
          clearTemporarySignature();

          // Update the last_used timestamp for this signature
          if (signatureToUse.id != null) {
            await importSignaturesController
                .updateSignatureLastUsed(signatureToUse.id!);
          }

          // Notify parent widget about state change
          widget.onStateChanged?.call();
        } else {
          // If file doesn't exist, show error
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
                content: Text('ملف التوقيع غير موجود: ${signatureToUse.name}')),
          );
        }
      } else {
        // No signatures available, show message
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('لا توجد توقيعات متاحة')),
        );
      }
    } catch (e) {
      print('Error applying quick signature: $e');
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

  // Helper method to check if a color is selected (with tolerance for slight differences)
  bool _isColorSelected(Color selectedColor, Color targetColor) {
    // Direct comparison first
    if (selectedColor == targetColor) {
      return true;
    }

    // Check if colors are very close (within 5 RGB values)
    final redDiff = (selectedColor.red - targetColor.red).abs();
    final greenDiff = (selectedColor.green - targetColor.green).abs();
    final blueDiff = (selectedColor.blue - targetColor.blue).abs();

    return redDiff <= 5 && greenDiff <= 5 && blueDiff <= 5;
  }

  // Save the last selected color and stroke width
  Future<void> _saveSignatureSettings(Color color, double strokeWidth) async {
    try {
      await myServices.sharedPreferences
          .setString('wared_last_signature_color', color.value.toString());
      await myServices.sharedPreferences
          .setDouble('wared_last_stroke_width', strokeWidth);
      print(
          'Saved signature settings: color=${color.value}, stroke=$strokeWidth');
    } catch (e) {
      print('Error saving signature settings: $e');
    }
  }

  // Load the last selected color and stroke width
  Future<Map<String, dynamic>> _loadSignatureSettings() async {
    try {
      final colorValue =
          myServices.sharedPreferences.getString('wared_last_signature_color');
      final strokeWidth =
          myServices.sharedPreferences.getDouble('wared_last_stroke_width');

      // لون افتراضي أحمر — دايلوج الفتح يفرض الأحمر دائماً
      Color color = AppColor.pdfBurnRed;
      double width = strokeWidth ?? 10.0;

      if (colorValue != null) {
        color = AppColor.migrateLegacyInk(Color(int.parse(colorValue)));
      }

      print('Loaded signature settings: color=${color.value}, stroke=$width');
      return {'color': color, 'strokeWidth': width};
    } catch (e) {
      print('Error loading signature settings: $e');
      return {'color': AppColor.pdfBurnRed, 'strokeWidth': 10.0};
    }
  }

  Future<void> savePdfWithSignature() async {
    if (signatureImage == null || isSaving) {
      return;
    }
    if (originalPdfBytes == null) {
      return;
    }

    if (mounted) {
      setState(() {
        isSaving = true;
      });
    }

    try {
      final pdfDoc = pdf.PdfDocument(inputBytes: originalPdfBytes!);
      final totalPages = pdfDoc.pages.count;
      var currentPageNumber = pdfViewerController.pageNumber;

      // Ensure page number is valid, default to page 1 if invalid
      if (currentPageNumber < 1 || currentPageNumber > totalPages) {
        currentPageNumber = 1;
      }

      final page = pdfDoc.pages[currentPageNumber - 1];
      await PdfPageBurnFrame.run(page, (graphics, pdfPageSize) {
        return _drawSignatureOnPdfPage(graphics, pdfPageSize);
      });

      final newPdfBytes = pdfDoc.saveSync();

      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      final updatedDocsDir = await _resolveWaredEditedPdfDirectory(documentId);
      if (!await updatedDocsDir.exists()) {
        await updatedDocsDir.create(recursive: true);
      }
      final updatedFileName = '${documentId}_edited.pdf';
      final updatedFilePath = path.join(updatedDocsDir.path, updatedFileName);
      final updatedFile = File(updatedFilePath);

      await updatedFile.writeAsBytes(newPdfBytes);

      await _saveToDocumentFiles(documentId, updatedFilePath, updatedFileName);
      widget.controller.pdffi = updatedFile;
      await widget.controller.reloadLocalMainDocument();

      // Update originalPdfBytes with the new PDF that contains signature
      originalPdfBytes = Uint8List.fromList(newPdfBytes);

      // Reset isSaving immediately after successful save
      isSaving = false;

      if (mounted) {
        setState(() {
          pdfBytesForViewer = Uint8List.fromList(newPdfBytes);
          signatureImage = null;
          isSignaturePlaced = true;
          isSignatureMode = false;
        });

        // Notify parent widget about state change
        widget.onStateChanged?.call();
      }

      // Refresh the inbox controller to reflect changes
      try {
        await widget.controller.refreshSourceInbox();
        print('Refreshed inbox controller after signature save');
      } catch (e) {
        print('Could not refresh inbox controller: $e');
      }

      if (mounted) {
        pdfViewerController.jumpToPage(pdfViewerController.pageNumber);
        // Removed individual snackbar - will show final success message in handleSave
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
    }
  }

  /// يسجّل PDF المعدّل كـ file_type=2. يعيد true عند النجاح.
  /// يمسح أي صف بنفس المسار (UNIQUE على file_path) وأي صف type=2 لنفس المكاتبة.
  Future<bool> _saveToDocumentFiles(
      String documentId, String filePath, String fileName) async {
    if (widget.controller.isReadOnly) return false;
    try {
      final table = widget.controller.filesTable;
      final escapedId = documentId.replaceAll("'", "''");
      final escapedPath = filePath.replaceAll("'", "''");
      final escapedName = fileName.replaceAll("'", "''");
      final ext =
          path.extension(filePath).replaceFirst('.', '').replaceAll("'", "''");

      // امسح النسخ المعدّلة السابقة لهذه المكاتبة
      await _db.deleteData(
        "DELETE FROM $table "
        "WHERE document_id = '$escapedId' AND file_type = '2'",
      );
      // امسح أي صف يحتفظ بنفس المسار (UNIQUE) حتى لو file_type مختلف
      await _db.deleteData(
        "DELETE FROM $table WHERE file_path = '$escapedPath'",
      );

      await _db.insertData(
        '''
          INSERT INTO $table (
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
        inbox: 'wared',
        documentId: documentId,
        filePath: filePath,
        fileName: fileName,
        saveContext: 'sqlite file_type=2',
      );
      print(
          '[OFFLINE-SAVE-BURN] ✅ SQLite INSERT file_type=2 OK path=$filePath');
      return true;
    } catch (e, st) {
      print('[OFFLINE-SAVE-BURN] ❌ Error saving to documentFiles: $e');
      print('[OFFLINE-SAVE-BURN] stack: $st');
      print('Error saving to documentFiles database: $e');
      return false;
    }
  }

  Future<void> showDistributionDialog() async {
    await widget.controller.getManagerLevel();
    if (!mounted) return;
    showDialog(
      context: context,
      barrierColor: Colors.black54,
      useSafeArea: true,
      builder: (context) => DistributionDialog(
        controller: widget.controller,
        currentDistributionText:
            selectedBranchesText, // Pass current distribution text
      ),
    ).then((value) {
      if (value != null && value is String) {
        if (widget.controller.isRegularOfficer) {
          setState(() {
            selectedBranchesText = null;
            isTextEditingMode = false;
          });
          print('Regular officer: distribution selected without PDF overlay.');
          widget.onStateChanged?.call();
          return;
        }

        setState(() {
          _resetPdfZoomToDefault();
          selectedBranchesText = value;

          // Only set default position if no text exists yet
          if (absoluteTextPosition == null) {
            textPosition = const Offset(300, 250);

            // Store absolute position for scroll tracking
            final scrollOffset =
                scrollController.hasClients ? scrollController.offset : 0.0;
            absoluteTextPosition = Offset(
              Get.width * 0.6,
              Get.height * 0.3 + scrollOffset,
            );
          } else {
            // Preserve existing position - convert absolute position to viewport position
            final scrollOffset =
                scrollController.hasClients ? scrollController.offset : 0.0;
            textPosition = Offset(
              absoluteTextPosition!.dx,
              absoluteTextPosition!.dy - scrollOffset,
            );
          }

          textScale = 1.0; // No scaling, fixed font size
          isTextEditingMode = true; // Set to editing mode (draggable)

          // Calculate dimensions based on the actual text content and fixed font size
          final measured = _measureTextSize(
              selectedBranchesText!, _distributionOverlayFontSize);
          textWidth = measured.width;
          textHeight = measured.height;

          // Don't clear drawing lines when text is selected - keep them visible
          // The drawings will be preserved and can be saved together with text
        });

        print('═══════════════════════════════════════════════════════');
        print('📝 بعد إغلاق Dialog التوزيعات');
        print('═══════════════════════════════════════════════════════');

        var currentDoc = widget
            .controller.documents[widget.controller.currentDocumentIndex.value];
        var managerLevel = widget.controller.managerLevel.value;

        print('📄 معلومات المكاتبة:');
        print('   - Document Number: ${currentDoc.documentNumber}');
        print('   - From Manager: ${currentDoc.fromManager}');
        print('   - From Deputy: ${currentDoc.fromDeputy}');
        print('   - Manager Level: $managerLevel');
        print('');

        print('📋 التوزيعات المختارة حالياً:');
        for (var branch in widget.controller.selectedBranches) {
          print('   🔹 ${branch.branchName}');
          print('      Code: ${branch.branchCode}');
          print('      is_from_manager: ${branch.isFromManager}');
          print('      is_from_deputy: ${branch.isFromDeputy}');
          print(
              '      distributionType: ${branch.distributionType} (${branch.distributionType == 1 ? "أساسي" : "معلومية"})');
          print('      isSelected: ${branch.isSelected}');
        }
        print('');

        print('📝 النص الكامل المُرجع:');
        print('---------------------------------------------------');
        print(value);
        print('---------------------------------------------------');
        print('');

        print('🎨 تحليل الأسطر والألوان:');
        var lines = value.split('\n');
        for (int i = 0; i < lines.length; i++) {
          var line = lines[i];
          if (line.contains('•')) {
            var color = managerLevel == "2" ? "🟢 أخضر" : "🔴 أحمر";
            print('   $i: "$line" → $color (توزيعة جديدة)');
          } else if (line.contains('__')) {
            print('   $i: "$line" → عنوان (أساسي/معلومية)');
          } else if (line.isNotEmpty) {
            // توزيعات أصلية (جايه من المدير/النائب)
            bool isOriginal = widget.controller.selectedBranches.any((b) =>
                b.branchName.trim() == line.trim() &&
                ((b.isFromManager == "1" || b.isFromManager == "1.0") ||
                    (b.isFromDeputy == "1" || b.isFromDeputy == "1.0")));

            String color = "غير محدد";
            if (isOriginal) {
              // توزيعة أصلية - نطبق المنطق القديم
              if (managerLevel == "1" &&
                  (currentDoc.fromDeputy == "1" ||
                      currentDoc.fromDeputy == "1.0")) {
                color = "🟢 أخضر";
              } else if (managerLevel == "2" &&
                  (currentDoc.fromManager == "1" ||
                      currentDoc.fromManager == "1.0")) {
                color = "🔴 أحمر";
              } else {
                color = managerLevel == "2" ? "🟢 أخضر" : "🔴 أحمر";
              }
            } else {
              // توزيعة جديدة يضيفها المستخدم الحالي
              color = managerLevel == "2" ? "🟢 أخضر" : "🔴 أحمر";
            }
            print('   $i: "$line" → $color');
          }
        }
        print('═══════════════════════════════════════════════════════');

        print('hasPendingText after dialog: ${hasPendingText()}');

        // Notify parent widget about state change
        widget.onStateChanged?.call();
      } else {
        // Dialog was cancelled - preserve existing distribution text
        print('Distribution dialog cancelled, preserving existing text');
        widget.onStateChanged?.call();
      }
    });
  }

  /// أحمر/أخضر أغمق للتحريق والعرض على الصندوق — نفس لون القلم والتوقيع.
  static const Color _pdfBurnRed = AppColor.pdfBurnRed;
  static const Color _pdfBurnGreen = AppColor.pdfBurnGreen;

  /// لون موحّد عند حرق النص على الورقة (توزيعات + تأشيرات + ملاحظات): أخضر للنائب، أحمر للمدير.
  Color _pdfBurnColor() {
    return widget.controller.managerLevel.value == '2'
        ? _pdfBurnGreen
        : _pdfBurnRed;
  }

  // Helper to measure text size with formatting
  Size _measureTextSize(String text, double fontSize,
      {bool isFromOriginalDoc = false,
      Color? forceBurnColor,
      double? maxWidth}) {
    final span = _parseFormattedTextSpan(text, fontSize,
        isFromOriginalDoc: isFromOriginalDoc, forceBurnColor: forceBurnColor);
    final tp = TextPainter(
      text: span,
      textAlign: TextAlign.right,
      textDirection: TextDirection.rtl,
      maxLines: null,
      strutStyle: _annotationStrut(fontSize),
    );
    tp.layout(maxWidth: maxWidth ?? double.infinity);
    return tp.size;
  }

  /// نفس سقف عرض صندوق التوزيعات على الشاشة — بدونه التحريق يطلع أعرض ويمين.
  double get _distributionContentMaxWidth => Get.width * 0.61;

  static const double _textOverlayPadding = 8.0;

  /// Extra room so multi-line معلومية names are not clipped at the box bottom.
  static const double _distributionOverlayHeightBuffer = 16.0;
  static const double _distributionOverlayWidthBuffer = 8.0;
  static const double _distributionOverlayFontSize = 18.0;
  static const String _annotationFontFamily = 'Arial';
  static const double _annotationLineHeight = 1.15;
  static const String _asasyHeader = '__أساسى__:';
  static const String _malomyaHeader = '__معلومية__:';
  static const String _managerBriefingCode = '17744';

  Size _distributionOverlayBoxSize() {
    return Size(
      textWidth + _textOverlayPadding * 2 + _distributionOverlayWidthBuffer,
      textHeight + _textOverlayPadding * 2 + _distributionOverlayHeightBuffer,
    );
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

  Future<({Uint8List bytes, Size screenSize})?> _rasterizeDistributionOverlay({
    required String text,
    required bool isFromOriginalDoc,
    required Color burnColor,
    required double fontSize,
  }) async {
    const pad = _textOverlayPadding;
    const pixelRatio = 4.0;
    final box = _distributionOverlayBoxSize();
    final innerW = math.max(8.0, box.width - pad * 2);
    final span = _parseFormattedTextSpan(
      text,
      fontSize * pixelRatio,
      isFromOriginalDoc: isFromOriginalDoc,
      forceBurnColor: burnColor,
    );
    final textPainter = TextPainter(
      text: span,
      textAlign: TextAlign.right,
      textDirection: TextDirection.rtl,
      strutStyle: _annotationStrut(fontSize * pixelRatio),
    )..layout();

    final screenW =
        math.max(box.width, textPainter.width / pixelRatio + pad * 2);
    final screenH =
        math.max(box.height, textPainter.height / pixelRatio + pad * 2);
    final imagePixelWidth = math.max(1, (screenW * pixelRatio).round());
    final imagePixelHeight = math.max(1, (screenH * pixelRatio).round());

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(
      Rect.fromLTWH(
          0, 0, imagePixelWidth.toDouble(), imagePixelHeight.toDouble()),
      Paint()..color = Colors.transparent,
    );
    final textOffset = Offset(pad * pixelRatio, pad * pixelRatio);
    // الرسم المتكرر يغمّق حافة التنعيم، فالحرف يطلع مصمت زي نص الويب.
    for (var i = 0; i < 3; i++) {
      textPainter.paint(canvas, textOffset);
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(imagePixelWidth, imagePixelHeight);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    if (byteData == null) return null;
    return (
      bytes: byteData.buffer.asUint8List(),
      screenSize: Size(screenW, screenH),
    );
  }

  StrutStyle _annotationStrut(double fontSize) {
    return StrutStyle(
      fontSize: fontSize,
      height: _annotationLineHeight,
      leading: 0,
      fontFamily: _annotationFontFamily,
      fontWeight: AppColor.pdfAnnotationFontWeight,
      forceStrutHeight: true,
    );
  }

  bool _isManagerBriefingBranch(Map<String, String> branch) {
    final code = branch['branch_code'] ?? '';
    final name = branch['branch_name'] ?? '';
    return code == _managerBriefingCode || name.contains('إحاطة السيد المدير');
  }

  List<Map<String, String>> _dedupeManagerBriefing(
    List<Map<String, String>> briefing,
  ) {
    final seen = <String>{};
    final out = <Map<String, String>>[];
    for (final b in briefing) {
      final code = (b['branch_code'] ?? '').trim();
      final name = (b['branch_name'] ?? '').trim();
      final key = code.isNotEmpty ? 'c:$code' : 'n:$name';
      if (key == 'c:' || key == 'n:' || seen.contains(key)) continue;
      seen.add(key);
      out.add(b);
    }
    return out;
  }

  List<Map<String, String>> _briefingNewNotAlreadyIn(
    List<Map<String, String>> briefingNew,
    List<Map<String, String>> briefingBranches,
  ) {
    final existingCodes = briefingBranches
        .map((b) => (b['branch_code'] ?? '').trim())
        .where((c) => c.isNotEmpty)
        .toSet();
    final existingNames = briefingBranches
        .map((b) => (b['branch_name'] ?? '').trim())
        .where((n) => n.isNotEmpty)
        .toSet();
    return briefingNew.where((b) {
      final code = (b['branch_code'] ?? '').trim();
      final name = (b['branch_name'] ?? '').trim();
      if (code.isNotEmpty && existingCodes.contains(code)) return false;
      if (name.isNotEmpty && existingNames.contains(name)) return false;
      return true;
    }).toList();
  }

  bool _resultHasManagerBriefingText(List<String> resultParts) {
    for (final part in resultParts) {
      if (part.contains('إحاطة السيد المدير')) return true;
    }
    return false;
  }

  List<Map<String, String>> _extractManagerBriefing(
      List<Map<String, String>> asasy, List<Map<String, String>> malomya) {
    final briefing = _dedupeManagerBriefing([
      ...asasy.where(_isManagerBriefingBranch),
      ...malomya.where(_isManagerBriefingBranch),
    ]);
    asasy.removeWhere(_isManagerBriefingBranch);
    malomya.removeWhere(_isManagerBriefingBranch);
    return briefing;
  }

  void _appendManagerBriefingLines(
    List<String> resultParts,
    List<Map<String, String>> briefing, {
    bool bullets = false,
  }) {
    final unique = _dedupeManagerBriefing(briefing);
    if (unique.isEmpty) return;
    String lineFor(Map<String, String> branch) {
      final name = branch['branch_name'] ?? '';
      return bullets ? '• $name' : name;
    }

    if (!resultParts.contains(_asasyHeader) &&
        !resultParts.contains(_malomyaHeader)) {
      resultParts.add(_asasyHeader);
      resultParts.add(lineFor(unique.first));
      if (unique.length > 1) {
        resultParts.add(_malomyaHeader);
        resultParts.add(unique.skip(1).map(lineFor).join('\n'));
      }
      return;
    }
    if (!resultParts.contains(_malomyaHeader)) {
      resultParts.add(_malomyaHeader);
    }
    resultParts.add(unique.map(lineFor).join('\n'));
  }

  Size _measureTextSizeForManagerNotes(
    String text,
    double fontSize,
  ) {
    final span = _parseFormattedTextSpanForManagerNotes(
      text,
      fontSize,
    );
    final tp = TextPainter(
      text: span,
      textAlign: TextAlign.right,
      textDirection: TextDirection.rtl,
      maxLines: null,
    );
    tp.layout();
    return tp.size;
  }

  TextSpan _parseFormattedTextSpanForManagerNotes(
    String text,
    double fontSize,
  ) {
    final List<TextSpan> spans = [];
    final lines = text.split('\n');

    // Determine text color based on manager level and isFromManager flag (matches overlay logic)
    const textColor = _pdfBurnRed;

    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];

      // Regular text without formatting - make bold

      if (line.isNotEmpty) {
        spans.add(TextSpan(
          text: line,
          style: TextStyle(
            fontSize: fontSize,
            color: textColor,
            fontFamily: "Arial",
            height: _annotationLineHeight,
            fontWeight: AppColor.pdfAnnotationFontWeight,
          ),
        ));
      }

      // Add line break if not the last line
      if (i < lines.length - 1) {
        spans.add(const TextSpan(text: '\n'));
      }
    }

    return TextSpan(children: spans);
  }

  // Helper to parse formatted text (bold/underline)
  TextSpan _parseFormattedTextSpan(String text, double fontSize,
      {bool isFromOriginalDoc = false, Color? forceBurnColor}) {
    var managerLevel = widget.controller.managerLevel.value;
    final List<TextSpan> spans = [];
    final lines = text.split('\n');

    // تحديد اللون بناءً على المنطق الجديد
    Color textColor;

    // حساب عدد التوزيعات الأصلية (بدون •) لتحديد لون العناوين
    int originalDistCount = lines
        .where((line) =>
            line.isNotEmpty &&
            !line.contains('__') &&
            !line.contains('**') &&
            !line.contains('•'))
        .length;
    bool allNewDistributions = originalDistCount == 0;

    if (forceBurnColor != null) {
      // عند الحرق على الـ PDF: لون موحّد (أحمر للمدير / أخضر للنائب)
      textColor = forceBurnColor;
    } else if (isFromOriginalDoc && !allNewDistributions) {
      // التوزيعة جت مع المكاتبة الأصلية وليست كلها جديدة
      var currentDoc = widget
          .controller.documents[widget.controller.currentDocumentIndex.value];

      if (managerLevel == "1") {
        // المدير فاتح → التوزيعات من النائب خضراء
        if (currentDoc.fromDeputy == "1" || currentDoc.fromDeputy == "1.0") {
          textColor = AppColor.pdfBurnGreen;
        } else {
          textColor = AppColor.pdfBurnRed;
        }
      } else if (managerLevel == "2") {
        // النائب فاتح → التوزيعات من المدير حمراء
        if (currentDoc.fromManager == "1" || currentDoc.fromManager == "1.0") {
          textColor = AppColor.pdfBurnRed;
        } else {
          textColor = AppColor.pdfBurnGreen;
        }
      } else {
        textColor = AppColor.pdfBurnRed; // مستوى غير معروف
      }
    } else {
      // التوزيعة جديدة (يضيفها المستخدم الحالي) أو كل التوزيعات جديدة
      textColor = AppColor.inkForManagerLevel(managerLevel);
    }

    final hasDistributionHeaders = lines.any((l) =>
        distributionSectionHeaderWord(l) != null ||
        l.contains('__أساسى') ||
        l.contains('__أساسي') ||
        l.contains('__معلومية'));
    String? currentSection;
    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      final headerWord = distributionSectionHeaderWord(line);
      if (headerWord != null) currentSection = headerWord;
      final indent = (hasDistributionHeaders &&
              headerWord == null &&
              currentSection != null &&
              line.trim().isNotEmpty)
          ? distributionBranchIndent(currentSection, fontSize)
          : '';

      // Check for • FIRST (new distributions) - must be before all other checks
      if (line.contains('•')) {
        // على الشاشة: أخضر للنائب / أحمر للمدير — عند الحرق: لون موحّد
        Color newDistColor =
            forceBurnColor ?? AppColor.inkForManagerLevel(managerLevel);
        print(
            '🎨 [PDF] لون التوزيعة الجديدة: ${newDistColor == AppColor.pdfBurnGreen ? "🟢 أخضر" : "🔴 أحمر"} - Line: $line');
        // إزالة علامة • عند العرض فقط
        String displayLine = indent + line.replaceAll('•', '').trim();
        spans.add(TextSpan(
          text: displayLine,
          style: TextStyle(
            fontSize: fontSize,
            color: newDistColor,
            fontFamily: "Arial",
            height: _annotationLineHeight,
            fontWeight: AppColor.pdfAnnotationFontWeight,
          ),
        ));
      }
      // Check for bold text (surrounded by **)
      else if (line.contains('**')) {
        if (indent.isNotEmpty) {
          spans.add(TextSpan(
            text: indent,
            style: TextStyle(
              fontSize: fontSize,
              color: textColor,
              fontFamily: "Arial",
              height: _annotationLineHeight,
              fontWeight: AppColor.pdfAnnotationFontWeight,
            ),
          ));
        }
        final parts = line.split('**');
        for (int j = 0; j < parts.length; j++) {
          if (j % 2 == 0) {
            // Regular text - make bold
            if (parts[j].isNotEmpty) {
              spans.add(TextSpan(
                text: parts[j],
                style: TextStyle(
                  fontSize: fontSize,
                  color: textColor,
                  fontFamily: "Arial",
                  height: _annotationLineHeight,
                  fontWeight: AppColor.pdfAnnotationFontWeight,
                ),
              ));
            }
          } else {
            // Bold text
            if (parts[j].isNotEmpty) {
              spans.add(TextSpan(
                text: parts[j],
                style: TextStyle(
                  fontSize: fontSize,
                  color: textColor,
                  fontFamily: "Arial",
                  height: _annotationLineHeight,
                  fontWeight: AppColor.pdfAnnotationFontWeight,
                ),
              ));
            }
          }
        }
      }

      // Check for underlined text (surrounded by __)
      else if (line.contains('__')) {
        final parts = line.split('__');
        for (int j = 0; j < parts.length; j++) {
          if (j % 2 == 0) {
            // Regular text - make bold
            if (parts[j].isNotEmpty) {
              spans.add(TextSpan(
                text: parts[j],
                style: TextStyle(
                  fontSize: fontSize,
                  color: textColor,
                  fontFamily: "Arial",
                  height: _annotationLineHeight,
                  fontWeight: AppColor.pdfAnnotationFontWeight,
                ),
              ));
            }
          } else {
            // Underlined text - make bold too
            if (parts[j].isNotEmpty) {
              spans.add(TextSpan(
                text: parts[j],
                style: TextStyle(
                  fontSize: fontSize,
                  color: textColor,
                  fontFamily: "Arial",
                  height: _annotationLineHeight,
                  decoration: TextDecoration.underline,
                  fontWeight: AppColor.pdfAnnotationFontWeight,
                ),
              ));
            }
          }
        }
      }
      // Regular text without formatting - make bold
      else {
        if (line.isNotEmpty) {
          spans.add(TextSpan(
            text: indent + line,
            style: TextStyle(
              fontSize: fontSize,
              color: textColor,
              fontFamily: "Arial",
              height: _annotationLineHeight,
              fontWeight: AppColor.pdfAnnotationFontWeight,
            ),
          ));
        }
      }

      // Add line break if not the last line
      if (i < lines.length - 1) {
        spans.add(const TextSpan(text: '\n'));
      }
    }

    return TextSpan(children: spans);
  }

  // Helper to parse formatted text for overlay (matches TextAnnotationOverlay styling)
  List<TextSpan> _parseFormattedTextSpanForOverlay(
      String text, double fontSize) {
    var managerLevel = widget.controller.managerLevel.value;
    final List<TextSpan> spans = [];
    final lines = text.split('\n');

    // تحديد لون العناوين بناءً على محتوى التوزيعات
    var currentDoc = widget
        .controller.documents[widget.controller.currentDocumentIndex.value];

    // حساب عدد التوزيعات الأصلية (بدون •)
    int originalDistCount = lines
        .where((line) =>
            line.isNotEmpty &&
            !line.contains('__') &&
            !line.contains('**') &&
            !line.contains('•'))
        .length;

    // تحديد لون العناوين
    Color headerColor;
    bool allNewDistributions = originalDistCount == 0;

    if (allNewDistributions) {
      // كل التوزيعات جديدة → لون المستخدم الحالي (أحمر لو المستوى مش نائب)
      headerColor = AppColor.inkForManagerLevel(managerLevel);
    } else {
      // يوجد توزيعات أصلية → لون المُرسل الأصلي
      if (managerLevel == "1") {
        if (currentDoc.fromDeputy == "1" || currentDoc.fromDeputy == "1.0") {
          headerColor = AppColor.pdfBurnGreen;
        } else {
          headerColor = AppColor.pdfBurnRed;
        }
      } else if (managerLevel == "2") {
        if (currentDoc.fromManager == "1" || currentDoc.fromManager == "1.0") {
          headerColor = AppColor.pdfBurnRed;
        } else {
          headerColor = AppColor.pdfBurnGreen;
        }
      } else {
        // مستوى غير معروف → أحمر (افتراضي المدير)
        headerColor = AppColor.pdfBurnRed;
      }
    }

    final hasDistributionHeaders = lines.any((l) =>
        distributionSectionHeaderWord(l) != null ||
        l.contains('__أساسى') ||
        l.contains('__أساسي') ||
        l.contains('__معلومية'));
    String? currentSection;
    for (int i = 0; i < lines.length; i++) {
      final line = lines[i];
      final headerWord = distributionSectionHeaderWord(line);
      if (headerWord != null) currentSection = headerWord;
      final indent = (hasDistributionHeaders &&
              headerWord == null &&
              currentSection != null &&
              line.trim().isNotEmpty)
          ? distributionBranchIndent(currentSection, fontSize)
          : '';

      // Check for • FIRST (new distributions)
      if (line.contains('•')) {
        Color newDistColor = AppColor.inkForManagerLevel(managerLevel);
        // إزالة علامة • عند العرض فقط
        String displayLine = indent + line.replaceAll('•', '').trim();
        spans.add(TextSpan(
          text: displayLine,
          style: TextStyle(
            fontSize: fontSize,
            color: newDistColor,
            fontFamily: "Arial",
            height: _annotationLineHeight,
            fontWeight: AppColor.pdfAnnotationFontWeight,
          ),
        ));
      }
      // Check for bold text (surrounded by **)
      else if (line.contains('**')) {
        if (indent.isNotEmpty) {
          spans.add(TextSpan(
            text: indent,
            style: TextStyle(
              fontSize: fontSize,
              color: AppColor.inkForManagerLevel(managerLevel),
              fontFamily: "Arial",
              height: _annotationLineHeight,
              fontWeight: AppColor.pdfAnnotationFontWeight,
            ),
          ));
        }
        final parts = line.split('**');
        for (int j = 0; j < parts.length; j++) {
          if (j % 2 == 0) {
            // Regular text - make bold
            if (parts[j].isNotEmpty) {
              spans.add(TextSpan(
                text: parts[j],
                style: TextStyle(
                  fontSize: fontSize,
                  color: AppColor.inkForManagerLevel(managerLevel),
                  fontFamily: "Arial",
                  height: _annotationLineHeight,
                  fontWeight: AppColor.pdfAnnotationFontWeight,
                ),
              ));
            }
          } else {
            // Bold text
            if (parts[j].isNotEmpty) {
              spans.add(TextSpan(
                text: parts[j],
                style: TextStyle(
                  fontSize: fontSize,
                  color: AppColor.inkForManagerLevel(managerLevel),
                  fontFamily: "Arial",
                  height: _annotationLineHeight,
                  fontWeight: AppColor.pdfAnnotationFontWeight,
                ),
              ));
            }
          }
        }
      }
      // Check for underlined text (surrounded by __)
      else if (line.contains('__')) {
        final parts = line.split('__');
        for (int j = 0; j < parts.length; j++) {
          if (j % 2 == 0) {
            // Regular text - make bold
            if (parts[j].isNotEmpty) {
              spans.add(TextSpan(
                text: parts[j],
                style: TextStyle(
                  fontSize: fontSize,
                  color: AppColor.inkForManagerLevel(managerLevel),
                  fontFamily: "Arial",
                  height: _annotationLineHeight,
                  fontWeight: AppColor.pdfAnnotationFontWeight,
                ),
              ));
            }
          } else {
            // Underlined text (headers like أساسى: and معلومية:) - use headerColor
            if (parts[j].isNotEmpty) {
              spans.add(TextSpan(
                text: parts[j],
                style: TextStyle(
                  fontSize: fontSize,
                  color: headerColor,
                  fontFamily: "Arial",
                  height: _annotationLineHeight,
                  decoration: TextDecoration.underline,
                  fontWeight: AppColor.pdfAnnotationFontWeight,
                ),
              ));
            }
          }
        }
      }
      // Regular text without formatting - make bold
      else {
        if (line.isNotEmpty) {
          spans.add(TextSpan(
            text: indent + line,
            style: TextStyle(
              fontSize: fontSize,
              color: AppColor.inkForManagerLevel(managerLevel),
              fontFamily: "Arial",
              height: _annotationLineHeight,
              fontWeight: AppColor.pdfAnnotationFontWeight,
            ),
          ));
        }
      }

      // Add line break if not the last line
      if (i < lines.length - 1) {
        spans.add(const TextSpan(text: '\n'));
      }
    }

    return spans;
  }

  // Function to show static distribution dialog - useful for predefined text options
  Future<void> savePdfWithText() async {
    if (selectedBranchesText == null || isSaving) {
      return;
    }
    if (originalPdfBytes == null) {
      return;
    }

    if (mounted) {
      setState(() {
        isSaving = true;
      });
    }

    try {
      final burnDistributions = await _shouldBurnDistributionsOnPdf();
      print(
          '[OFFLINE-SAVE-BURN] savePdfWithText mode=${_saveDiagMode()} burn=$burnDistributions doc=${_currentSaveDocId()}');
      if (!burnDistributions) {
        print(
            '[OFFLINE-SAVE-BURN] ⏭ savePdfWithText: تخطي التحريق — SQLite فقط');
        await widget.controller.saveDistribution();
        await _db.updateData(
            "UPDATE ${widget.controller.documentsTable} SET is_distributed = 1 WHERE document_id = '${widget.controller.documents[widget.controller.currentDocumentIndex.value].documentId}'");
        if (mounted) {
          setState(() {
            isSaving = false;
            selectedBranchesText = null;
          });
          widget.onStateChanged?.call();
        }
        return;
      }

      // Use the current PDF bytes (which may already contain drawings and signatures)
      // instead of the original PDF bytes
      final currentPdfBytes = originalPdfBytes ?? Uint8List(0);
      print('Text save - using PDF bytes length: ${currentPdfBytes.length}');

      final pdfDoc = pdf.PdfDocument(inputBytes: currentPdfBytes);
      final totalPages = pdfDoc.pages.count;
      var currentPageNumber = pdfViewerController.pageNumber;

      // Ensure page number is valid, default to page 1 if invalid
      if (currentPageNumber < 1 || currentPageNumber > totalPages) {
        currentPageNumber = 1;
      }

      final page = pdfDoc.pages[currentPageNumber - 1];
      final text = selectedBranchesText!;
      final fontSize = _distributionOverlayFontSize * textScale;

      // Check if text is from original document (manager or deputy)
      final isFromOriginalDoc = widget.controller.selectedBranches.any(
          (branch) =>
              (branch.isFromManager == "1" || branch.isFromManager == "1.0") ||
              (branch.isFromDeputy == "1" || branch.isFromDeputy == "1.0"));

      final burnColor = _pdfBurnColor();
      _refreshPdfPageGeometry();
      final raster = await _rasterizeDistributionOverlay(
        text: text,
        isFromOriginalDoc: isFromOriginalDoc,
        burnColor: burnColor,
        fontSize: fontSize,
      );
      if (raster == null) {
        throw Exception('Failed to convert text to image');
      }

      // Convert text position to absolute coordinates (add scroll offset)
      final scrollOffset =
          scrollController.hasClients ? scrollController.offset : 0.0;
      final absoluteTextPosition = Offset(
        textPosition.dx,
        textPosition.dy + scrollOffset,
      );

      await PdfPageBurnFrame.run(page, (graphics, pdfPageSize) async {
        final pdfPosition = await _convertAbsoluteToPdfCoordinates(
          absoluteTextPosition,
          pdfPageSize,
        );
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
      });
      // ... rest of the function unchanged ...

      // Save PDF with error handling
      Uint8List newPdfBytes;
      try {
        final pdfBytes = pdfDoc.saveSync();
        if (pdfBytes.isEmpty) {
          throw Exception('Generated PDF is empty');
        }
        newPdfBytes = Uint8List.fromList(pdfBytes);
      } catch (e) {
        throw Exception('Failed to save PDF: $e');
      }

      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      final saveDir = await _resolveWaredEditedPdfDirectory(documentId);
      if (!await saveDir.exists()) {
        await saveDir.create(recursive: true);
      }
      final newFileName = '${documentId}_edited.pdf';
      final newFilePath = path.join(saveDir.path, newFileName);

      final newFile = File(newFilePath);
      await newFile.writeAsBytes(newPdfBytes);
      await widget.controller.saveDistribution();
      final dbOk =
          await _saveToDocumentFiles(documentId, newFilePath, newFileName);
      if (!dbOk) {
        throw Exception('فشل تسجيل file_type=2 في SQLite');
      }
      widget.controller.pdffi = newFile;
      await widget.controller.reloadLocalMainDocument();

      isSaving = false;

      if (mounted) {
        setState(() {
          originalPdfBytes = Uint8List.fromList(newPdfBytes);
          pdfBytesForViewer = Uint8List.fromList(newPdfBytes);
          selectedBranchesText = null;
        });
      }

      widget.onStateChanged?.call();

      await widget.controller.refreshSourceInbox();

      if (mounted) {
        pdfViewerController.jumpToPage(pdfViewerController.pageNumber);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
    }
  }

  // Show stroke and color picker dialog
  void showStrokeAndColorDialog() {
    final List<Color> colors = [
      Colors.black,
      AppColor.pdfBurnRed,
      Colors.blue,
      AppColor.pdfBurnGreen,
      Colors.white,
      Colors.yellow,
      Colors.orange,
      Colors.purple,
      Colors.pink,
      Colors.brown,
      Colors.grey,
    ];

    // Temporary values to work with during dialog session
    double tempStrokeWidth = drawingStrokeWidth;
    Color tempColor = drawingColor;

    showDialog(
      context: context,
      barrierColor: Colors.black54,
      builder: (BuildContext context) {
        final style = DocumentActionDialogStyle.of(context);
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return DefaultTabController(
              length: 2,
              child: AlertDialog(
                backgroundColor: style.surface,
                title: Text('اختيار حجم القلم واللون',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: style.primaryText)),
                content: SizedBox(
                  height: 400,
                  width: 400,
                  child: Column(
                    children: [
                      // Tool selection row (normal drawing / eraser)

                      TabBar(
                        tabs: const [
                          Tab(
                            icon: Icon(Icons.line_weight),
                            text: 'حجم القلم',
                          ),
                          Tab(
                            icon: Icon(Icons.color_lens),
                            text: 'اللون',
                          ),
                        ],
                        labelColor: Colors.blue.shade900,
                        unselectedLabelColor: Colors.grey,
                        indicatorColor: Colors.blue.shade900,
                        splashFactory: NoSplash.splashFactory,
                      ),
                      Expanded(
                        child: TabBarView(
                          children: [
                            // Stroke width tab
                            Padding(
                              padding: const EdgeInsets.all(8.0),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                      'حجم القلم: ${tempStrokeWidth.toStringAsFixed(1)}',
                                      style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 20),
                                  Slider(
                                    value: tempStrokeWidth,
                                    min: 0.5,
                                    max: 10,
                                    divisions: 19,
                                    activeColor: Colors.blue.shade900,
                                    inactiveColor: Colors.blue.shade100,
                                    label: tempStrokeWidth.toStringAsFixed(1),
                                    onChanged: (value) {
                                      setDialogState(() {
                                        tempStrokeWidth = value;
                                      });
                                    },
                                  ),
                                  // Stroke preview
                                  Container(
                                    height: 100,
                                    decoration: BoxDecoration(
                                      border: Border.all(
                                          color: Colors.grey.shade300),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Center(
                                      child: Container(
                                        width: 200,
                                        height: tempStrokeWidth,
                                        color: tempColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            // Color tab
                            Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Column(
                                children: [
                                  const Text('اختر اللون:'),
                                  const SizedBox(height: 20),
                                  Expanded(
                                    child: GridView.builder(
                                      gridDelegate:
                                          const SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: 5,
                                        crossAxisSpacing: 10,
                                        mainAxisSpacing: 10,
                                      ),
                                      itemCount: colors.length,
                                      itemBuilder: (context, index) {
                                        return GestureDetector(
                                          onTap: () {
                                            setDialogState(() {
                                              tempColor = colors[index];
                                            });
                                          },
                                          child: Container(
                                            decoration: BoxDecoration(
                                              color: colors[index],
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color:
                                                    tempColor == colors[index]
                                                        ? Colors.white
                                                        : Colors.transparent,
                                                width: 2,
                                              ),
                                              boxShadow: tempColor ==
                                                      colors[index]
                                                  ? [
                                                      BoxShadow(
                                                          color: Colors.black
                                                              .withOpacity(0.3),
                                                          blurRadius: 4)
                                                    ]
                                                  : null,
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
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          ElevatedButton(
                            onPressed: () {
                              setState(() {
                                drawingStrokeWidth = tempStrokeWidth;
                                drawingColor = tempColor;
                                currentLineStrokeWidth = tempStrokeWidth;
                                currentLineColor = tempColor;
                              });
                              _savePenSettings();
                              Navigator.pop(context);
                            },
                            style: ButtonStyle(
                              shape: WidgetStateProperty.all(
                                RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: const BorderSide(
                                    color: Colors.grey,
                                    width: 1,
                                  ),
                                ),
                              ),
                              backgroundColor: WidgetStateProperty.all(
                                  AppColor.primaryColor),
                            ),
                            child: const Text('تأكيد',
                                style: TextStyle(color: Colors.white)),
                          ),
                          TextButton(
                              onPressed: () {
                                Navigator.pop(context);
                              },
                              child: const Text('إلغاء')),
                        ],
                      )
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  // Optimized save method using single batch operation to eliminate PDF flickering
  Future<bool> handleSave({
    bool showSuccessMessage = true,
    bool isSendToManager = false,
  }) async {
    if (!mounted) {
      print('Widget not mounted, skipping handleSave');
      return false;
    }

    await widget.controller.getManagerLevel();
    if (!mounted) return false;

    finalizeCurrentStroke();

    List<String> savedItems = [];

    try {
      // Check what needs to be saved
      final hasDrawings = signatureLines.isNotEmpty || hasPendingDrawings();
      final hasSignature = signatureImage != null || hasPendingSignature();
      final hasText = selectedBranchesText != null || _hasPendingText();
      final hasTasherat = selectedTasheratText != null ||
          _hasPendingTasherat() ||
          hasChosenTasherat;
      final hasVoiceNote = hasVisibleVoiceNote;

      print('[OFFLINE-SAVE-BURN] ════ handleSave ════');
      print(
          '[OFFLINE-SAVE-BURN] mode=${_saveDiagMode()} docId=${_currentSaveDocId()}');
      print(
          '[OFFLINE-SAVE-BURN] hasDrawings=$hasDrawings hasSignature=$hasSignature hasText=$hasText hasTasherat=$hasTasherat hasVoiceNote=$hasVoiceNote');
      print(
          '[OFFLINE-SAVE-BURN] selectedBranchesText=${selectedBranchesText == null ? "null" : "len=${selectedBranchesText!.length}"}');
      print(
          '[OFFLINE-SAVE-BURN] originalPdfBytes=${originalPdfBytes?.length ?? 0} bytes');

      if (hasDrawings ||
          hasSignature ||
          hasText ||
          hasTasherat ||
          hasVoiceNote) {
        // Load all pending items first
        if (hasDrawings && signatureLines.isEmpty) {
          await _loadTemporaryDrawings();
        }
        if (hasSignature && signatureImage == null) {
          await _loadTemporarySignature();
        }
        if (hasText && selectedBranchesText == null) {
          print('[OFFLINE-SAVE-BURN] تحميل نص التوزيعات من المؤقت...');
          await _loadTemporaryText();
          print(
              '[OFFLINE-SAVE-BURN] بعد التحميل: selectedBranchesText=${selectedBranchesText == null ? "null" : "len=${selectedBranchesText!.length}"}');
        }
        if (hasTasherat && selectedTasheratText == null) {
          await _loadTemporaryTasherat();
        }

        // Save everything in ONE operation
        final burned = await _saveAllChangesAtOnce(
          saveDrawings: hasDrawings,
          saveSignature: hasSignature,
          saveText: hasText,
          saveTasherat: hasTasherat,
          saveVoiceNote: hasVoiceNote,
          isSendToManager: isSendToManager,
        );
        if (!burned) {
          print(
              '[OFFLINE-SAVE-BURN] ⏭ الحرق لم يتم — لن يُرفع للسيرفر ولن يُحذف الأرشيف');
          if (mounted) {
            showStatusSnackbar(
              'تعذّر الحفظ',
              'لم يُحرق التعديل على الملف. لم يُرفع للسيرفر.',
              isSuccess: false,
            );
          }
          return false;
        }

        // Track what was saved
        if (hasDrawings) savedItems.add('الرسم');
        if (hasSignature) savedItems.add('التوقيع');
        if (hasText) savedItems.add('التوزيعات');
        if (hasTasherat) savedItems.add('التأشيرات');
        if (hasVoiceNote) savedItems.add('التأشيرة الصوتية');

        if (hasDrawings) {
          await _persistBoolHandwrite();
        }

        // Clear all temporary data
        clearTemporaryDrawings();
        _clearTemporarySignature();
        _clearTemporaryText();
        _clearTemporaryTasherat();
      } else {
        print(
            '[OFFLINE-SAVE-BURN] ⚠ لا يوجد شيء للحفظ (لا رسم/توقيع/توزيعات/تأشيرات)');
      }

      // Show success message (يُتخطى من زر الشريط الأيمن — يُعرض بعد التنقّل)
      if (mounted && savedItems.isNotEmpty && showSuccessMessage) {
        _showDynamicSuccessMessage(savedItems);
      }
      if (widget.controller.documents.isEmpty) {
        return false;
      }
      final docId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;

      final nowInUtcPlus2 = DateTime.now().add(const Duration(hours: 2));
      await _db.updateData(
          "UPDATE ${widget.controller.documentsTable} SET is_changed = 1, is_distributed = 1, server_synced_at = NULL, last_modified = '${nowInUtcPlus2.toString()}'  WHERE document_id = '$docId'");

      var exportDate = DateTime.now().toLocal().add(const Duration(hours: 3));
      final deputyFlagSql = isSendToManager ? ", from_deputy_flag = '1'" : "";
      await _db.updateData('''
      UPDATE ${widget.controller.documentsTable} SET is_changed = 1, server_synced_at = NULL, last_modified = '$exportDate'$deputyFlagSql 
      WHERE document_id = '$docId'
    ''');

      if (isSendToManager) {
        widget.controller
            .enqueueSendToManagerAfterSave(syncContext: 'إرسال للمدير');
      } else {
        widget.controller.enqueueSyncAfterSave(syncContext: 'حفظ وتوزيع');
      }
      if (widget.controller.isReopenedForEdit) {
        await widget.controller.finalizeReopenedEdit(docId);
      }

      if (widget.controller.documents.isNotEmpty &&
          widget.controller.currentDocumentIndex.value <
              widget.controller.documents.length) {
        final currentDoc = widget
            .controller.documents[widget.controller.currentDocumentIndex.value];
        final updatedDoc = DocumentModel(
          id: currentDoc.id,
          documentId: currentDoc.documentId,
          documentNumber: currentDoc.documentNumber,
          documentTitle: currentDoc.documentTitle,
          documentSubject: currentDoc.documentSubject,
          documentDate: currentDoc.documentDate,
          documentTime: currentDoc.documentTime,
          fromDep: currentDoc.fromDep,
          toDep: currentDoc.toDep,
          fromDistDep: currentDoc.fromDistDep,
          security: currentDoc.security,
          priority: currentDoc.priority,
          managerNotes: currentDoc.managerNotes,
          deputyNotes: currentDoc.deputyNotes,
          managerFlag: currentDoc.managerFlag,
          deputyFlag: currentDoc.deputyFlag,
          fromManager: currentDoc.fromManager,
          fromDeputy: isSendToManager ? '1' : currentDoc.fromDeputy,
          subject: currentDoc.subject,
          isChanged: 1,
          exportedDate: currentDoc.exportedDate,
          importedDate: currentDoc.importedDate,
          lastModified: exportDate.toString(),
          isDistributed: currentDoc.isDistributed,
          isConfirmed: currentDoc.isConfirmed,
          docInNo: currentDoc.docInNo,
          followUpFlag: followUpEnabled ? 1 : 0,
          followUpDate: followUpEnabled ? followUpDate : null,
        );
        if (mounted) {
          setState(() {
            widget.controller
                    .documents[widget.controller.currentDocumentIndex.value] =
                updatedDoc;
          });
        }
      }

      widget.onStateChanged?.call();
      return true;
    } catch (error, st) {
      print('[OFFLINE-SAVE-BURN] ❌ Error during batch save: $error');
      print('[OFFLINE-SAVE-BURN] stack: $st');
      print('Error during batch save: $error');
      if (mounted) {
        showStatusSnackbar(
          'خطأ في الحفظ',
          'تعذّر حفظ التعديلات على الملف. لم يُحذف الأرشيف.',
          isSuccess: false,
        );
      }
      return false;
    }
  }

  // New method to save all changes in one operation to eliminate PDF flickering.
  // يرجع false لو فيه رسم/توقيع/توزيع مطلوب حرقه والـ PDF مش جاهز، أو فيه حفظ شغال.
  Future<bool> _saveAllChangesAtOnce({
    bool saveDrawings = true,
    bool saveSignature = true,
    bool saveText = true,
    bool saveTasherat = true,
    bool saveVoiceNote = true,
    bool isSendToManager = false,
  }) async {
    if (isSaving) return false;

    // تأكيد مستوى المدير قبل اختيار ألوان التوزيعات/التأشيرات
    await widget.controller.getManagerLevel();

    finalizeCurrentStroke();

    setState(() {
      isSaving = true;
    });

    // Add progress tracking
    int totalSteps = 0;
    int currentStep = 0;

    // Count total operations based on what needs to be saved
    if (saveDrawings && signatureLines.isNotEmpty) totalSteps++;
    if (saveSignature && signatureImage != null) totalSteps++;
    if (saveText &&
        selectedBranchesText != null &&
        selectedBranchesText!.isNotEmpty) {
      totalSteps++;
    }
    if (saveTasherat &&
        selectedTasheratText != null &&
        selectedTasheratText!.isNotEmpty) {
      totalSteps++;
    }
    if (saveVoiceNote &&
        selectedVoiceNoteText != null &&
        selectedVoiceNoteText!.isNotEmpty) {
      totalSteps++;
    }

    PdfPageBurnFrame? currentPageBurn;
    try {
      print('[OFFLINE-SAVE-BURN] ──── _saveAllChangesAtOnce ────');
      print(
          '[OFFLINE-SAVE-BURN] flags: drawings=$saveDrawings signature=$saveSignature text=$saveText tasherat=$saveTasherat voice=$saveVoiceNote');
      print(
          '[OFFLINE-SAVE-BURN] runtime: lines=${signatureLines.length} sigImg=${signatureImage != null} textLen=${selectedBranchesText?.length ?? 0} tashLen=${selectedTasheratText?.length ?? 0} voiceLen=${selectedVoiceNoteText?.length ?? 0}');
      print(
          '[OFFLINE-SAVE-BURN] mode=${_saveDiagMode()} docId=${_currentSaveDocId()} pdfBytes=${originalPdfBytes?.length ?? 0}');

      if (originalPdfBytes == null || originalPdfBytes!.isEmpty) {
        print(
            '[OFFLINE-SAVE-BURN] ❌ originalPdfBytes فارغ — لن يتحرق شيء على الملف');
        _logBurnDiag('========== START ==========');
        _logBurnDiag('originalPdfBytes EMPTY — burn skipped');
        _logBurnDiag('========== END ==========');
        final needsDistributionBurn =
            saveText && (selectedBranchesText?.isNotEmpty ?? false)
                ? await _shouldBurnDistributionsOnPdf()
                : false;
        final needsPdfBurn = (saveDrawings && signatureLines.isNotEmpty) ||
            (saveSignature && signatureImage != null) ||
            (saveTasherat && (selectedTasheratText?.isNotEmpty ?? false)) ||
            (saveVoiceNote && (selectedVoiceNoteText?.isNotEmpty ?? false)) ||
            needsDistributionBurn;
        if (needsPdfBurn) {
          throw StateError('originalPdfBytes empty — burn skipped');
        }
      } else {
        _debugLogPdfStructure(originalPdfBytes!);
      }

      // Start with original PDF
      final pdfDoc = pdf.PdfDocument(inputBytes: originalPdfBytes);
      final totalPages = pdfDoc.pages.count;
      var currentPageNumber = pdfViewerController.pageNumber;

      // Ensure page number is valid
      if (currentPageNumber < 1 || currentPageNumber > totalPages) {
        currentPageNumber = 1;
      }

      final page = pdfDoc.pages[currentPageNumber - 1];
      if (originalPdfBytes != null && originalPdfBytes!.isNotEmpty) {
        _logBurnPageContext(
          page: page,
          pageNumber: currentPageNumber,
          totalPages: totalPages,
        );
        for (var i = 0; i < totalPages && i < 8; i++) {
          final p = pdfDoc.pages[i];
          _logBurnDiag(
            'pageList ${i + 1} size=${p.size.width.toStringAsFixed(2)}x${p.size.height.toStringAsFixed(2)} rotation=${p.rotation}',
          );
        }
        _logBurnDiag(
          'willDraw signature=${saveSignature && signatureImage != null} '
          'distribution=${saveText && (selectedBranchesText?.isNotEmpty ?? false)} '
          'tashera=${saveTasherat && (selectedTasheratText?.isNotEmpty ?? false)} '
          'pen=${saveDrawings && signatureLines.isNotEmpty}',
        );
      }

      // Allow UI to update
      await Future.delayed(const Duration(milliseconds: 10));

      // Add drawings — كل خط على الصفحة اللي اتْرسم عليها
      if (saveDrawings && signatureLines.isNotEmpty) {
        final linesByPage = <int, List<DrawnLineWared>>{};
        for (final line in signatureLines) {
          final pageNo = line.pageNumber.clamp(1, totalPages);
          linesByPage.putIfAbsent(pageNo, () => []).add(line);
        }

        var lineIndex = 0;
        for (final entry in linesByPage.entries) {
          final drawPage = pdfDoc.pages[entry.key - 1];
          await PdfPageBurnFrame.run(drawPage,
              (drawGraphics, drawPageSize) async {
            for (final line in entry.value) {
              if (line.points.length < 2) continue;

              final pen = pdf.PdfPen(
                pdf.PdfColor(line.color.red, line.color.green, line.color.blue),
                width: line.strokeWidth,
              );

              final pdfPoints = await Future.wait(
                line.points.map((point) =>
                    _convertAbsoluteToPdfCoordinates(point, drawPageSize)),
              );

              StrokeRendering.drawSmoothStrokeOnPdf(
                  drawGraphics, pdfPoints, pen);

              if (lineIndex % 5 == 0) {
                await Future.delayed(const Duration(milliseconds: 1));
              }
              lineIndex++;
            }
          });
        }
        final nowInUtcPlus2 = DateTime.now().add(const Duration(hours: 2));
        await _db.updateData(
            "UPDATE ${widget.controller.documentsTable} SET is_changed = 1, last_modified = '${nowInUtcPlus2.toString()}'  WHERE document_id = '${widget.controller.documents[widget.controller.currentDocumentIndex.value].documentId}'");

        // Update progress
        currentStep++;
        print('Save progress: $currentStep/$totalSteps - Drawings completed');
      }

      final annotationBurn = PdfPageBurnFrame.begin(page);
      currentPageBurn = annotationBurn;
      final graphics = annotationBurn.graphics;
      final pdfPageSize = annotationBurn.visualSize;

      // Add signature
      if (saveSignature && signatureImage != null) {
        await _drawSignatureOnPdfPage(graphics, pdfPageSize);
        final nowInUtcPlus2 = DateTime.now().add(const Duration(hours: 2));
        await _db.updateData(
            "UPDATE ${widget.controller.documentsTable} SET is_changed = 1, last_modified = '${nowInUtcPlus2.toString()}'  WHERE document_id = '${widget.controller.documents[widget.controller.currentDocumentIndex.value].documentId}'");
        // Update progress
        currentStep++;
        print('Save progress: $currentStep/$totalSteps - Signature completed');
      }

      // Add text annotations (distributions)
      if (saveText &&
          selectedBranchesText != null &&
          selectedBranchesText!.isNotEmpty) {
        final burnDistributions = await _shouldBurnDistributionsOnPdf();
        print(
            '[OFFLINE-SAVE-BURN] قسم التوزيعات: burn=$burnDistributions textPreview="${selectedBranchesText!.length > 80 ? selectedBranchesText!.substring(0, 80) : selectedBranchesText}"');

        if (burnDistributions) {
          final text = selectedBranchesText!;
          final fontSize = _distributionOverlayFontSize * textScale;

          // Check if text is from original document (manager or deputy)
          final isFromOriginalDoc = widget.controller.selectedBranches.any(
              (branch) =>
                  (branch.isFromManager == "1" ||
                      branch.isFromManager == "1.0") ||
                  (branch.isFromDeputy == "1" || branch.isFromDeputy == "1.0"));

          // Use the same measurement logic as the original save methods
          final burnColor = _pdfBurnColor();
          _refreshPdfPageGeometry();
          final raster = await _rasterizeDistributionOverlay(
            text: text,
            isFromOriginalDoc: isFromOriginalDoc,
            burnColor: burnColor,
            fontSize: fontSize,
          );

          // Convert text position to absolute coordinates (same as original)
          final scrollOffset =
              scrollController.hasClients ? scrollController.offset : 0.0;
          final absoluteTextPosition = Offset(
            textPosition.dx,
            textPosition.dy + scrollOffset,
          );

          final pdfPosition = await _convertAbsoluteToPdfCoordinates(
            absoluteTextPosition,
            pdfPageSize,
          );

          if (raster != null) {
            final pdfSize = _screenBoxToPdfSize(raster.screenSize, pdfPageSize);
            _logBurnPlacement(
              label: 'distribution',
              screen: absoluteTextPosition,
              pdfPos: pdfPosition,
              pdfSize: pdfSize,
              visualPage: pdfPageSize,
            );
            print(
                '[OFFLINE-SAVE-BURN] رسم توزيعات → page=$currentPageNumber pos=$pdfPosition size=${pdfSize.width}x${pdfSize.height}');
            graphics.drawImage(
              pdf.PdfBitmap(raster.bytes),
              Rect.fromLTWH(
                pdfPosition.dx,
                pdfPosition.dy,
                pdfSize.width,
                pdfSize.height,
              ),
            );
            print('[OFFLINE-SAVE-BURN] ✅ تم رسم التوزيعات على صفحة الـ PDF');
          } else {
            _logBurnDiag('PLACE distribution SKIP raster=null');
          }
        } else {
          print(
              '[OFFLINE-SAVE-BURN] ⏭ تخطي تحريق التوزيعات (الفلاج=false) — حفظ SQLite فقط');
          _logBurnDiag('PLACE distribution SKIP burnFlag=false');
        }

        await widget.controller.saveDistribution(
          markFromDeputy: isSendToManager,
        );
        var result = await _db.updateData(
            "UPDATE ${widget.controller.documentsTable} SET is_distributed = 1 WHERE document_id = '${widget.controller.documents[widget.controller.currentDocumentIndex.value].documentId}'");
        print('result: $result');
        // Update progress
        currentStep++;
        print('Save progress: $currentStep/$totalSteps - Text completed');
      } else if (saveText) {
        print(
            '[OFFLINE-SAVE-BURN] ⚠ saveText=true لكن النص فارغ/null — لن يتحرق شيء');
      }

      // Add tasherat text
      if (saveTasherat &&
          selectedTasheratText != null &&
          selectedTasheratText!.isNotEmpty) {
        await _burnTasheratOnPage(graphics, pdfPageSize);
        final nowInUtcPlus2 = DateTime.now().add(const Duration(hours: 2));
        await _db.updateData(
            "UPDATE ${widget.controller.documentsTable} SET is_changed = 1, last_modified = '${nowInUtcPlus2.toString()}'  WHERE document_id = '${widget.controller.documents[widget.controller.currentDocumentIndex.value].documentId}'");
        currentStep++;
        print('Save progress: $currentStep/$totalSteps - Tasherat completed');
      }

      if (saveVoiceNote &&
          selectedVoiceNoteText != null &&
          selectedVoiceNoteText!.isNotEmpty) {
        await _burnVoiceNoteOnPage(graphics, pdfPageSize);
        currentStep++;
        print('Save progress: $currentStep/$totalSteps - Voice note completed');
      }

      final composedNotes = composeOutgoingTasheratNotes(
        hasPenDrawing:
            saveDrawings && (signatureLines.isNotEmpty || hasPendingDrawings()),
      );
      if (composedNotes != null && composedNotes.isNotEmpty) {
        final nowInUtcPlus2 = DateTime.now().add(const Duration(hours: 2));
        await _db.updateData(
            "UPDATE ${widget.controller.documentsTable} SET is_changed = 1, last_modified = '${nowInUtcPlus2.toString()}'  WHERE document_id = '${widget.controller.documents[widget.controller.currentDocumentIndex.value].documentId}'");
        await widget.controller.saveTasherat(
          composedNotes,
          followUp: followUpEnabled,
          followUpDate: followUpDate,
          showSnackbar: false,
        );
      } else {
        await widget.controller.saveFollowUp(
          followUp: followUpEnabled,
          followUpDate: followUpDate,
        );
      }

      // Add manager notes
      if (selectedManagerNotesText != null &&
          selectedManagerNotesText!.isNotEmpty &&
          widget
                  .controller
                  .documents[widget.controller.currentDocumentIndex.value]
                  .isChanged ==
              0) {
        print('Saving manager notes : $selectedManagerNotesText');
        final text = selectedManagerNotesText!;
        const fontSize = fixedTextFontSize;

        // Use the same measurement logic as the original save methods
        final measured = _measureTextSizeForManagerNotes(text, fontSize);
        final pdfDrawWidth = measured.width;
        final pdfDrawHeight = measured.height;
        const pixelRatio = 3.0;
        int imagePixelWidth = (pdfDrawWidth * pixelRatio).round();
        int imagePixelHeight = (pdfDrawHeight * pixelRatio).round();

        // Convert manager notes position to absolute coordinates (same as original)
        final scrollOffset =
            scrollController.hasClients ? scrollController.offset : 0.0;
        final absoluteManagerNotesPosition = Offset(
          managerNotesPosition.dx,
          managerNotesPosition.dy + scrollOffset,
        );

        final pdfPosition = await _convertAbsoluteToPdfCoordinates(
          absoluteManagerNotesPosition,
          pdfPageSize,
        );

        // Create text image using the same logic as original save methods
        final formattedSpan =
            _parseFormattedTextSpanForManagerNotes(text, fontSize * pixelRatio);
        final textPainter = TextPainter(
          text: formattedSpan,
          textAlign: TextAlign.right,
          textDirection: TextDirection.rtl,
        );
        textPainter.layout();
        imagePixelHeight = textPainter.height.round();

        // Allow UI to update before heavy image processing
        await Future.delayed(const Duration(milliseconds: 5));

        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        final paint = Paint()..color = Colors.transparent;
        canvas.drawRect(
          Rect.fromLTWH(
              0, 0, imagePixelWidth.toDouble(), imagePixelHeight.toDouble()),
          paint,
        );
        textPainter.paint(canvas, Offset.zero);

        final picture = recorder.endRecording();

        // Allow UI to update before heavy image conversion
        await Future.delayed(const Duration(milliseconds: 5));

        final image = await picture.toImage(imagePixelWidth, imagePixelHeight);
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        final pngBytes = byteData!.buffer.asUint8List();

        final pdfImage = pdf.PdfBitmap(pngBytes);
        graphics.drawImage(
          pdfImage,
          Rect.fromLTWH(
            pdfPosition.dx +
                pdfDrawWidth * 0.5, // Keep the same offset as original
            pdfPosition.dy,
            pdfDrawWidth,
            pdfDrawHeight,
          ),
        );
        print(
            'Save progress: $currentStep/$totalSteps - Manager notes completed');
      }

      // Add deputy notes (for manager viewing deputy's notes)
      if (selectedDeputyNotesText != null &&
          selectedDeputyNotesText!.isNotEmpty &&
          widget
                  .controller
                  .documents[widget.controller.currentDocumentIndex.value]
                  .isChanged ==
              0) {
        print('Saving deputy notes : $selectedDeputyNotesText');
        final text = selectedDeputyNotesText!;
        const fontSize = fixedTextFontSize;

        // Use the same measurement logic as manager notes
        final measured = _measureTextSizeForManagerNotes(text, fontSize);
        final pdfDrawWidth = measured.width;
        final pdfDrawHeight = measured.height;
        const pixelRatio = 3.0;
        int imagePixelWidth = (pdfDrawWidth * pixelRatio).round();
        int imagePixelHeight = (pdfDrawHeight * pixelRatio).round();

        // Convert deputy notes position to absolute coordinates
        final scrollOffset =
            scrollController.hasClients ? scrollController.offset : 0.0;
        final absoluteDeputyNotesPos = Offset(
          deputyNotesPosition.dx,
          deputyNotesPosition.dy + scrollOffset,
        );

        final pdfPosition = await _convertAbsoluteToPdfCoordinates(
          absoluteDeputyNotesPos,
          pdfPageSize,
        );

        // Create text image with GREEN color for deputy notes
        final textSpan = TextSpan(
          text: text,
          style: const TextStyle(
            fontSize: fontSize * pixelRatio,
            color: _pdfBurnGreen, // Deputy notes are always green
            fontFamily: "Arial",
            height: _annotationLineHeight,
            fontWeight: AppColor.pdfAnnotationFontWeight,
          ),
        );
        final textPainter = TextPainter(
          text: textSpan,
          textAlign: TextAlign.right,
          textDirection: TextDirection.rtl,
        );
        textPainter.layout();
        imagePixelHeight = textPainter.height.round();

        final recorder = ui.PictureRecorder();
        final canvas = Canvas(recorder);
        final paint = Paint()..color = Colors.transparent;
        canvas.drawRect(
          Rect.fromLTWH(
              0, 0, imagePixelWidth.toDouble(), imagePixelHeight.toDouble()),
          paint,
        );
        textPainter.paint(canvas, Offset.zero);

        final picture = recorder.endRecording();
        await Future.delayed(const Duration(milliseconds: 5));

        final image = await picture.toImage(imagePixelWidth, imagePixelHeight);
        final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
        final pngBytes = byteData!.buffer.asUint8List();

        final pdfImage = pdf.PdfBitmap(pngBytes);
        graphics.drawImage(
          pdfImage,
          Rect.fromLTWH(
            pdfPosition.dx + pdfDrawWidth * 0.5,
            pdfPosition.dy,
            pdfDrawWidth,
            pdfDrawHeight,
          ),
        );
        print(
            'Save progress: $currentStep/$totalSteps - Deputy notes completed');
      }

      annotationBurn.end();

      // Generate final PDF bytes
      print('Save progress: Generating final PDF...');
      final newPdfBytes = pdfDoc.saveSync();
      final beforeLen = originalPdfBytes?.length ?? 0;
      _logBurnDiag(
        'saveSync before=$beforeLen after=${newPdfBytes.length} delta=${newPdfBytes.length - beforeLen}',
      );

      // Allow UI to update before file operations
      await Future.delayed(const Duration(milliseconds: 10));

      // Save to file
      print('Save progress: Saving to file...');
      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      final updatedDocsDir = await _resolveWaredEditedPdfDirectory(documentId);
      print(
          '[OFFLINE-SAVE-BURN] save dir=${updatedDocsDir.path} docId=$documentId');
      if (!await updatedDocsDir.exists()) {
        await updatedDocsDir.create(recursive: true);
      }
      final updatedFileName = '${documentId}_edited.pdf';
      final updatedFilePath = path.join(updatedDocsDir.path, updatedFileName);
      final updatedFile = File(updatedFilePath);

      await updatedFile.writeAsBytes(newPdfBytes);
      final writtenExists = await updatedFile.exists();
      final writtenSize = writtenExists ? await updatedFile.length() : 0;
      print(
          '[OFFLINE-SAVE-BURN] 💾 كتابة الملف: path=$updatedFilePath exists=$writtenExists size=$writtenSize pdfBytes=${newPdfBytes.length}');
      final dbOk = await _saveToDocumentFiles(
          documentId, updatedFilePath, updatedFileName);
      if (!dbOk) {
        throw Exception(
            'فشل تسجيل file_type=2 في SQLite — العرض قد يرجع للأصل');
      }
      widget.controller.pdffi = updatedFile;
      await widget.controller.reloadLocalMainDocument();
      final mainPath = widget.controller.mainDocument.isNotEmpty
          ? widget.controller.mainDocument.first['file_path']?.toString()
          : null;
      final mainType = widget.controller.mainDocument.isNotEmpty
          ? widget.controller.mainDocument.first['file_type']?.toString()
          : null;
      print(
          '[OFFLINE-SAVE-BURN] بعد reloadLocalMainDocument: type=$mainType path=$mainPath');
      if (saveDrawings) {
        await _persistBoolHandwrite();
      }
      print('[OFFLINE-SAVE-BURN] ════ انتهى _saveAllChangesAtOnce ════');
      _logBurnDiag('========== END ==========');

      // Update PDF bytes ONCE at the end
      if (mounted) {
        setState(() {
          originalPdfBytes = Uint8List.fromList(newPdfBytes);
          pdfBytesForViewer = Uint8List.fromList(newPdfBytes);

          // Only clear annotations that were actually saved
          if (saveDrawings && signatureLines.isNotEmpty) {
            signatureLines.clear();
            currentLine.clear();
            isDrawingMode = false;
          }
          if (saveSignature && signatureImage != null) {
            signatureImage = null;
            isSignatureMode = false;
          }
          if (saveText && selectedBranchesText != null) {
            selectedBranchesText = null;
          }
          if (saveTasherat && selectedTasheratText != null) {
            selectedTasheratText = null;
            isTasheratInlineEditing = false;
            widget.controller.clearTasheratSelectionFor(widget
                .controller
                .documents[widget.controller.currentDocumentIndex.value]
                .documentId);
          }
          if (saveVoiceNote && selectedVoiceNoteText != null) {
            selectedVoiceNoteText = null;
            isVoiceNoteInlineEditing = false;
            isVoiceNoteEditingMode = false;
            isVoiceNoteDragging = false;
            absoluteVoiceNotePosition = null;
          }
          isSaving = false;
        });
        widget.onStateChanged?.call();
      }

      // Refresh inbox controller
      try {
        await widget.controller.refreshSourceInbox();
      } catch (e) {
        print('Could not refresh inbox controller: $e');
      }
      isSaving = false;
      return true;
    } catch (e, st) {
      currentPageBurn?.end();
      print('[OFFLINE-SAVE-BURN] ❌ Error saving all changes: $e');
      print('[OFFLINE-SAVE-BURN] stack: $st');
      _logBurnDiag('FAILED $e');
      _logBurnDiag('========== END ==========');
      print("Error saving all changes: $e");
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
      rethrow;
    }
  }

  // Old individual save methods removed - now using batch save approach

  // Save PDF with tasherat text
  Future<void> savePdfWithTasherat() async {
    if (selectedTasheratText == null || isSaving) {
      return;
    }
    if (originalPdfBytes == null) {
      return;
    }

    if (mounted) {
      setState(() {
        isSaving = true;
      });
    }

    try {
      // Use the current PDF bytes (which may already contain drawings and signatures)
      // instead of the original PDF bytes
      final currentPdfBytes = originalPdfBytes ?? Uint8List(0);
      print(
          'Tasherat save - using PDF bytes length: ${currentPdfBytes.length}');

      final pdfDoc = pdf.PdfDocument(inputBytes: currentPdfBytes);
      final totalPages = pdfDoc.pages.count;
      var currentPageNumber = pdfViewerController.pageNumber;

      // Ensure page number is valid, default to page 1 if invalid
      if (currentPageNumber < 1 || currentPageNumber > totalPages) {
        currentPageNumber = 1;
      }

      final page = pdfDoc.pages[currentPageNumber - 1];
      await PdfPageBurnFrame.run(page, (graphics, pdfPageSize) {
        return _burnTasheratOnPage(graphics, pdfPageSize);
      });

      // Save PDF with error handling
      Uint8List newPdfBytes;
      try {
        final pdfBytes = pdfDoc.saveSync();
        if (pdfBytes.isEmpty) {
          throw Exception('Generated PDF is empty');
        }
        newPdfBytes = Uint8List.fromList(pdfBytes);
      } catch (e) {
        throw Exception('Failed to save PDF: $e');
      }

      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      final saveDir = await _resolveWaredEditedPdfDirectory(documentId);
      if (!await saveDir.exists()) {
        await saveDir.create(recursive: true);
      }
      final newFileName = '${documentId}_edited.pdf';
      final newFilePath = path.join(saveDir.path, newFileName);

      final newFile = File(newFilePath);
      await newFile.writeAsBytes(newPdfBytes);
      await widget.controller.saveDistribution();
      final dbOk =
          await _saveToDocumentFiles(documentId, newFilePath, newFileName);
      if (!dbOk) {
        throw Exception('فشل تسجيل file_type=2 في SQLite');
      }
      widget.controller.pdffi = newFile;
      await widget.controller.reloadLocalMainDocument();
      if (widget.controller.isReopenedForEdit) {
        await widget.controller.finalizeReopenedEdit(documentId);
      }

      // Reset isSaving immediately after successful save
      isSaving = false;

      // Update the current view to show the new PDF
      if (mounted) {
        // Save tasherat temporarily before clearing it to keep button green
        saveTasheratTemporarily();

        setState(() {
          originalPdfBytes = Uint8List.fromList(newPdfBytes);
          pdfBytesForViewer = Uint8List.fromList(newPdfBytes);
          selectedTasheratText = null;
        });

        // Notify parent widget about state change
        widget.onStateChanged?.call();
      }

      // Refresh the inbox controller to reflect changes
      try {
        await widget.controller.refreshSourceInbox();
      } catch (e) {
        print('Could not refresh inbox controller: $e');
      }

      if (mounted) {
        pdfViewerController.jumpToPage(pdfViewerController.pageNumber);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          isSaving = false;
        });
      }
    }
  }

  // Show dynamic success message based on what was saved
  void _showDynamicSuccessMessage(List<String> savedItems) {
    if (savedItems.isEmpty) return;

    print('🎉 Showing success snackbar after save: ${savedItems.join(', ')}');
    showStatusSnackbar(
      'تم الحفظ',
      saveSuccessMessage(),
      isSuccess: true,
    );
  }

  Future<void> _persistBoolHandwrite() async {
    final docId = _currentSaveDocId();
    if (docId.isEmpty || docId.startsWith('(')) return;
    final escaped = docId.replaceAll("'", "''");
    try {
      await _db.updateData(
        "UPDATE ${widget.controller.documentsTable} SET bool_handwrite = 1 WHERE document_id = '$escaped'",
      );
      print('[boolhandwrite] persisted = 1 for $docId');
    } catch (e) {
      print('[boolhandwrite] persist failed: $e');
    }
  }

  /// يبني نص قرار القائد / رأي النائب قبل الإرسال:
  /// - تأشيرة من القائمة → نصها (حتى لو في كتابة بالقلم)
  /// - قلم فقط بدون تأشيرة جاهزة → كلمة «تأشيرة»
  /// - تأشيرة صوتية تُدمج عند الحاجة
  String? composeOutgoingTasheratNotes({bool hasPenDrawing = false}) {
    var dialog = selectedTasheratText?.trim() ?? '';
    if (dialog.isEmpty) {
      final docs = widget.controller.documents;
      final idx = widget.controller.currentDocumentIndex.value;
      if (idx >= 0 && idx < docs.length) {
        dialog = widget.controller
                .chosenTasheratNotesFor(docs[idx].documentId)
                ?.trim() ??
            '';
      }
    }
    final voice = selectedVoiceNoteText?.trim() ?? '';

    if (dialog.isNotEmpty) {
      if (voice.isNotEmpty) return '$dialog , $voice';
      return dialog;
    }

    if (hasPenDrawing) {
      if (voice.isNotEmpty) return 'تأشيرة , $voice';
      return 'تأشيرة';
    }

    if (voice.isNotEmpty) return voice;
    return null;
  }

  Future<void> _burnTasheratOnPage(
    pdf.PdfGraphics graphics,
    Size pdfPageSize,
  ) async {
    final text = selectedTasheratText;
    if (text == null || text.isEmpty) return;

    _refreshPdfPageGeometry();
    final scale = tasheratScale <= 0 ? 1.0 : tasheratScale;
    final raster = await VoiceNotePdf.renderBoxPng(
      text,
      scale: scale,
      color: _pdfBurnColor(),
    );
    if (raster == null) {
      _logBurnDiag('PLACE tashera SKIP raster=null');
      return;
    }

    final scrollOffset =
        scrollController.hasClients ? scrollController.offset : 0.0;
    // زي التوزيعات: زاوية الصندوق نفسها، من غير contentOrigin
    final absolutePos = Offset(
      tasheratPosition.dx,
      tasheratPosition.dy + scrollOffset,
    );
    final pdfPosition =
        await _convertAbsoluteToPdfCoordinates(absolutePos, pdfPageSize);
    final pdfSize = _screenBoxToPdfSize(raster.screenSize, pdfPageSize);
    _logBurnPlacement(
      label: 'tashera',
      screen: absolutePos,
      pdfPos: pdfPosition,
      pdfSize: pdfSize,
      visualPage: pdfPageSize,
    );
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
      color: _pdfBurnColor(),
    );
    if (raster == null) return;

    final scrollOffset =
        scrollController.hasClients ? scrollController.offset : 0.0;
    final absolutePos = Offset(
      voiceNotePosition.dx,
      voiceNotePosition.dy + scrollOffset,
    );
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

  Future<void> showVoiceNoteDialog() async {
    if (widget.controller.isReadOnly || widget.controller.isRegularOfficer)
      return;
    final text = await VoiceNoteRecordDialog.show(context);
    if (!mounted || text == null || text.trim().isEmpty) return;
    placeVoiceNote(text);
  }

  void _remeasureTasheratBox() {
    if (selectedTasheratText == null || selectedTasheratText!.isEmpty) return;
    final scale = tasheratScale <= 0 ? 1.0 : tasheratScale;
    final box = VoiceNotePdf.boxSize(selectedTasheratText!, scale);
    tasheratWidth = box.width;
    tasheratHeight = box.height;
  }

  void _beginTasheratInlineEdit() {
    if (selectedTasheratText == null) return;
    setState(() {
      isTasheratEditingMode = true;
      isTasheratInlineEditing = true;
      _tasheratEditController.text = selectedTasheratText!;
    });
  }

  void _commitTasheratInlineEdit() {
    if (!isTasheratInlineEditing) return;
    final text = _tasheratEditController.text.trim();
    setState(() {
      if (text.isNotEmpty) {
        selectedTasheratText = text;
        _remeasureTasheratBox();
        tasheratPosition = _clampTasheratToPdfBounds(tasheratPosition);
        final scrollOffset =
            scrollController.hasClients ? scrollController.offset : 0.0;
        absoluteTasheratPosition = Offset(
          tasheratPosition.dx,
          tasheratPosition.dy + scrollOffset,
        );
      }
      isTasheratInlineEditing = false;
      isTasheratEditingMode = true;
    });
    FocusScope.of(context).unfocus();
    widget.onStateChanged?.call();
  }

  // Show Tasherat dialog
  Future<void> showTasheratDialog() async {
    if (widget.controller.isRegularOfficer) return;
    await widget.controller.getManagerLevel();
    if (!mounted) return;
    final currentDoc = widget
        .controller.documents[widget.controller.currentDocumentIndex.value];
    showDialog(
      context: context,
      barrierColor: Colors.black54,
      useSafeArea: true,
      builder: (context) => TasheratDialog(
        controller: widget.controller,
        currentDocument: currentDoc,
        currentTasheratText: selectedTasheratText ??
            widget.controller.chosenTasheratNotesFor(currentDoc.documentId),
      ),
    ).then((value) async {
      if (value != null) {
        String? text;
        if (value is Map) {
          text = value['text']?.toString();
          followUpEnabled = value['followUp'] == true;
          followUpDate = value['followUpDate']?.toString();
          if (!followUpEnabled) followUpDate = null;
          widget.controller.persistFollowUpFor(
            currentDoc.documentId,
            enabled: followUpEnabled,
            date: followUpDate,
          );
          await widget.controller.saveFollowUp(
            followUp: followUpEnabled,
            followUpDate: followUpDate,
          );
        } else if (value is String) {
          text = value;
        }

        if (text == null || text.trim().isEmpty) {
          widget.controller.clearChosenTasheratNotesFor(currentDoc.documentId);
          setState(() {
            selectedTasheratText = null;
            isTasheratEditingMode = false;
            isTasheratInlineEditing = false;
            _clearTemporaryTasherat();
          });
          widget.onStateChanged?.call();
          return;
        }

        widget.controller.persistChosenTasheratNotesFor(
          currentDoc.documentId,
          text,
        );

        setState(() {
          _resetPdfZoomToDefault();
          selectedTasheratText = text;
          tasheratScale = 1.0; // No scaling, fixed font size
          isTasheratEditingMode = true; // Set to editing mode (draggable)
          isTasheratInlineEditing = false;
          _remeasureTasheratBox();

          // Only set default position if no tasherat exists yet
          if (absoluteTasheratPosition == null) {
            final pageBounds = _getPdfPageBoundsInViewport();
            final initialX = pageBounds.width > 0
                ? pageBounds.left + (pageBounds.width - tasheratWidth) / 2.0
                : Get.width * 0.3;
            final initialY = pageBounds.height > 0
                ? math.max(0.0, pageBounds.top) + 60.0
                : Get.height * 0.2;
            tasheratPosition =
                _clampTasheratToPdfBounds(Offset(initialX, initialY));

            // Store absolute position for scroll tracking
            final scrollOffset =
                scrollController.hasClients ? scrollController.offset : 0.0;
            absoluteTasheratPosition = Offset(
              tasheratPosition.dx,
              tasheratPosition.dy + scrollOffset,
            );
          } else {
            // Preserve existing position - convert absolute position to viewport position
            final scrollOffset =
                scrollController.hasClients ? scrollController.offset : 0.0;
            tasheratPosition = _clampTasheratToPdfBounds(Offset(
              absoluteTasheratPosition!.dx,
              absoluteTasheratPosition!.dy - scrollOffset,
            ));
            absoluteTasheratPosition = Offset(
              tasheratPosition.dx,
              tasheratPosition.dy + scrollOffset,
            );
          }

          // Don't clear drawing lines when tasherat is selected - keep them visible
          // The drawings will be preserved and can be saved together with tasherat

          // Set tasherat mode as active
        });

        print('Tasherat dialog returned: "$text"');
        print('hasPendingTasherat after dialog: ${hasPendingTasherat()}');

        // Notify parent widget about state change
        widget.onStateChanged?.call();
      } else {
        // Dialog was cancelled - preserve existing tasherat text
        print('Tasherat dialog cancelled, preserving existing text');
        widget.onStateChanged?.call();
      }
    });
  }

  // Fix text position (make it non-draggable)
  void fixTextPosition() {
    print('fixTextPosition called - fixing text position');
    setState(() {
      isTextEditingMode = false; // Make non-draggable
    });

    // Notify parent widget about state change
    widget.onStateChanged?.call();
  }

  // Fix tasherat position (make it non-draggable)
  void fixTasheratPosition() {
    print('fixTasheratPosition called - fixing tasherat position');
    setState(() {
      isTasheratEditingMode = false; // Make non-draggable
    });

    // Notify parent widget about state change
    widget.onStateChanged?.call();
  }

  // Save signature globally for fast signature use across all documents
  void _saveSignatureGlobally(Uint8List signatureBytes) async {
    try {
      final base64String = base64Encode(signatureBytes);
      await myServices.sharedPreferences
          .setString('wared_today_signature', base64String);
      await myServices.sharedPreferences.setBool(
        'wared_today_signature_with_date',
        signatureWithDate,
      );
      if (signatureWithDate && signatureDateStrokeWidth != null) {
        await myServices.sharedPreferences.setDouble(
          'wared_today_signature_date_stroke_width',
          signatureDateStrokeWidth!,
        );
      } else {
        await myServices.sharedPreferences
            .remove('wared_today_signature_date_stroke_width');
      }
      if (signatureWithDate && signatureDateColor != null) {
        await myServices.sharedPreferences.setString(
          'wared_today_signature_date_color',
          signatureDateColor!.value.toString(),
        );
      } else {
        await myServices.sharedPreferences
            .remove('wared_today_signature_date_color');
      }
      logSignatureDate('wared _saveSignatureGlobally', {
        'signatureWithDate': signatureWithDate,
        'strokeWidth': signatureDateStrokeWidth,
        'color': signatureDateColor?.value,
      });
      print('Saved signature globally for fast signature use');
    } catch (e) {
      print('Error saving signature globally: $e');
    }
  }

  void _autoShowManagerNotesText() {
    if (widget.controller.isReadOnly) return;
    // Wait a bit for the PDF to load and then show the text
    Future.delayed(const Duration(milliseconds: 500), () async {
      if (mounted && !widget.controller.isReadOnly) {
        setState(() {
          final managerNotes = widget
              .controller
              .documents[widget.controller.currentDocumentIndex.value]
              .managerNotes;
          selectedManagerNotesText = managerNotes;

          // Only set default position if no text exists yet
          if (absoluteManagerNotesPosition == null) {
            managerNotesPosition = const Offset(100, 100);

            // Store absolute position for scroll tracking
            final scrollOffset =
                scrollController.hasClients ? scrollController.offset : 0.0;
            absoluteManagerNotesPosition = Offset(
              100,
              100 + scrollOffset,
            );
          } else {
            // Preserve existing position - convert absolute position to viewport position
            final scrollOffset =
                scrollController.hasClients ? scrollController.offset : 0.0;
            managerNotesPosition = Offset(
              absoluteManagerNotesPosition!.dx,
              absoluteManagerNotesPosition!.dy - scrollOffset,
            );
          }

          // Calculate dimensions based on the actual text content and fixed font size
          final measured =
              _measureTextSize(selectedManagerNotesText!, fixedTextFontSize);
          managerNotesWidth = measured.width;
          managerNotesHeight = measured.height;
        });
        // Notify parent widget about state change
        widget.onStateChanged?.call();
      }
    });
  }

  void _autoShowDeputyNotesText() {
    if (widget.controller.isReadOnly) return;
    // Wait a bit for the PDF to load and then show the text
    Future.delayed(const Duration(milliseconds: 500), () async {
      if (mounted && !widget.controller.isReadOnly) {
        setState(() {
          final deputyNotes = widget
              .controller
              .documents[widget.controller.currentDocumentIndex.value]
              .deputyNotes;
          selectedDeputyNotesText = deputyNotes;

          // Only set default position if no text exists yet
          if (absoluteDeputyNotesPosition == null) {
            deputyNotesPosition =
                const Offset(100, 150); // Offset from manager notes

            // Store absolute position for scroll tracking
            final scrollOffset =
                scrollController.hasClients ? scrollController.offset : 0.0;
            absoluteDeputyNotesPosition = Offset(
              100,
              150 + scrollOffset,
            );
          } else {
            // Preserve existing position - convert absolute position to viewport position
            final scrollOffset =
                scrollController.hasClients ? scrollController.offset : 0.0;
            deputyNotesPosition = Offset(
              absoluteDeputyNotesPosition!.dx,
              absoluteDeputyNotesPosition!.dy - scrollOffset,
            );
          }

          // Calculate dimensions based on the actual text content and fixed font size
          final measured =
              _measureTextSize(selectedDeputyNotesText!, fixedTextFontSize);
          deputyNotesWidth = measured.width;
          deputyNotesHeight = measured.height;
        });
        // Notify parent widget about state change
        widget.onStateChanged?.call();
      }
    });
  }

  // Auto-show distribution text on page load
  void _autoShowDistributionText() {
    if (widget.controller.isRegularOfficer) return;
    // Wait a bit for the PDF to load and then show the text
    Future.delayed(const Duration(milliseconds: 500), () async {
      if (mounted && selectedBranchesText == null) {
        await widget.controller.loadDocumentDistributions();

        print('═══════════════════════════════════════════════════════');
        print('📊 بدء عرض التوزيعات التلقائية');
        print('═══════════════════════════════════════════════════════');

        var currentDoc = widget
            .controller.documents[widget.controller.currentDocumentIndex.value];
        var managerLevel = widget.controller.managerLevel.value;

        print('📄 معلومات المكاتبة:');
        print('   - Document ID: ${currentDoc.documentId}');
        print('   - Document Number: ${currentDoc.documentNumber}');
        print('   - From Manager: ${currentDoc.fromManager}');
        print('   - From Deputy: ${currentDoc.fromDeputy}');
        print('   - Manager Level: $managerLevel');
        print('---------------------------------------------------');

        List<BranchModel> allSelectedBranches = widget
            .controller.selectedBranches
            .where((branch) => branch.isMainBranch == 1)
            .toList();

        print('📋 إجمالي التوزيعات المحملة: ${allSelectedBranches.length}');
        print('');

        for (var branch in allSelectedBranches) {
          print('🔹 ${branch.branchName}');
          print('   Code: ${branch.branchCode}');
          print('   is_from_manager: ${branch.isFromManager}');
          print('   is_from_deputy: ${branch.isFromDeputy}');
          print(
              '   distributionType: ${branch.distributionType} (${branch.distributionType == 1 ? "أساسي" : "معلومية"})');
          print('   isSelected: ${branch.isSelected}');
          print('');
        }

        List<Map<String, String>> asasySelectedBranches = [];
        List<Map<String, String>> malomyaSelectedBranches = [];

        List<Map<String, String>> newDistributions = []; // التوزيعات الجديدة

        // شيل مجموعة المدير (17744) لو المدير فاتح — النائب يسيبها
        if (managerLevel == "1") {
          allSelectedBranches
              .removeWhere((branch) => branch.branchCode == "17744");
        }

        // شيل مجموعة نائب المدير (17745) لو المدير فاتح
        if (managerLevel == "1") {
          allSelectedBranches
              .removeWhere((branch) => branch.branchCode == "17745");
        }

        // فصل التوزيعات الجديدة بناءً على مستوى المستخدم
        if (managerLevel == "1") {
          // المدير فاتح
          print('🔄 فصل التوزيعات للمدير...');

          // التحقق: هل المكاتبة من المدير أو النائب؟
          bool docFromManager = (currentDoc.fromManager == "1" ||
              currentDoc.fromManager == "1.0");
          bool docFromDeputy =
              (currentDoc.fromDeputy == "1" || currentDoc.fromDeputy == "1.0");

          print(
              '   المكاتبة: من المدير=$docFromManager, من النائب=$docFromDeputy');

          if (docFromDeputy) {
            // مكاتبة من النائب → التوزيعات الأصلية is_from_deputy = 1 (خضراء)
            print('   ✅ مكاتبة من النائب - التوزيعات الأصلية خضراء');
            for (var branch in allSelectedBranches) {
              bool isOriginalFromDeputy =
                  (branch.isFromDeputy == "1" || branch.isFromDeputy == "1.0");
              print(
                  '   ${branch.branchName}: is_from_deputy=${branch.isFromDeputy}, isOriginal=$isOriginalFromDeputy');
              if (!isOriginalFromDeputy) {
                print('      → توزيعة جديدة (حمراء)');
                newDistributions.add({
                  'branch_code': branch.branchCode,
                  'branch_name': branch.branchName,
                  'distribution_type': branch.distributionType.toString(),
                });
              } else {
                print('      → توزيعة أصلية (خضراء)');
              }
            }
            allSelectedBranches.removeWhere((branch) =>
                branch.isFromDeputy != "1" && branch.isFromDeputy != "1.0");
          } else if (docFromManager) {
            // مكاتبة من المدير نفسه → ما نفصلش، كلهم حمر عادي
            print(
                '   ℹ️ مكاتبة من المدير - كل التوزيعات تُعرض بالأحمر بدون فصل');
            for (var branch in allSelectedBranches) {
              print(
                  '   ${branch.branchName}: سيتم عرضها بالأحمر (توزيعة مدير)');
            }
            // لا نفعل شيء - نترك allSelectedBranches كما هي
          }

          print('   قبل الترتيب النهائي: ${allSelectedBranches.length}');
          print('   التوزيعات الجديدة: ${newDistributions.length}');
        } else if (managerLevel == "2") {
          // النائب فاتح
          print('🔄 فصل التوزيعات للنائب...');

          // التحقق: هل المكاتبة من المدير أو النائب؟
          bool docFromManager = (currentDoc.fromManager == "1" ||
              currentDoc.fromManager == "1.0");
          bool docFromDeputy =
              (currentDoc.fromDeputy == "1" || currentDoc.fromDeputy == "1.0");

          print(
              '   المكاتبة: من المدير=$docFromManager, من النائب=$docFromDeputy');

          if (docFromManager) {
            // مكاتبة من المدير → التوزيعات الأصلية is_from_manager = 1 (حمراء)
            print('   ✅ مكاتبة من المدير - التوزيعات الأصلية حمراء');
            for (var branch in allSelectedBranches) {
              bool isOriginalFromManager = (branch.isFromManager == "1" ||
                  branch.isFromManager == "1.0");
              print(
                  '   ${branch.branchName}: is_from_manager=${branch.isFromManager}, isOriginal=$isOriginalFromManager');
              if (!isOriginalFromManager) {
                print('      → توزيعة جديدة (خضراء)');
                newDistributions.add({
                  'branch_code': branch.branchCode,
                  'branch_name': branch.branchName,
                  'distribution_type': branch.distributionType.toString(),
                });
              } else {
                print('      → توزيعة أصلية (حمراء)');
              }
            }
            allSelectedBranches.removeWhere((branch) =>
                branch.isFromManager != "1" && branch.isFromManager != "1.0");
          } else if (docFromDeputy) {
            // مكاتبة من النائب نفسه → ما نفصلش، كلهم خضر عادي
            print(
                '   ℹ️ مكاتبة من النائب - كل التوزيعات تُعرض بالأخضر بدون فصل');
            for (var branch in allSelectedBranches) {
              print(
                  '   ${branch.branchName}: سيتم عرضها بالأخضر (توزيعة نائب)');
            }
            // لا نفعل شيء - نترك allSelectedBranches كما هي
          }

          print('   قبل الترتيب النهائي: ${allSelectedBranches.length}');
          print('   التوزيعات الجديدة: ${newDistributions.length}');
        }

        // شيل 17745 من التوزيعات الجديدة لو المدير فاتح
        if (managerLevel == "1") {
          newDistributions
              .removeWhere((branch) => branch['branch_code'] == "17745");
        }

        print('');
        print('📊 النتيجة النهائية:');
        print(
            '   ✓ التوزيعات الأصلية (في القائمة الرئيسية): ${allSelectedBranches.length}');
        print('   ➕ التوزيعات الجديدة (تظهر بـ •): ${newDistributions.length}');
        print('═══════════════════════════════════════════════════════');

        print('');
        print('🔄 فرز التوزيعات حسب النوع (أساسي/معلومية):');
        for (var branch in allSelectedBranches) {
          //اساسي
          if (branch.distributionType == 1 &&
              !(managerLevel == "1" && branch.branchCode == "17744") &&
              !(managerLevel == "1" && branch.branchCode == "17745")) {
            print('   ✅ ${branch.branchName} → أساسي (distributionType=1)');
            asasySelectedBranches.add({
              'branch_code': branch.branchCode,
              'branch_name': branch.branchName,
            });
          }

          if (branch.distributionType == 0 &&
              !(managerLevel == "1" && branch.branchCode == "17744") &&
              !(managerLevel == "1" && branch.branchCode == "17745")) {
            print('   ℹ️ ${branch.branchName} → معلومية (distributionType=0)');
            malomyaSelectedBranches.add({
              'branch_code': branch.branchCode,
              'branch_name': branch.branchName,
            });
          }
        }

        print('');
        print('📊 إجمالي الفرز:');
        print('   - أساسي: ${asasySelectedBranches.length}');
        print('   - معلومية: ${malomyaSelectedBranches.length}');
        print('');

        asasySelectedBranches
            .sort((a, b) => a['branch_code']!.compareTo(b['branch_code']!));

        malomyaSelectedBranches
            .sort((a, b) => a['branch_code']!.compareTo(b['branch_code']!));

        final briefingBranches = _extractManagerBriefing(
            asasySelectedBranches, malomyaSelectedBranches);
        final briefingNew = _dedupeManagerBriefing(
          _briefingNewNotAlreadyIn(
            newDistributions.where(_isManagerBriefingBranch).toList(),
            briefingBranches,
          ),
        );
        newDistributions.removeWhere(_isManagerBriefingBranch);

        // Add fromManagerBranches with red color styling

        print("allSelectedBranches: ${allSelectedBranches.length}");

        // Build the result string
        List<String> resultParts = [];

        print('');
        print('🎨 بناء النص النهائي للعرض على المكاتبة:');
        print('═══════════════════════════════════════════════════════');

        if (allSelectedBranches.isNotEmpty) {
          // عرض حسب MAIN_FLAG فقط — بدون تحويل أول معلومية لأساسي
          if (asasySelectedBranches.isNotEmpty) {
            print(
                '✅ التوزيع الأساسي: ${asasySelectedBranches.first['branch_name']}');
            resultParts.add(_asasyHeader);
            resultParts.add(asasySelectedBranches.first['branch_name']!);
          } else {
            print('ℹ️ لا يوجد توزيعات أساسية من MAIN_FLAG');
          }

          List<Map<String, String>> malomyaToShow =
              List.from(malomyaSelectedBranches);

          if (asasySelectedBranches.length > 1) {
            print('');
            print(
                'ℹ️ يوجد ${asasySelectedBranches.length} توزيعات أساسية → الباقي سيظهر تحت معلومية');
            malomyaToShow.addAll(asasySelectedBranches.sublist(1));
            malomyaToShow
                .sort((a, b) => a['branch_code']!.compareTo(b['branch_code']!));
          } else if (malomyaSelectedBranches.isNotEmpty &&
              asasySelectedBranches.isNotEmpty) {
            print('');
            print('ℹ️ يوجد أساسي واحد → كل المعلومية ستظهر تحت معلومية');
          }

          if (malomyaToShow.isNotEmpty || newDistributions.isNotEmpty) {
            print('');
            print('📋 قسم المعلومية:');
            resultParts.add(_malomyaHeader);

            if (malomyaToShow.isNotEmpty) {
              print('   ✓ توزيعات معلومية أصلية: ${malomyaToShow.length}');
              for (var branch in malomyaToShow) {
                print('      - ${branch['branch_name']}');
              }
              resultParts.add(malomyaToShow
                  .map((branch) => branch['branch_name'])
                  .join('\n'));
            }

            if (newDistributions.isNotEmpty) {
              print('   ➕ توزيعات جديدة: ${newDistributions.length}');
              for (var branch in newDistributions) {
                print('      • ${branch['branch_name']}');
              }
              resultParts.add(newDistributions
                  .map((branch) => '• ${branch['branch_name']}')
                  .join('\n'));
            }
          }

          _appendManagerBriefingLines(resultParts, briefingBranches);
          _appendManagerBriefingLines(resultParts, briefingNew, bullets: true);

          if (widget.controller.selectedOfficers.any((o) =>
                  o.isComm == 1 &&
                  widget.controller.managerLevel.value != "2") &&
              !_resultHasManagerBriefingText(resultParts)) {
            resultParts.add('**إحاطة السيد المدير**');
          }
        } else if (newDistributions.isNotEmpty) {
          // إذا لم تكن هناك توزيعات أصلية، نعرض التوزيعات الجديدة بدون علامة •
          // فرز التوزيعات الجديدة بناءً على distribution_type (MAIN_FLAG)
          List<Map<String, String>> newAsasy = [];
          List<Map<String, String>> newMalomya = [];

          for (var branch in newDistributions) {
            int distType =
                int.tryParse(branch['distribution_type'] ?? '0') ?? 0;
            if (distType == 1) {
              newAsasy.add(branch);
            } else {
              newMalomya.add(branch);
            }
          }

          print('');
          print('🔄 فرز التوزيعات الجديدة على المكاتبة:');
          print('   - أساسي: ${newAsasy.length}');
          for (var b in newAsasy) {
            print(
                '      ✅ ${b['branch_name']} (type=${b['distribution_type']})');
          }
          print('   - معلومية: ${newMalomya.length}');
          for (var b in newMalomya) {
            print(
                '      ℹ️ ${b['branch_name']} (type=${b['distribution_type']})');
          }
          print('');

          if (newAsasy.isNotEmpty) {
            resultParts.add(_asasyHeader);
            resultParts.add(newAsasy.first['branch_name']!);
          }

          final malomyaOut = <Map<String, String>>[
            ...newMalomya,
            if (newAsasy.length > 1) ...newAsasy.skip(1),
          ];

          if (malomyaOut.isNotEmpty) {
            resultParts.add(_malomyaHeader);
            resultParts.add(
                malomyaOut.map((branch) => branch['branch_name']!).join('\n'));
          }

          _appendManagerBriefingLines(resultParts, briefingNew, bullets: true);

          if (widget.controller.selectedOfficers.any((o) =>
                  o.isComm == 1 &&
                  widget.controller.managerLevel.value != "2") &&
              !_resultHasManagerBriefingText(resultParts)) {
            resultParts.add('**إحاطة السيد المدير**');
          }
        } else {
          _appendManagerBriefingLines(resultParts, briefingBranches);
          _appendManagerBriefingLines(resultParts, briefingNew, bullets: true);
          if (widget.controller.selectedOfficers.any((o) =>
                  o.isComm == 1 &&
                  widget.controller.managerLevel.value != "2") &&
              !_resultHasManagerBriefingText(resultParts)) {
            resultParts.add('**إحاطة السيد المدير**');
          }
        }

        final String result = resultParts.join('\n');

        print('');
        print('✅ النص النهائي الذي سيتم عرضه على المكاتبة:');
        print('═══════════════════════════════════════════════════════');
        print(result);
        print('═══════════════════════════════════════════════════════');

        // Set default distribution text
        if (mounted && result != "" && result.isNotEmpty) {
          setState(() {
            selectedBranchesText = result;

            // Only set default position if no text exists yet
            if (absoluteTextPosition == null) {
              textPosition = const Offset(200, 250);

              // Store absolute position for scroll tracking
              final scrollOffset =
                  scrollController.hasClients ? scrollController.offset : 0.0;
              absoluteTextPosition = Offset(
                500,
                300 + scrollOffset,
              );
            } else {
              // Preserve existing position - convert absolute position to viewport position
              final scrollOffset =
                  scrollController.hasClients ? scrollController.offset : 0.0;
              textPosition = Offset(
                absoluteTextPosition!.dx,
                absoluteTextPosition!.dy - scrollOffset,
              );
            }

            textScale = 1.0; // No scaling, fixed font size
            isTextEditingMode = true; // Set to editing mode (draggable)

            // Calculate dimensions based on the actual text content and fixed font size
            final measured = _measureTextSize(
                selectedBranchesText!, _distributionOverlayFontSize);
            textWidth = measured.width;
            textHeight = measured.height;
          });

          print('Auto-showed distribution text: "$result"');
          print('hasPendingText after auto-show: ${hasPendingText()}');

          // Notify parent widget about state change
          widget.onStateChanged?.call();
        }
      }
    });
  }

  // Fix signature position (make it non-draggable)
  void fixSignaturePosition() {
    print('fixSignaturePosition called - fixing signature position');
    setState(() {
      isSignatureEditingMode = false; // Make non-draggable
    });

    // Notify parent widget about state change
    widget.onStateChanged?.call();
  }

  // Toggle tasherat mode (show/hide tasherat text)
  void toggleTasheratMode() {
    print(
        'toggleTasheratMode called - current selectedTasheratText: ${selectedTasheratText != null}');
    setState(() {
      if (selectedTasheratText != null) {
        // Turning OFF tasherat mode - save temporarily and hide
        print('Turning OFF tasherat mode - saving tasherat temporarily');
        saveTasheratTemporarily();
        selectedTasheratText = null; // Hide from view
        isTasheratEditingMode = false; // Reset editing mode
      } else {
        // Turning ON tasherat mode
        print('Turning ON tasherat mode');
      }
    });

    // Notify parent widget about state change
    widget.onStateChanged?.call();
  }

  // Check if tasherat text is pending/active (checks SharedPreferences)
  bool _hasPendingTasherat() {
    if (widget.controller.isReadOnly) return false;
    // Return cached value if available
    if (_cachedHasPendingTasherat != null) {
      return _cachedHasPendingTasherat!;
    }

    try {
      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      final savedTasheratJson =
          myServices.sharedPreferences.getString('temp_tasherat_$documentId');
      final hasPending =
          savedTasheratJson != null && savedTasheratJson.isNotEmpty;

      // Cache the result
      _cachedHasPendingTasherat = hasPending;
      return hasPending;
    } catch (e) {
      print('Error checking pending tasherat: $e');
      _cachedHasPendingTasherat = false;
      return false;
    }
  }

  // Check if tasherat text is pending/active
  bool hasPendingTasherat() {
    final hasCurrentTasherat =
        selectedTasheratText != null && selectedTasheratText!.isNotEmpty;
    final hasTemporaryTasherat = _hasPendingTasherat();
    final result =
        hasCurrentTasherat || hasTemporaryTasherat || hasChosenTasherat;
    print(
        'hasPendingTasherat: current=$hasCurrentTasherat, temporary=$hasTemporaryTasherat, chosen=$hasChosenTasherat, result=$result');
    return result;
  }

  // Temporary storage methods for tasherat text
  void saveTasheratTemporarily() async {
    print('_saveTasheratTemporarily called');
    try {
      if (selectedTasheratText != null) {
        final documentId = widget.controller
            .documents[widget.controller.currentDocumentIndex.value].documentId;

        // Convert tasherat position to absolute coordinates (relative to full page)
        final scrollOffset =
            scrollController.hasClients ? scrollController.offset : 0.0;
        final absolutePos = Offset(
          tasheratPosition.dx,
          tasheratPosition.dy + scrollOffset,
        );

        // Store the absolute position for scroll tracking
        absoluteTasheratPosition = absolutePos;

        final tasheratData = {
          'tasheratContent': selectedTasheratText!,
          'tasheratPosition': {
            'dx': absolutePos.dx,
            'dy': absolutePos.dy,
          },
          'tasheratWidth': tasheratWidth,
          'tasheratHeight': tasheratHeight,
          'tasheratScale': tasheratScale,
        };

        await myServices.sharedPreferences.setString(
          'temp_tasherat_$documentId',
          jsonEncode(tasheratData),
        );

        // Invalidate cache since we now have pending tasherat
        _cachedHasTemporaryTasherat = true;
        _cachedHasPendingTasherat = true;

        print('Tasherat saved temporarily for document $documentId');
      }
    } catch (e) {
      print('Error saving tasherat temporarily: $e');
    }
  }

  Future<void> _loadTemporaryTasherat() async {
    if (widget.controller.isReadOnly) return;
    print('_loadTemporaryTasherat called');
    try {
      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      final savedTasheratJson =
          myServices.sharedPreferences.getString('temp_tasherat_$documentId');

      if (savedTasheratJson != null && savedTasheratJson.isNotEmpty) {
        final tasheratData = jsonDecode(savedTasheratJson);

        // Store the absolute position for scroll tracking
        absoluteTasheratPosition = Offset(
          tasheratData['tasheratPosition']['dx'],
          tasheratData['tasheratPosition']['dy'],
        );

        // Convert absolute coordinates back to viewport-relative coordinates
        final scrollOffset =
            scrollController.hasClients ? scrollController.offset : 0.0;
        final viewportTasheratPosition = Offset(
          tasheratData['tasheratPosition']['dx'],
          tasheratData['tasheratPosition']['dy'] - scrollOffset,
        );

        print(
            'Loaded tasherat data - content: "${tasheratData['tasheratContent']}"');
        print(
            'Loaded tasherat data - content is null: ${tasheratData['tasheratContent'] == null}');
        print(
            'Loaded tasherat data - content is empty: ${tasheratData['tasheratContent']?.isEmpty ?? true}');

        if (mounted) {
          setState(() {
            selectedTasheratText = tasheratData['tasheratContent'];
            tasheratPosition = viewportTasheratPosition;
            tasheratWidth = tasheratData['tasheratWidth']?.toDouble() ?? 120.0;
            tasheratHeight = tasheratData['tasheratHeight']?.toDouble() ?? 60.0;
            tasheratScale = tasheratData['tasheratScale']?.toDouble() ?? 1.0;
            isTasheratEditingMode = true; // Make tasherat draggable when loaded
          });
        }

        // Update cache since we loaded tasherat
        _cachedHasTemporaryTasherat = true;
        _cachedHasPendingTasherat = true;

        print('Tasherat loaded temporarily for document $documentId');
      } else {
        // Update cache since no tasherat was found
        _cachedHasTemporaryTasherat = false;
        _cachedHasPendingTasherat = false;
      }
    } catch (e) {
      print('Error loading temporary tasherat: $e');
    }
  }

  bool _hasTemporaryTasherat() {
    if (widget.controller.isReadOnly) return false;
    // Return cached value if available
    if (_cachedHasTemporaryTasherat != null) {
      return _cachedHasTemporaryTasherat!;
    }

    try {
      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      final savedTasheratJson =
          myServices.sharedPreferences.getString('temp_tasherat_$documentId');
      final hasPending =
          savedTasheratJson != null && savedTasheratJson.isNotEmpty;

      // Cache the result
      _cachedHasTemporaryTasherat = hasPending;
      return hasPending;
    } catch (e) {
      print('Error checking pending tasherat: $e');
      _cachedHasTemporaryTasherat = false;
      return false;
    }
  }

  void _clearTemporaryTasherat() {
    _cachedHasTemporaryTasherat = false;
    _cachedHasPendingTasherat = false;
    try {
      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      myServices.sharedPreferences.remove('temp_tasherat_$documentId');
      print('Cleared temporary tasherat for document $documentId');
    } catch (e) {
      print('Error clearing temporary tasherat: $e');
    }
  }

  // Public methods for clearing temporary data
  void clearTemporaryTasherat() {
    _clearTemporaryTasherat();
  }

  void clearPlacedTasherat() {
    selectedTasheratText = null;
    isTasheratInlineEditing = false;
    isTasheratEditingMode = false;
    isTasheratDragging = false;
    absoluteTasheratPosition = null;
    _clearTemporaryTasherat();
    if (mounted) setState(() {});
    widget.onStateChanged?.call();
  }

  void clearPlacedText() {
    selectedBranchesText = null;
    isTextEditingMode = false;
    isTextDragging = false;
    absoluteTextPosition = null;
    _clearTemporaryText();
    if (mounted) setState(() {});
    widget.onStateChanged?.call();
  }

  void clearPlacedSignature() {
    signatureImage = null;
    isSignatureMode = false;
    isSignatureEditingMode = false;
    isDragging = false;
    _clearTemporarySignature();
    clearSignatureImageCaches();
    _cachedHasPendingSignature = false;
    if (mounted) setState(() {});
    widget.onStateChanged?.call();
  }

  void clearTemporaryText() {
    _clearTemporaryText();
  }

  void clearTemporarySignature() {
    _clearTemporarySignature();
  }

  // Force refresh pending signature cache
  void refreshPendingSignatureCache() {
    _cachedHasPendingSignature = null;
  }

  // Verify that the final PDF contains all saved items

  Future<Uint8List?> handleSaveSignature() async {
    return _exportDrawnSignatureBytes(
      canvasWidth: Get.width * 0.81,
      canvasHeight: Get.height * 0.55,
      penStroke: _controller.penStrokeWidth,
    );
  }

  // Function to handle clear action
  void _handleClear() {
    _controller.clear();
  }

  @override
  void dispose() {
    scrollController.removeListener(_updateSignaturePositionOnScroll);
    scrollController.removeListener(_syncDrawingScrollOffset);
    scrollController.removeListener(_onScrollRepaintPageOverlay);
    scrollController.dispose();
    _currentLineNotifier.dispose();
    _drawingScrollOffsetNotifier.dispose();
    _tasheratEditController.dispose();
    _voiceNoteEditController.dispose();
    _currentInstance = null;
    _controller.dispose();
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
              painter: SignaturePainterWared(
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

  Widget _buildPenSideControls() {
    const penColors = [
      AppColor.pdfBurnGreen,
      AppColor.pdfBurnRed,
      Colors.black,
      Colors.blue,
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

  @override
  Widget build(BuildContext context) {
    if (widget.controller.documents.isEmpty) {
      return const SizedBox.shrink();
    }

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
        clipBehavior: Clip.none,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Expanded(
                child: Stack(
                  key: _pdfAreaKey,
                  clipBehavior: Clip.hardEdge,
                  children: [
                    if (widget.controller.pdffi.path.isNotEmpty)
                      Stack(
                        clipBehavior: Clip.hardEdge,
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
                          IgnorePointer(
                            ignoring: isDrawingMode,
                            child: Stack(
                              clipBehavior: Clip.hardEdge,
                              children: [
                                if (isTasheratInlineEditing ||
                                    isVoiceNoteInlineEditing)
                                  Positioned.fill(
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () {
                                        if (isTasheratInlineEditing) {
                                          _commitTasheratInlineEdit();
                                        }
                                        if (isVoiceNoteInlineEditing) {
                                          _commitVoiceNoteInlineEdit();
                                        }
                                      },
                                    ),
                                  ),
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
                                              isDragging = true;
                                            }
                                          },
                                          onScaleUpdate: (details) {
                                            if (isSignatureEditingMode) {
                                              setState(() {
                                                final pinchScale = details.scale
                                                    .clamp(0.2, 8.0);
                                                signatureWidth =
                                                    _signaturePinchBaseWidth *
                                                        pinchScale;
                                                signatureHeight =
                                                    _signaturePinchBaseHeight *
                                                        pinchScale;
                                                final targetPos = Offset(
                                                  signaturePosition.dx +
                                                      details
                                                          .focalPointDelta.dx,
                                                  signaturePosition.dy +
                                                      details
                                                          .focalPointDelta.dy,
                                                );
                                                signaturePosition =
                                                    _clampBoxToPdfBounds(
                                                  targetPos,
                                                  signatureWidth,
                                                  signatureHeight,
                                                );
                                                final scrollOffset =
                                                    scrollController.hasClients
                                                        ? scrollController
                                                            .offset
                                                        : 0.0;
                                                absoluteSignaturePosition =
                                                    Offset(
                                                  signaturePosition.dx,
                                                  signaturePosition.dy +
                                                      scrollOffset,
                                                );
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
                                              saveSignatureTemporarily();
                                            }
                                          },
                                          child: Container(
                                            decoration: BoxDecoration(
                                              color:
                                                  Colors.white.withOpacity(0.9),
                                              border: Border.all(
                                                color: isDragging
                                                    ? Colors.red
                                                        .withOpacity(0.5)
                                                    : isSignatureEditingMode
                                                        ? Colors.blue
                                                            .withOpacity(0.5)
                                                        : Colors.grey
                                                            .withOpacity(0.5),
                                                width: 1,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Padding(
                                              padding: const EdgeInsets.all(8),
                                              child: Column(
                                                mainAxisSize: MainAxisSize.min,
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.center,
                                                children: [
                                                  _buildCachedSignatureImage(
                                                    imageBytes: signatureImage!,
                                                    width: signatureWidth,
                                                    height: signatureHeight,
                                                    fit: BoxFit.contain,
                                                  ),
                                                  if (signatureWithDate)
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                              top: 4),
                                                      child:
                                                          buildSignatureDateLabel(
                                                        strokeWidth:
                                                            resolveSignatureDateStrokeWidth(
                                                          signatureDateStrokeWidth,
                                                        ),
                                                        color:
                                                            signatureDateColor,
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
                                if (!widget.controller.isReadOnly &&
                                    selectedManagerNotesText != null &&
                                    widget
                                            .controller
                                            .documents[widget.controller
                                                .currentDocumentIndex.value]
                                            .isChanged ==
                                        0)
                                  TextAnnotationOverlay(
                                    text: selectedManagerNotesText!,
                                    position: managerNotesPosition,
                                    scale: 1,
                                    width: managerNotesWidth,
                                    height: managerNotesHeight,
                                    isDragging: true,
                                    managerLevel:
                                        widget.controller.managerLevel.value ==
                                                "1"
                                            ? "2"
                                            : "1",
                                    onScaleStart: (details) {
                                      setState(() {
                                        tasheratBaseScale = tasheratScale;
                                      });
                                    },
                                    onScaleUpdate: (details) {
                                      setState(() {
                                        final targetPos = Offset(
                                          managerNotesPosition.dx +
                                              details.focalPointDelta.dx,
                                          managerNotesPosition.dy +
                                              details.focalPointDelta.dy,
                                        );
                                        managerNotesPosition =
                                            _clampBoxToPdfBounds(
                                          targetPos,
                                          managerNotesWidth,
                                          managerNotesHeight,
                                        );

                                        // Update absolute position for scroll tracking
                                        final scrollOffset =
                                            scrollController.hasClients
                                                ? scrollController.offset
                                                : 0.0;
                                        absoluteManagerNotesPosition = Offset(
                                          managerNotesPosition.dx,
                                          managerNotesPosition.dy +
                                              scrollOffset,
                                        );
                                      });
                                    },
                                    onScaleEnd: (details) {},
                                  ),
                                // Deputy notes overlay (for manager to see deputy's notes)
                                if (!widget.controller.isReadOnly &&
                                    selectedDeputyNotesText != null &&
                                    widget
                                            .controller
                                            .documents[widget.controller
                                                .currentDocumentIndex.value]
                                            .isChanged ==
                                        0)
                                  TextAnnotationOverlay(
                                    text: selectedDeputyNotesText!,
                                    position: deputyNotesPosition,
                                    scale: 1,
                                    width: deputyNotesWidth,
                                    height: deputyNotesHeight,
                                    isDragging: true,
                                    managerLevel:
                                        "2", // Show as from deputy (green color)
                                    isFromManager: false,
                                    onScaleStart: (details) {
                                      setState(() {
                                        tasheratBaseScale = tasheratScale;
                                      });
                                    },
                                    onScaleUpdate: (details) {
                                      setState(() {
                                        final targetPos = Offset(
                                          deputyNotesPosition.dx +
                                              details.focalPointDelta.dx,
                                          deputyNotesPosition.dy +
                                              details.focalPointDelta.dy,
                                        );
                                        deputyNotesPosition =
                                            _clampBoxToPdfBounds(
                                          targetPos,
                                          deputyNotesWidth,
                                          deputyNotesHeight,
                                        );

                                        // Update absolute position for scroll tracking
                                        final scrollOffset =
                                            scrollController.hasClients
                                                ? scrollController.offset
                                                : 0.0;
                                        absoluteDeputyNotesPosition = Offset(
                                          deputyNotesPosition.dx,
                                          deputyNotesPosition.dy + scrollOffset,
                                        );
                                      });
                                    },
                                    onScaleEnd: (details) {},
                                  ),
                                // Text overlay
                                if (!widget.controller.isReadOnly &&
                                    !widget.controller.isRegularOfficer &&
                                    selectedBranchesText != null)
                                  TextAnnotationOverlay(
                                    text: selectedBranchesText!,
                                    position: textPosition,
                                    scale: textScale,
                                    width: _distributionOverlayBoxSize().width,
                                    height:
                                        _distributionOverlayBoxSize().height,
                                    isDragging: isTextDragging,
                                    fontSize: _distributionOverlayFontSize,
                                    isFromOriginalDoc: widget
                                        .controller.selectedBranches
                                        .any((branch) =>
                                            (branch.isFromManager == "1" ||
                                                branch.isFromManager ==
                                                    "1.0") ||
                                            (branch.isFromDeputy == "1" ||
                                                branch.isFromDeputy == "1.0")),
                                    documentFromManager: widget
                                        .controller
                                        .documents[widget.controller
                                            .currentDocumentIndex.value]
                                        .fromManager,
                                    documentFromDeputy: widget
                                        .controller
                                        .documents[widget.controller
                                            .currentDocumentIndex.value]
                                        .fromDeputy,
                                    managerLevel:
                                        widget.controller.managerLevel.value,
                                    onScaleStart: (details) {
                                      if (isTextEditingMode) {
                                        setState(() {
                                          textBaseScale = textScale;
                                          isTextDragging = true;
                                        });
                                      }
                                    },
                                    onScaleUpdate: (details) {
                                      if (isTextEditingMode) {
                                        setState(() {
                                          if (details.pointerCount >= 2) {
                                            textScale =
                                                (textBaseScale * details.scale)
                                                    .clamp(0.5, 3.0);
                                            textWidth =
                                                getScaledTextWidth(textScale);
                                            textHeight =
                                                getScaledTextHeight(textScale);
                                          }
                                          final targetPos = Offset(
                                            textPosition.dx +
                                                details.focalPointDelta.dx,
                                            textPosition.dy +
                                                details.focalPointDelta.dy,
                                          );
                                          textPosition = _clampBoxToPdfBounds(
                                            targetPos,
                                            _distributionOverlayBoxSize().width,
                                            _distributionOverlayBoxSize()
                                                .height,
                                          );

                                          // Update absolute position for scroll tracking
                                          final scrollOffset =
                                              scrollController.hasClients
                                                  ? scrollController.offset
                                                  : 0.0;
                                          absoluteTextPosition = Offset(
                                            textPosition.dx,
                                            textPosition.dy + scrollOffset,
                                          );
                                        });
                                      }
                                    },
                                    onScaleEnd: (details) {
                                      if (isTextEditingMode) {
                                        setState(() {
                                          isTextDragging = false;
                                        });
                                      }
                                    },
                                  ),

                                // Tasherat overlay
                                if (!widget.controller.isReadOnly &&
                                    selectedTasheratText != null) ...[
                                  // Debug print
                                  Builder(
                                    builder: (context) {
                                      print(
                                          'Rendering tasherat overlay with text: "$selectedTasheratText"');
                                      print(
                                          'Tasherat position: $tasheratPosition');
                                      print('Tasherat scale: $tasheratScale');
                                      return const SizedBox.shrink();
                                    },
                                  ),
                                  TextAnnotationOverlay(
                                    text: selectedTasheratText!,
                                    position: tasheratPosition,
                                    scale: tasheratScale,
                                    width: tasheratWidth,
                                    height: tasheratHeight,
                                    isDragging: isTasheratDragging,
                                    sizeToContent: true,
                                    fontSize: 18.0,
                                    managerLevel:
                                        widget.controller.managerLevel.value,
                                    isInlineEditing: isTasheratInlineEditing,
                                    editController: _tasheratEditController,
                                    onLongPress: _beginTasheratInlineEdit,
                                    onEditingComplete:
                                        _commitTasheratInlineEdit,
                                    onTextChanged: (value) {
                                      setState(() {
                                        selectedTasheratText = value;
                                        _remeasureTasheratBox();
                                        tasheratPosition =
                                            _clampTasheratToPdfBounds(
                                                tasheratPosition);
                                        final scrollOffset =
                                            scrollController.hasClients
                                                ? scrollController.offset
                                                : 0.0;
                                        absoluteTasheratPosition = Offset(
                                          tasheratPosition.dx,
                                          tasheratPosition.dy + scrollOffset,
                                        );
                                      });
                                    },
                                    onScaleStart: (details) {
                                      setState(() {
                                        tasheratBaseScale = tasheratScale;
                                      });
                                    },
                                    onScaleUpdate: (details) {
                                      setState(() {
                                        isTasheratDragging = true;
                                        isTasheratEditingMode = true;
                                        tasheratScale =
                                            (tasheratBaseScale * details.scale)
                                                .clamp(0.5, 3.0);
                                        _remeasureTasheratBox();
                                        final targetPos = Offset(
                                          tasheratPosition.dx +
                                              details.focalPointDelta.dx,
                                          tasheratPosition.dy +
                                              details.focalPointDelta.dy,
                                        );
                                        tasheratPosition =
                                            _clampTasheratToPdfBounds(
                                                targetPos);

                                        // Update absolute position for scroll tracking
                                        final scrollOffset =
                                            scrollController.hasClients
                                                ? scrollController.offset
                                                : 0.0;
                                        absoluteTasheratPosition = Offset(
                                          tasheratPosition.dx,
                                          tasheratPosition.dy + scrollOffset,
                                        );
                                      });
                                    },
                                    onScaleEnd: (details) {
                                      setState(() {
                                        isTasheratDragging = false;
                                      });
                                    },
                                  ),
                                ],

                                if (!widget.controller.isReadOnly &&
                                    selectedVoiceNoteText != null)
                                  TextAnnotationOverlay(
                                    text: selectedVoiceNoteText!,
                                    position: voiceNotePosition,
                                    scale: voiceNoteScale,
                                    width: voiceNoteWidth,
                                    height: voiceNoteHeight,
                                    isDragging: isVoiceNoteDragging,
                                    sizeToContent: true,
                                    fontSize: 18.0,
                                    managerLevel:
                                        widget.controller.managerLevel.value,
                                    isInlineEditing: isVoiceNoteInlineEditing,
                                    editController: _voiceNoteEditController,
                                    onLongPress: _beginVoiceNoteInlineEdit,
                                    onEditingComplete:
                                        _commitVoiceNoteInlineEdit,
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
                                        final targetPos = Offset(
                                          voiceNotePosition.dx +
                                              details.focalPointDelta.dx,
                                          voiceNotePosition.dy +
                                              details.focalPointDelta.dy,
                                        );
                                        voiceNotePosition =
                                            _clampBoxToPdfBounds(
                                          targetPos,
                                          voiceNoteWidth,
                                          voiceNoteHeight,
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

                                // Always show temporary overlays if they exist
                                _buildTemporaryOverlay(),
                              ],
                            ),
                          ),
                          if (signatureLines.isNotEmpty || isDrawingMode)
                            _buildStrokeOverlay(),
                          if (isDrawingMode) _buildPenDrawingOverlay(),
                          if (isDrawingMode) _buildOutsidePaperScrollZones(),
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
          if (isPdfLoaded) _buildPdfPageControls(),

          // Page navigator + manual zoom (top-right of panel)
          // if (isPdfLoaded)
          //   Positioned(
          //     bottom: 10,
          //     right: 10,
          //     child: _buildPdfPageNavigatorPanel(
          //       zoomAlign: CrossAxisAlignment.end,
          //     ),
          //   ),
          // Loading overlay
        ],
      ),
    );
  }

  // Build temporary overlay - only show if no current signature is active
  Widget _buildTemporaryOverlay() {
    if (widget.controller.isReadOnly) {
      return const SizedBox.shrink();
    }

    return Stack(
      children: [
        // Only show temporary signature if it exists AND no current signature is active
        if (_hasPendingSignature() && signatureImage == null)
          FutureBuilder<Map<String, dynamic>?>(
            future: _getTemporarySignatureData(),
            builder: (context, snapshot) {
              if (snapshot.hasData && snapshot.data != null) {
                final data = snapshot.data!;
                // Check if image data is valid
                if (data['image'] == null) {
                  print(
                      'Error: image data is null in temporary signature overlay');
                  return const SizedBox.shrink();
                }
                return Positioned(
                  left: data['position']['dx'],
                  top: data['position']['dy'],
                  child: GestureDetector(
                    onPanStart: (details) {
                      // Start dragging signature
                      setState(() {
                        isDragging = true;
                      });
                    },
                    onPanUpdate: (details) {
                      // Update signature position (viewport coordinates)
                      setState(() {
                        final targetPos = Offset(
                          signaturePosition.dx + details.delta.dx,
                          signaturePosition.dy + details.delta.dy,
                        );
                        signaturePosition = _clampBoxToPdfBounds(
                          targetPos,
                          (data['width'] as num?)?.toDouble() ?? signatureWidth,
                          (data['height'] as num?)?.toDouble() ??
                              signatureHeight,
                        );

                        // Update absolute position for scroll tracking
                        final scrollOffset = scrollController.hasClients
                            ? scrollController.offset
                            : 0.0;
                        absoluteSignaturePosition = Offset(
                          signaturePosition.dx,
                          signaturePosition.dy + scrollOffset,
                        );
                      });

                      // Don't save during dragging - only save on pan end
                      // This prevents excessive saving and potential scroll offset issues
                    },
                    onPanEnd: (details) {
                      // End dragging signature
                      setState(() {
                        isDragging = false;
                      });

                      // Save the final position as absolute coordinates
                      saveSignatureTemporarily();
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.9),
                        border: Border.all(
                          color: isDragging
                              ? Colors.blue.withOpacity(0.5)
                              : _pdfBurnGreen.withOpacity(0.5),
                          width: 1,
                        ),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: _buildCachedTemporarySignatureImage(
                          imageBytes: data['image'],
                          width: data['width'],
                          height: data['height'],
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                  ),
                );
              }
              return const SizedBox.shrink();
            },
          ),
        // Only show temporary text if it exists AND no current text is active
        if (_hasPendingText() && selectedBranchesText == null)
          FutureBuilder<Map<String, dynamic>?>(
            future: _getTemporaryTextData(),
            builder: (context, snapshot) {
              if (snapshot.hasData && snapshot.data != null) {
                final data = snapshot.data!;
                // Check if content data is valid
                if (data['content'] == null) {
                  print(
                      'Error: content data is null in temporary text overlay');
                  return const SizedBox.shrink();
                }
                return Positioned(
                  left: data['position']['dx'],
                  top: data['position']['dy'],
                  child: GestureDetector(
                    onPanStart: (details) {
                      // Start dragging text
                      setState(() {
                        isTextDragging = true;
                      });
                    },
                    onPanUpdate: (details) {
                      // Update text position (viewport coordinates)
                      setState(() {
                        final targetPos = Offset(
                          textPosition.dx + details.delta.dx,
                          textPosition.dy + details.delta.dy,
                        );
                        textPosition = _clampBoxToPdfBounds(
                          targetPos,
                          (data['width'] as num?)?.toDouble() ??
                              _distributionOverlayBoxSize().width,
                          (data['height'] as num?)?.toDouble() ??
                              _distributionOverlayBoxSize().height,
                        );

                        // Update absolute position for scroll tracking
                        final scrollOffset = scrollController.hasClients
                            ? scrollController.offset
                            : 0.0;
                        absoluteTextPosition = Offset(
                          textPosition.dx,
                          textPosition.dy + scrollOffset,
                        );
                      });

                      // Save the updated position as absolute coordinates
                      saveTextTemporarily();
                    },
                    onPanEnd: (details) {
                      // End dragging text
                      setState(() {
                        isTextDragging = false;
                      });
                    },
                    child: Container(
                      constraints: BoxConstraints(
                        minWidth: data['width'],
                        minHeight: data['height'],
                        maxWidth: data['width'],
                        maxHeight: data['height'],
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.9),
                        border: Border.all(
                          color: _pdfBurnGreen.withOpacity(0.5),
                          width: 1,
                        ),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: RichText(
                          text: TextSpan(
                            children: _parseFormattedTextSpanForOverlay(
                                data['content'],
                                18.0), // Use same font size as TextAnnotationOverlay
                          ),
                          textAlign:
                              TextAlign.right, // Right-to-left for Arabic
                          textDirection: TextDirection.rtl,
                        ),
                      ),
                    ),
                  ),
                );
              }
              return const SizedBox.shrink();
            },
          ),
        // Only show temporary tasherat if it exists AND no current tasherat is active
        if (_hasTemporaryTasherat() && selectedTasheratText == null)
          FutureBuilder<Map<String, dynamic>?>(
            future: _getTemporaryTasheratData(),
            builder: (context, snapshot) {
              if (snapshot.hasData && snapshot.data != null) {
                final data = snapshot.data!;
                // Check if content data is valid
                if (data['content'] == null) {
                  print(
                      'Error: content data is null in temporary tasherat overlay');
                  return const SizedBox.shrink();
                }
                return Positioned(
                  left: data['position']['dx'],
                  top: data['position']['dy'],
                  child: GestureDetector(
                    onPanStart: (details) {
                      // Start dragging tasherat
                      setState(() {
                        isTasheratDragging = true;
                      });
                    },
                    onPanUpdate: (details) {
                      // Update tasherat position (viewport coordinates)
                      setState(() {
                        final targetPos = Offset(
                          tasheratPosition.dx + details.delta.dx,
                          tasheratPosition.dy + details.delta.dy,
                        );
                        tasheratPosition = _clampTasheratToPdfBounds(
                          targetPos,
                          customWidth: (data['width'] as num?)?.toDouble(),
                          customHeight: (data['height'] as num?)?.toDouble(),
                        );

                        // Update absolute position for scroll tracking
                        final scrollOffset = scrollController.hasClients
                            ? scrollController.offset
                            : 0.0;
                        absoluteTasheratPosition = Offset(
                          tasheratPosition.dx,
                          tasheratPosition.dy + scrollOffset,
                        );
                      });

                      // Save the updated position as absolute coordinates
                      saveTasheratTemporarily();
                    },
                    onPanEnd: (details) {
                      // End dragging tasherat
                      setState(() {
                        isTasheratDragging = false;
                      });
                    },
                    child: Container(
                      constraints: BoxConstraints(
                        minWidth: data['width'],
                        minHeight: data['height'],
                        maxWidth: data['width'],
                        maxHeight: data['height'],
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.9),
                        border: Border.all(
                          color: _pdfBurnGreen.withOpacity(0.5),
                          width: 1,
                        ),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: RichText(
                          text: TextSpan(
                            children: _parseFormattedTextSpanForOverlay(
                                data['content'],
                                18.0), // Use same font size as TextAnnotationOverlay
                          ),
                          textAlign:
                              TextAlign.right, // Right-to-left for Arabic
                          textDirection: TextDirection.rtl,
                        ),
                      ),
                    ),
                  ),
                );
              }
              return const SizedBox.shrink();
            },
          ),
      ],
    );
  }

  // Helper methods to get temporary data
  Future<Map<String, dynamic>?> _getTemporarySignatureData() async {
    try {
      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      final savedSignatureJson =
          myServices.sharedPreferences.getString('temp_signature_$documentId');

      if (savedSignatureJson != null && savedSignatureJson.isNotEmpty) {
        final signatureData = jsonDecode(savedSignatureJson);

        // Store the absolute position for scroll tracking
        absoluteSignaturePosition = Offset(
          signatureData['signaturePosition']['dx'],
          signatureData['signaturePosition']['dy'],
        );

        // Convert absolute coordinates back to viewport-relative coordinates for overlay
        final scrollOffset =
            scrollController.hasClients ? scrollController.offset : 0.0;
        final viewportSignaturePosition = Offset(
          signatureData['signaturePosition']['dx'],
          signatureData['signaturePosition']['dy'] - scrollOffset,
        );

        final signatureImageBytes = signatureData['signatureImage'] != null
            ? base64Decode(signatureData['signatureImage'])
            : null;

        if (signatureImageBytes == null) {
          print('Error: signatureImage is null in saved data');
          return null;
        }

        return {
          'image': signatureImageBytes,
          'position': {
            'dx': viewportSignaturePosition.dx,
            'dy': viewportSignaturePosition.dy,
          },
          'width': signatureData['signatureWidth'],
          'height': signatureData['signatureHeight'],
        };
      }
    } catch (e) {
      print('Error getting temporary signature data: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> _getTemporaryTextData() async {
    try {
      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      final savedTextJson =
          myServices.sharedPreferences.getString('temp_text_$documentId');

      if (savedTextJson != null && savedTextJson.isNotEmpty) {
        final textData = jsonDecode(savedTextJson);

        // Convert absolute coordinates back to viewport-relative coordinates for overlay
        final scrollOffset =
            scrollController.hasClients ? scrollController.offset : 0.0;
        final viewportTextPosition = Offset(
          textData['textPosition']['dx'],
          textData['textPosition']['dy'] - scrollOffset,
        );

        final textContent = textData['textContent'];
        if (textContent == null) {
          print('Error: textContent is null in saved data');
          return null;
        }

        return {
          'content': textContent,
          'position': {
            'dx': viewportTextPosition.dx,
            'dy': viewportTextPosition.dy,
          },
          'width': textData['textWidth'],
          'height': textData['textHeight'],
        };
      }
    } catch (e) {
      print('Error getting temporary text data: $e');
    }
    return null;
  }

  Future<Map<String, dynamic>?> _getTemporaryTasheratData() async {
    try {
      final documentId = widget.controller
          .documents[widget.controller.currentDocumentIndex.value].documentId;
      final savedTasheratJson =
          myServices.sharedPreferences.getString('temp_tasherat_$documentId');

      if (savedTasheratJson != null && savedTasheratJson.isNotEmpty) {
        final tasheratData = jsonDecode(savedTasheratJson);

        // Convert absolute coordinates back to viewport-relative coordinates for overlay
        final scrollOffset =
            scrollController.hasClients ? scrollController.offset : 0.0;
        final viewportTasheratPosition = Offset(
          tasheratData['tasheratPosition']['dx'],
          tasheratData['tasheratPosition']['dy'] - scrollOffset,
        );

        final tasheratContent = tasheratData['tasheratContent'];
        if (tasheratContent == null) {
          print('Error: tasheratContent is null in saved data');
          return null;
        }

        return {
          'content': tasheratContent,
          'position': {
            'dx': viewportTasheratPosition.dx,
            'dy': viewportTasheratPosition.dy,
          },
          'width': tasheratData['tasheratWidth'],
          'height': tasheratData['tasheratHeight'],
        };
      }
    } catch (e) {
      print('Error getting temporary tasherat data: $e');
    }
    return null;
  }
}

// Custom painter for cached images
class CachedImagePainter extends CustomPainter {
  final ui.Image image;

  CachedImagePainter(this.image);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..isAntiAlias = true;
    final src = Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );

    final imageAspect = image.width / image.height;
    final sizeAspect = size.width / size.height;
    final Rect dest;
    if (imageAspect > sizeAspect) {
      final h = size.width / imageAspect;
      dest = Rect.fromLTWH(0, (size.height - h) / 2, size.width, h);
    } else {
      final w = size.height * imageAspect;
      dest = Rect.fromLTWH((size.width - w) / 2, 0, w, size.height);
    }

    canvas.drawImageRect(image, src, dest, paint);
  }

  @override
  bool shouldRepaint(covariant CachedImagePainter oldDelegate) =>
      !identical(oldDelegate.image, image);
}
