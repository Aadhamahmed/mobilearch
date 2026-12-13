import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:newmsdcarcheive/core/notes/user_note.dart';

enum DrawTool { pen, highlighter, eraser }

class _Snapshot {
  _Snapshot(this.page, this.strokes);
  final int page;
  final List<DrawingStroke> strokes;
}

/// حالة لوحة الكتابة بالقلم: الصفحات، الأداة، الألوان، والتراجع/الإعادة.
class NoteDrawingController extends ChangeNotifier {
  NoteDrawingController(this.drawing, {this.onChanged});

  final NoteDrawing drawing;

  /// يُستدعى بعد أي تعديل فعلي على الرسم (لتتبّع التعديلات غير المحفوظة).
  VoidCallback? onChanged;

  static const List<Color> palette = [
    Color(0xFF111827),
    Color(0xFF2563EB),
    Color(0xFFDC2626),
    Color(0xFF16A34A),
  ];

  /// ألوان الهايلايتر الأساسية (الأول أصفر، وهو الافتراضي).
  static const List<Color> highlighterPalette = [
    Color(0xFFFACC15), // أصفر
    Color(0xFF4ADE80), // أخضر
    Color(0xFFF472B6), // وردي
    Color(0xFF38BDF8), // أزرق سماوي
    Color(0xFFFB923C), // برتقالي
    Color(0xFFA78BFA), // بنفسجي
  ];
  static const List<double> widths = [1.5, 2.5, 4.5, 8, 12];
  static const double highlighterFactor = 3.5;
  static const double eraserRadius = 20;

  int pageIndex = 0;
  DrawTool tool = DrawTool.pen;
  Color _penColor = palette.first;
  Color _highlighterColor = highlighterPalette.first;
  DrawTool _lastDrawTool = DrawTool.pen;
  int widthIndex = 2;
  DrawingStroke? live;

  final List<_Snapshot> _undo = [];
  final List<_Snapshot> _redo = [];
  final List<List<DrawingStroke>> _overlayUndo = [];
  final List<List<DrawingStroke>> _overlayRedo = [];
  bool _erasing = false;
  bool _eraseSnapshotTaken = false;

  /// اللمسة الحالية بترسم فوق النص في الوضع المدمج، مش على صفحة القلم.
  bool _inkLive = false;
  bool get showingInkLive => _inkLive;
  bool get canUndoOverlay => _overlayUndo.isNotEmpty;
  bool get canRedoOverlay => _overlayRedo.isNotEmpty;

  DrawingPage get page => drawing.pages[pageIndex];
  int get pageCount => drawing.pages.length;
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  double get strokeWidth => widths[widthIndex];

  void _changed() {
    notifyListeners();
    onChanged?.call();
  }

  /// لون الأداة الحالية (لكل من القلم والهايلايتر لون مستقل يُتذكَّر).
  Color get color =>
      tool == DrawTool.highlighter ? _highlighterColor : _penColor;

  /// الألوان المعروضة: ألوان الهايلايتر عند اختياره (أو عند الممحاة بعده).
  List<Color> get activePalette {
    final base = tool == DrawTool.eraser ? _lastDrawTool : tool;
    return base == DrawTool.highlighter ? highlighterPalette : palette;
  }

  void setTool(DrawTool value) {
    tool = value;
    if (value != DrawTool.eraser) _lastDrawTool = value;
    notifyListeners();
  }

  void setColor(Color value) {
    if (tool == DrawTool.eraser) tool = _lastDrawTool;
    if (tool == DrawTool.highlighter) {
      _highlighterColor = value;
    } else {
      _penColor = value;
    }
    notifyListeners();
  }

  void setWidthIndex(int index) {
    widthIndex = index.clamp(0, widths.length - 1);
    notifyListeners();
  }

  void _pushUndo() {
    _undo.add(_Snapshot(pageIndex, List<DrawingStroke>.of(page.strokes)));
    if (_undo.length > 80) _undo.removeAt(0);
    _redo.clear();
  }

  void beginOverlay(Offset p) {
    _inkLive = true;
    begin(p);
  }

  void updateOverlay(Offset p) => update(p);

  void endOverlay() => end();

  void begin(Offset p) {
    if (tool == DrawTool.eraser) {
      _erasing = true;
      _eraseSnapshotTaken = false;
      _eraseAt(p);
      return;
    }
    final highlighter = tool == DrawTool.highlighter;
    live = DrawingStroke(
      color: color.toARGB32(),
      width: highlighter ? strokeWidth * highlighterFactor : strokeWidth,
      highlighter: highlighter,
      points: [p.dx, p.dy],
    );
    notifyListeners();
  }

  void update(Offset p) {
    if (_erasing) {
      _eraseAt(p);
      return;
    }
    final stroke = live;
    if (stroke == null) return;
    final n = stroke.points.length;
    final dx = p.dx - stroke.points[n - 2];
    final dy = p.dy - stroke.points[n - 1];
    if (dx * dx + dy * dy < 0.8) return;
    stroke.points.addAll([p.dx, p.dy]);
    notifyListeners();
  }

  void end() {
    if (_erasing) {
      _erasing = false;
      _inkLive = false;
      return;
    }
    final stroke = live;
    final onOverlay = _inkLive;
    live = null;
    _inkLive = false;
    if (stroke == null) return;
    if (onOverlay) {
      _pushOverlayUndo();
      drawing.overlay = [...drawing.overlay, stroke];
    } else {
      _pushUndo();
      page.strokes = [...page.strokes, stroke];
    }
    _changed();
  }

  void cancel() {
    _erasing = false;
    _inkLive = false;
    if (live != null) {
      live = null;
      notifyListeners();
    }
  }

  void _eraseAt(Offset p) {
    final source = _inkLive ? drawing.overlay : page.strokes;
    final keep = <DrawingStroke>[];
    var removed = false;
    for (final s in source) {
      if (_strokeHit(s, p)) {
        removed = true;
      } else {
        keep.add(s);
      }
    }
    if (!removed) return;
    if (!_eraseSnapshotTaken) {
      if (_inkLive) {
        _pushOverlayUndo();
      } else {
        _pushUndo();
      }
      _eraseSnapshotTaken = true;
    }
    if (_inkLive) {
      drawing.overlay = keep;
    } else {
      page.strokes = keep;
    }
    _changed();
  }

  static bool _strokeHit(DrawingStroke s, Offset p) {
    final r = eraserRadius + s.width / 2;
    final pts = s.points;
    if (pts.length < 2) return false;
    if (pts.length == 2) {
      return (Offset(pts[0], pts[1]) - p).distance <= r;
    }
    for (var i = 2; i < pts.length; i += 2) {
      final a = Offset(pts[i - 2], pts[i - 1]);
      final b = Offset(pts[i], pts[i + 1]);
      if (_segmentDistance(p, a, b) <= r) return true;
    }
    return false;
  }

  static double _segmentDistance(Offset p, Offset a, Offset b) {
    final ab = b - a;
    final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
    if (len2 == 0) return (p - a).distance;
    var t = ((p.dx - a.dx) * ab.dx + (p.dy - a.dy) * ab.dy) / len2;
    t = t.clamp(0.0, 1.0);
    final proj = Offset(a.dx + ab.dx * t, a.dy + ab.dy * t);
    return (p - proj).distance;
  }

  void _pushOverlayUndo() {
    _overlayUndo.add(List<DrawingStroke>.of(drawing.overlay));
    if (_overlayUndo.length > 80) _overlayUndo.removeAt(0);
    _overlayRedo.clear();
  }

  void undoOverlay() {
    if (_overlayUndo.isEmpty) return;
    _overlayRedo.add(List<DrawingStroke>.of(drawing.overlay));
    drawing.overlay = _overlayUndo.removeLast();
    _changed();
  }

  void redoOverlay() {
    if (_overlayRedo.isEmpty) return;
    _overlayUndo.add(List<DrawingStroke>.of(drawing.overlay));
    drawing.overlay = _overlayRedo.removeLast();
    _changed();
  }

  void undo() {
    if (_undo.isEmpty) return;
    final s = _undo.removeLast();
    if (s.page >= drawing.pages.length) return;
    _redo.add(_Snapshot(
        s.page, List<DrawingStroke>.of(drawing.pages[s.page].strokes)));
    drawing.pages[s.page].strokes = s.strokes;
    pageIndex = s.page;
    _changed();
  }

  void redo() {
    if (_redo.isEmpty) return;
    final s = _redo.removeLast();
    if (s.page >= drawing.pages.length) return;
    _undo.add(_Snapshot(
        s.page, List<DrawingStroke>.of(drawing.pages[s.page].strokes)));
    drawing.pages[s.page].strokes = s.strokes;
    pageIndex = s.page;
    _changed();
  }

  void clearPage() {
    if (page.isEmpty) return;
    _pushUndo();
    page.strokes = [];
    _changed();
  }

  void setPage(int index) {
    if (index < 0 || index >= pageCount || index == pageIndex) return;
    pageIndex = index;
    notifyListeners();
  }

  void addPage() {
    drawing.pages.add(DrawingPage());
    pageIndex = drawing.pages.length - 1;
    _changed();
  }

  void deletePage() {
    if (pageCount <= 1) {
      clearPage();
      return;
    }
    drawing.pages.removeAt(pageIndex);
    pageIndex = math.min(pageIndex, drawing.pages.length - 1);
    _undo.clear();
    _redo.clear();
    _changed();
  }

  int get overlayPageIndex => drawing.overlayPageIndex;
  int get overlayPageCount => drawing.overlayPages.length;

  void setOverlayPage(int index) {
    if (index < 0 || index >= overlayPageCount || index == overlayPageIndex) {
      return;
    }
    drawing.overlayPageIndex = index;
    _overlayUndo.clear();
    _overlayRedo.clear();
    notifyListeners();
  }

  void addOverlayPage() {
    drawing.overlayPages.add(DrawingPage());
    drawing.overlayPageIndex = drawing.overlayPages.length - 1;
    _overlayUndo.clear();
    _overlayRedo.clear();
    _changed();
  }

  void deleteOverlayPage() {
    if (overlayPageCount <= 1) {
      if (drawing.overlay.isEmpty) return;
      _pushOverlayUndo();
      drawing.overlay = [];
      _changed();
      return;
    }
    drawing.overlayPages.removeAt(overlayPageIndex);
    drawing.overlayPageIndex =
        math.min(overlayPageIndex, drawing.overlayPages.length - 1);
    _overlayUndo.clear();
    _overlayRedo.clear();
    _changed();
  }
}

/// تخطيط الصفحة الافتراضية داخل مساحة العرض (احتواء مع توسيط).
class _PageLayout {
  _PageLayout(Size size) {
    scale = math.min(
      size.width / kNoteDrawingPageWidth,
      size.height / kNoteDrawingPageHeight,
    );
    dx = (size.width - kNoteDrawingPageWidth * scale) / 2;
    dy = (size.height - kNoteDrawingPageHeight * scale) / 2;
  }

  late final double scale;
  late final double dx;
  late final double dy;

  Offset toPage(Offset local) =>
      Offset((local.dx - dx) / scale, (local.dy - dy) / scale);
}

void _drawStroke(Canvas canvas, DrawingStroke s) {
  final pts = s.points;
  if (pts.length < 2) return;
  final base = Color(s.color);
  final paint = Paint()
    ..color = s.highlighter ? base.withValues(alpha: 0.35) : base
    ..strokeWidth = s.width
    ..strokeCap = s.highlighter ? StrokeCap.square : StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..style = PaintingStyle.stroke
    ..isAntiAlias = true;
  if (pts.length == 2) {
    canvas.drawCircle(
      Offset(pts[0], pts[1]),
      s.width / 2,
      paint..style = PaintingStyle.fill,
    );
    return;
  }
  final path = Path()..moveTo(pts[0], pts[1]);
  for (var i = 2; i < pts.length - 2; i += 2) {
    final mx = (pts[i] + pts[i + 2]) / 2;
    final my = (pts[i + 1] + pts[i + 3]) / 2;
    path.quadraticBezierTo(pts[i], pts[i + 1], mx, my);
  }
  path.lineTo(pts[pts.length - 2], pts[pts.length - 1]);
  canvas.drawPath(path, paint);
}

/// الهايلايتر يترسم الأول عشان يميّز الكتابة من تحتها والقلم يفضل فوقه.
void _paintStrokes(
  Canvas canvas,
  List<DrawingStroke> strokes, {
  DrawingStroke? live,
}) {
  final all = <DrawingStroke>[
    ...strokes,
    if (live != null) live,
  ];
  for (final s in all) {
    if (s.highlighter) _drawStroke(canvas, s);
  }
  for (final s in all) {
    if (!s.highlighter) _drawStroke(canvas, s);
  }
}

/// المسافة بين سطور الصفحة المسطّرة (بوحدات الصفحة الأصلية).
const double kNoteDrawingRuleSpacing = 70;

void _paintPage(
  Canvas canvas,
  Size size, {
  required List<DrawingStroke> strokes,
  DrawingStroke? live,
  bool ruled = true,
  bool fillArea = false,
}) {
  final layout = _PageLayout(size);
  canvas.save();
  if (fillArea) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
  }
  canvas.translate(layout.dx, layout.dy);
  canvas.scale(layout.scale);
  const pageRect = Rect.fromLTWH(
    0,
    0,
    kNoteDrawingPageWidth,
    kNoteDrawingPageHeight,
  );
  canvas.clipRect(pageRect);
  canvas.drawRect(pageRect, Paint()..color = Colors.white);
  if (ruled) {
    final line = Paint()
      ..color = const Color(0xFFDCE6F2)
      ..strokeWidth = 1.2;
    for (var y = 60.0;
        y < kNoteDrawingPageHeight;
        y += kNoteDrawingRuleSpacing) {
      canvas.drawLine(Offset(0, y), Offset(kNoteDrawingPageWidth, y), line);
    }
  }
  _paintStrokes(canvas, strokes, live: live);
  canvas.restore();
}

class _BoardPainter extends CustomPainter {
  _BoardPainter(this.controller) : super(repaint: controller);

  final NoteDrawingController controller;

  @override
  void paint(Canvas canvas, Size size) {
    _paintPage(
      canvas,
      size,
      strokes: controller.page.strokes,
      live: controller.live,
    );
  }

  @override
  bool shouldRepaint(covariant _BoardPainter oldDelegate) => true;
}

/// معاينة مصغّرة لصفحة الرسم على كرت الملاحظة.
class NoteDrawingThumbnail extends StatelessWidget {
  const NoteDrawingThumbnail({super.key, required this.drawing});

  final NoteDrawing drawing;

  @override
  Widget build(BuildContext context) {
    final page = drawing.pages.firstWhere(
      (p) => !p.isEmpty,
      orElse: () => drawing.pages.first,
    );
    final strokes = page.isEmpty
        ? drawing.overlayPages
            .firstWhere((p) => !p.isEmpty, orElse: () => drawing.overlayPages.first)
            .strokes
        : page.strokes;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: CustomPaint(
        painter: _ThumbPainter(strokes),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _ThumbPainter extends CustomPainter {
  _ThumbPainter(this.strokes);

  final List<DrawingStroke> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    // مقياس بالعرض فقط ثم قص — عشان الرسم يملى الكرت.
    final scale = size.width / kNoteDrawingPageWidth;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    canvas.scale(scale);
    _paintStrokes(canvas, strokes);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ThumbPainter oldDelegate) =>
      oldDelegate.strokes != strokes;
}

/// مساحة الكتابة بالقلم.
class NoteDrawingCanvas extends StatefulWidget {
  const NoteDrawingCanvas({super.key, required this.controller});

  final NoteDrawingController controller;

  @override
  State<NoteDrawingCanvas> createState() => _NoteDrawingCanvasState();
}

class _NoteDrawingCanvasState extends State<NoteDrawingCanvas> {
  int? _pointer;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        final layout = _PageLayout(size);
        return DecoratedBox(
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0B2536) : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(12),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) {
                if (_pointer != null) return;
                _pointer = e.pointer;
                widget.controller.begin(layout.toPage(e.localPosition));
              },
              onPointerMove: (e) {
                if (e.pointer != _pointer) return;
                widget.controller.update(layout.toPage(e.localPosition));
              },
              onPointerUp: (e) {
                if (e.pointer != _pointer) return;
                _pointer = null;
                widget.controller.end();
              },
              onPointerCancel: (e) {
                if (e.pointer != _pointer) return;
                _pointer = null;
                widget.controller.cancel();
              },
              // يكسب الـ gesture arena فورًا عشان السحب الأفقي بالقلم
              // ما يقلّبش تابات لوحة المعلومات (TabBarView).
              child: RawGestureDetector(
                behavior: HitTestBehavior.opaque,
                gestures: <Type, GestureRecognizerFactory>{
                  EagerGestureRecognizer: GestureRecognizerFactoryWithHandlers<
                      EagerGestureRecognizer>(
                    () => EagerGestureRecognizer(),
                    (_) {},
                  ),
                },
                child: RepaintBoundary(
                  child: CustomPaint(
                    size: size,
                    painter: _BoardPainter(widget.controller),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// شريط أدوات القلم: أدوات، ألوان، سُمك، تراجع، وصفحات.
class NoteDrawingToolbar extends StatelessWidget {
  const NoteDrawingToolbar({
    super.key,
    required this.controller,
    this.showPages = true,
    this.overlayHistory = false,
    this.onAddOverlayPage,
    this.onDeleteOverlayPage,
  });

  final NoteDrawingController controller;

  /// أزرار إضافة/حذف الصفحة. الوضع المدمج صفحة واحدة مع النص.
  final bool showPages;

  /// التراجع يرجّع خطوط الوضع المدمج مش صفحات القلم.
  final bool overlayHistory;

  /// لو موجودة، إضافة/حذف الصفحة بتتحوّل للمحرر عشان يبدّل نص الصفحة.
  final VoidCallback? onAddOverlayPage;
  final VoidCallback? onDeleteOverlayPage;

  static const _accent = Color(0xFF0D91E8);
  static const _widthLabels = [
    'رفيع جداً',
    'رفيع',
    'متوسط',
    'سميك',
    'سميك جداً',
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconColor = isDark ? Colors.white70 : const Color(0xFF334155);
    final divider = isDark ? Colors.white24 : const Color(0xFFD5DEE8);

    Widget sep() => Container(
          width: 1,
          height: 24,
          margin: const EdgeInsets.symmetric(horizontal: 8),
          color: divider,
        );

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        Widget toolButtonWidget(DrawTool tool, Widget iconWidget, String tip) {
          final selected = controller.tool == tool;
          return Tooltip(
            message: tip,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => controller.setTool(tool),
              child: Container(
                width: 40,
                height: 36,
                decoration: BoxDecoration(
                  color: selected
                      ? _accent.withValues(alpha: 0.16)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  border:
                      selected ? Border.all(color: _accent, width: 1.2) : null,
                ),
                alignment: Alignment.center,
                child: iconWidget,
              ),
            ),
          );
        }

        Widget actionButtonWidget(
            Widget icon, String tip, VoidCallback? onTap) {
          return IconButton(
            tooltip: tip,
            visualDensity: VisualDensity.compact,
            onPressed: onTap,
            icon: icon,
            color: iconColor,
            disabledColor: iconColor.withValues(alpha: 0.3),
          );
        }

        Widget actionButton(IconData icon, String tip, VoidCallback? onTap) {
          return actionButtonWidget(Icon(icon, size: 20), tip, onTap);
        }

        final eraser = controller.tool == DrawTool.eraser;
        final canUndo =
            overlayHistory ? controller.canUndoOverlay : controller.canUndo;
        final canRedo =
            overlayHistory ? controller.canRedoOverlay : controller.canRedo;
        final undo = overlayHistory ? controller.undoOverlay : controller.undo;
        final redo = overlayHistory ? controller.redoOverlay : controller.redo;
        final tools = SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              toolButtonWidget(
                DrawTool.pen,
                FaIcon(
                  FontAwesomeIcons.pen,
                  size: 17,
                  color: controller.tool == DrawTool.pen ? _accent : iconColor,
                ),
                'قلم',
              ),
              const SizedBox(width: 4),
              toolButtonWidget(
                DrawTool.highlighter,
                FaIcon(
                  FontAwesomeIcons.highlighter,
                  size: 17,
                  color: controller.tool == DrawTool.highlighter
                      ? _accent
                      : iconColor,
                ),
                'تمييز الكتابة',
              ),
              const SizedBox(width: 4),
              toolButtonWidget(
                DrawTool.eraser,
                FaIcon(
                  FontAwesomeIcons.eraser,
                  size: 17,
                  color:
                      controller.tool == DrawTool.eraser ? _accent : iconColor,
                ),
                'ممحاة',
              ),
              sep(),
              for (final c in controller.activePalette)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: GestureDetector(
                    onTap: () => controller.setColor(c),
                    child: Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: !eraser && controller.color == c
                              ? _accent
                              : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                    ),
                  ),
                ),
              sep(),
              PopupMenuButton<int>(
                tooltip: 'حجم الخط',
                position: PopupMenuPosition.under,
                initialValue: controller.widthIndex,
                onSelected: controller.setWidthIndex,
                itemBuilder: (_) => [
                  for (var i = 0; i < NoteDrawingController.widths.length; i++)
                    PopupMenuItem<int>(
                      value: i,
                      height: 40,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 18,
                            child: controller.widthIndex == i
                                ? const Icon(Icons.check_rounded,
                                    size: 18, color: _accent)
                                : null,
                          ),
                          const SizedBox(width: 8),
                          Container(
                            width: 44,
                            height: NoteDrawingController.widths[i]
                                .clamp(1.5, 12.0),
                            decoration: BoxDecoration(
                              color: iconColor,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Text(NoteDrawingToolbar._widthLabels[i]),
                        ],
                      ),
                    ),
                ],
                child: Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: divider),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.line_weight_rounded,
                          size: 18, color: iconColor),
                      const SizedBox(width: 6),
                      Text(
                        'حجم الخط',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: iconColor,
                        ),
                      ),
                      Icon(Icons.arrow_drop_down_rounded,
                          size: 20, color: iconColor),
                    ],
                  ),
                ),
              ),
              sep(),
              actionButton(
                  Icons.undo_rounded, 'تراجع', canUndo ? undo : null),
              actionButton(
                  Icons.redo_rounded, 'إعادة', canRedo ? redo : null),
            ],
          ),
        );

        return Row(
          children: [
            Expanded(child: tools),
            if (showPages) ...[
              const SizedBox(width: 8),
              NoteOverlayPageButtons(
                onAdd: onAddOverlayPage ??
                    (overlayHistory
                        ? controller.addOverlayPage
                        : controller.addPage),
                onDelete: onAddOverlayPage != null
                    ? onDeleteOverlayPage
                    : (overlayHistory
                        ? (controller.overlayPageCount > 1
                            ? controller.deleteOverlayPage
                            : null)
                        : (controller.pageCount > 1
                            ? controller.deletePage
                            : null)),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// زرّا إضافة الصفحة وحذفها. نفس الشكل في وضع الكتابة ووضع القلم.
class NoteOverlayPageButtons extends StatelessWidget {
  const NoteOverlayPageButtons({
    super.key,
    required this.onAdd,
    this.onDelete,
  });

  final VoidCallback onAdd;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _NotePageButton(
          icon: Icons.note_add_rounded,
          tip: 'صفحة جديدة',
          color: const Color(0xFF16A34A),
          onTap: onAdd,
        ),
        const SizedBox(width: 6),
        _NotePageButton(
          icon: Icons.delete_forever_rounded,
          tip: 'حذف الصفحة',
          color: const Color(0xFFDC2626),
          onTap: onDelete,
        ),
      ],
    );
  }
}

class _NotePageButton extends StatelessWidget {
  const _NotePageButton({
    required this.icon,
    required this.tip,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String tip;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final c = enabled ? color : color.withValues(alpha: 0.35);
    return Tooltip(
      message: tip,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          width: 46,
          height: 42,
          decoration: BoxDecoration(
            color: c.withValues(alpha: enabled ? 0.14 : 0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.withValues(alpha: 0.6)),
          ),
          alignment: Alignment.center,
          child: Icon(icon, size: 26, color: c),
        ),
      ),
    );
  }
}

/// شريط تنقّل الصفحات (السابقة / رقم الصفحة / التالية / إضافة / حذف).
/// بيظهر تحت لوحة الرسم على الشمال.
class NoteDrawingPager extends StatelessWidget {
  const NoteDrawingPager({
    super.key,
    required this.controller,
    this.overlay = false,
    this.onSelectPage,
  });

  final NoteDrawingController controller;

  /// صفحات الخط فوق النص، مش صفحات وضع القلم المنفصل.
  final bool overlay;

  /// لما تتحدد، المحرر بيحفظ نص الصفحة الحالية قبل الانتقال.
  final ValueChanged<int>? onSelectPage;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconColor = isDark ? Colors.white70 : const Color(0xFF334155);
    final fill = isDark ? const Color(0xFF123B52) : const Color(0xFFF4F7FB);
    final border = isDark ? const Color(0xFF2A4559) : const Color(0xFFD5DEE8);

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        Widget actionButton(IconData icon, String tip, VoidCallback? onTap) {
          return IconButton(
            tooltip: tip,
            visualDensity: VisualDensity.compact,
            onPressed: onTap,
            icon: Icon(icon, size: 20),
            color: iconColor,
            disabledColor: iconColor.withValues(alpha: 0.3),
          );
        }

        final index =
            overlay ? controller.overlayPageIndex : controller.pageIndex;
        final count =
            overlay ? controller.overlayPageCount : controller.pageCount;
        void go(int next) {
          final select = onSelectPage;
          if (select != null) {
            select(next);
          } else if (overlay) {
            controller.setOverlayPage(next);
          } else {
            controller.setPage(next);
          }
        }

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              actionButton(
                Icons.chevron_left_rounded,
                'الصفحة السابقة',
                index > 0 ? () => go(index - 1) : null,
              ),
              Text(
                '${index + 1} من $count',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: iconColor,
                ),
              ),
              actionButton(
                Icons.chevron_right_rounded,
                'الصفحة التالية',
                index < count - 1 ? () => go(index + 1) : null,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// طبقة قلم شفافة فوق محرر النص. الإحداثيات بعرض الصفحة المنطقي،
/// والمحور الرأسي بيتحسب مع تمرير النص عشان الخط يفضل لازق في السطر.
class NoteInkOverlay extends StatefulWidget {
  const NoteInkOverlay({
    super.key,
    required this.controller,
    required this.scrollController,
    required this.enabled,
  });

  final NoteDrawingController controller;
  final ScrollController scrollController;

  /// لما تكون false اللمس يعدّي لمحرر النص والخطوط تفضل ظاهرة.
  final bool enabled;

  @override
  State<NoteInkOverlay> createState() => _NoteInkOverlayState();
}

class _NoteInkOverlayState extends State<NoteInkOverlay> {
  int? _pointer;
  int? _page;

  @override
  void initState() {
    super.initState();
    _page = widget.controller.overlayPageIndex;
    widget.controller.addListener(_onPageChanged);
  }

  @override
  void didUpdateWidget(NoteInkOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller == widget.controller) return;
    oldWidget.controller.removeListener(_onPageChanged);
    widget.controller.addListener(_onPageChanged);
    _page = widget.controller.overlayPageIndex;
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onPageChanged);
    super.dispose();
  }

  void _onPageChanged() {
    final page = widget.controller.overlayPageIndex;
    if (_page == page) return;
    _page = page;
    final scroll = widget.scrollController;
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  Offset _toDoc(Offset local, Size size) {
    final scale = size.width / kNoteDrawingPageWidth;
    final dy = widget.scrollController.hasClients
        ? widget.scrollController.offset
        : 0.0;
    return Offset(local.dx / scale, (local.dy + dy) / scale);
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !widget.enabled,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final size = Size(constraints.maxWidth, constraints.maxHeight);
          return Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (e) {
              if (!widget.enabled || _pointer != null || size.width <= 0) {
                return;
              }
              _pointer = e.pointer;
              widget.controller.beginOverlay(_toDoc(e.localPosition, size));
            },
            onPointerMove: (e) {
              if (e.pointer != _pointer) return;
              widget.controller.updateOverlay(_toDoc(e.localPosition, size));
            },
            onPointerUp: (e) {
              if (e.pointer != _pointer) return;
              _pointer = null;
              widget.controller.endOverlay();
            },
            onPointerCancel: (e) {
              if (e.pointer != _pointer) return;
              _pointer = null;
              widget.controller.cancel();
            },
            child: RawGestureDetector(
              behavior: HitTestBehavior.opaque,
              gestures: <Type, GestureRecognizerFactory>{
                EagerGestureRecognizer:
                    GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
                  () => EagerGestureRecognizer(),
                  (_) {},
                ),
              },
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: _InkOverlayPainter(
                    widget.controller,
                    widget.scrollController,
                  ),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _InkOverlayPainter extends CustomPainter {
  _InkOverlayPainter(this.controller, this.scroll)
      : super(repaint: Listenable.merge([controller, scroll]));

  final NoteDrawingController controller;
  final ScrollController scroll;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0) return;
    final scale = size.width / kNoteDrawingPageWidth;
    final dy = scroll.hasClients ? scroll.offset : 0.0;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(0, -dy);
    canvas.scale(scale);
    _paintStrokes(
      canvas,
      controller.drawing.overlay,
      live: controller.showingInkLive ? controller.live : null,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _InkOverlayPainter oldDelegate) => true;
}
