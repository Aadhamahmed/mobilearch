import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:newmsdcarcheive/core/notes/note_reminder.dart';
import 'package:newmsdcarcheive/core/notes/notes_store.dart';
import 'package:newmsdcarcheive/core/notes/notes_tour.dart';
import 'package:newmsdcarcheive/core/notes/user_note.dart';
import 'package:newmsdcarcheive/view/widgets/notes/note_drawing_board.dart';
import 'package:newmsdcarcheive/view/widgets/notes/note_reminder_dialog.dart';
import 'package:newmsdcarcheive/view/widgets/voice_note_record_dialog.dart';

/// محرر الملاحظة: عنوان + نص منسّق (Quill) أو كتابة بالقلم متعددة الصفحات
/// أو الاتنين مع بعض على نفس الصفحة.
/// الحفظ يدوي بزر «حفظ»، ولو رجع المستخدم بدون حفظ بنسأله.
class NoteEditor extends StatefulWidget {
  const NoteEditor({
    super.key,
    required this.note,
    required this.persisted,
    required this.onClose,
    this.tour,
  });

  final UserNote note;

  /// هل الملاحظة موجودة فعلاً في قاعدة البيانات (false للملاحظة الجديدة).
  final bool persisted;

  /// يُستدعى عند الخروج؛ `null` يعني الملاحظة اتحذفت لأنها فاضية.
  final void Function(UserNote? saved) onClose;

  /// مقابض دليل «ملاحظاتي». فاضية خارج لوحة المعلومات.
  final NotesTourHandles? tour;

  @override
  State<NoteEditor> createState() => _NoteEditorState();
}

class _NoteEditorState extends State<NoteEditor> {
  static const _accent = Color(0xFF0D91E8);
  late UserNote _note;
  late final QuillController _quill;
  late final TextEditingController _title;
  late final NoteDrawingController _draw;
  final FocusNode _editorFocus = FocusNode();
  final ScrollController _editorScroll = ScrollController();
  StreamSubscription<DocChange>? _docSub;

  NoteReminder? _reminder;
  late _NoteSurface _surface;
  bool _inkActive = true;
  bool _dirty = false;
  bool _loadingPage = false;
  List<String> _pageBodies = [''];
  bool _persisted = false;
  bool _closed = false;

  /// «بدون» لازم يفضل شغّال بعد ما Quill يمسح الستايل المؤقت مع تركيز المؤشر،
  /// وإلا الكتابة الجديدة بترث آخر لون تمييز.
  bool _clearBackground = false;

  @override
  void initState() {
    super.initState();
    _note = widget.note;
    _persisted = widget.persisted;
    _reminder = _note.reminder;

    _title = TextEditingController(text: _note.title);
    _draw = NoteDrawingController(NoteDrawing.decode(_note.drawingJson));
    _pageBodies = _initialPageBodies();

    Document document;
    try {
      document = _documentFrom(
        _pageBodies[_draw.overlayPageIndex.clamp(0, _pageBodies.length - 1)],
      );
    } catch (_) {
      document = Document();
    }
    _quill = QuillController(
      document: document,
      selection: const TextSelection.collapsed(offset: 0),
    );

    // وضعا النص والقلم لسه في الكود. المحرر ثابت على «معاً» لحد ما
    // _kShowSeparateNoteSurfaces ترجع true.
    _surface = !_kShowSeparateNoteSurfaces
        ? _NoteSurface.both
        : !_persisted
            ? _NoteSurface.pen
            : _draw.drawing.hasOverlayInk
                ? _NoteSurface.both
                : (!_note.hasText && _note.hasDrawing)
                    ? _NoteSurface.pen
                    : _NoteSurface.text;
    _listenDoc();
    _quill.onSelectionChanged = _keepClearedBackground;
    _title.addListener(_onTitleChanged);
    _draw.onChanged = _onChanged;
    final tour = widget.tour;
    if (tour != null) {
      tour.isDrawMode = _tourIsDrawMode;
      tour.setDrawMode = _tourSetDrawMode;
    }
  }

  void _keepClearedBackground(TextSelection _) {
    if (!_clearBackground) return;
    _quill.toggledStyle = _quill.toggledStyle.put(
      Attribute.clone(Attribute.background, null),
    );
  }

  void _applyHighlight(Color? color) {
    final attribute = color == null
        ? Attribute.clone(Attribute.background, null)
        : BackgroundAttribute(_hex(color));
    _clearBackground = color == null;
    _quill.formatSelection(attribute);
    if (_clearBackground) _keepClearedBackground(_quill.selection);
    _editorFocus.requestFocus();
  }

  bool _tourIsDrawMode() => _kShowSeparateNoteSurfaces
      ? _surface == _NoteSurface.pen
      : _inkActive;

  /// يبدّل أداة الدليل: القلم أو الكتابة. وضعا النص والقلم المنفصلين
  /// بيرجعوا لما _kShowSeparateNoteSurfaces تبقى true.
  void _tourSetDrawMode(bool draw) {
    if (!_kShowSeparateNoteSurfaces) {
      if (!mounted || _inkActive == draw) return;
      if (draw) {
        _useInkTool();
      } else {
        _useTextTool();
      }
      return;
    }
    final next = draw ? _NoteSurface.pen : _NoteSurface.text;
    if (!mounted || _surface == next) return;
    _draw.cancel();
    if (draw) _editorFocus.unfocus();
    setState(() {
      _surface = next;
      _inkActive = false;
    });
  }

  void _setSurface(_NoteSurface next) {
    if (_surface == next) return;
    _draw.cancel();
    if (next == _NoteSurface.pen) _editorFocus.unfocus();
    setState(() {
      _surface = next;
      if (next != _NoteSurface.both) _inkActive = false;
    });
  }

  void _listenDoc() {
    _docSub?.cancel();
    _docSub = _quill.document.changes.listen((_) {
      if (_loadingPage) return;
      _onChanged();
      // بعد ما التعديل يخلص (مش جواه) نضبط اتجاه السطر.
      scheduleMicrotask(_syncLineDirection);
    });
  }

  List<String> _initialPageBodies() {
    final pages = _draw.drawing.overlayPages;
    final bodies = [for (final page in pages) page.bodyJson];
    if (bodies.isEmpty) return [''];
    if (bodies.any((body) => body.trim().isNotEmpty)) return bodies;
    final noteBody = _note.bodyJson.trim();
    if (noteBody.isEmpty) return bodies;
    try {
      final decoded = jsonDecode(noteBody);
      if (decoded is List) {
        bodies[0] = noteBody;
        return bodies;
      }
      if (decoded is Map && decoded['pages'] is List) {
        final stored = [
          for (final page in decoded['pages'] as List)
            if (page is List) jsonEncode(page) else '',
        ];
        while (_draw.drawing.overlayPages.length < stored.length) {
          _draw.drawing.overlayPages.add(DrawingPage());
        }
        return stored;
      }
    } catch (_) {}
    return bodies;
  }

  Document _documentFrom(String raw) {
    if (raw.trim().isEmpty) return Document();
    final decoded = jsonDecode(raw);
    if (decoded is List) return Document.fromJson(decoded);
    return Document();
  }

  void _captureCurrentBody() {
    final index = _draw.overlayPageIndex.clamp(0, _pageBodies.length - 1);
    final plain = _quill.document.toPlainText().trim();
    _pageBodies[index] =
        plain.isEmpty ? '' : jsonEncode(_quill.document.toDelta().toJson());
  }

  void _loadShownPage() {
    final index = _draw.overlayPageIndex.clamp(0, _pageBodies.length - 1);
    _loadingPage = true;
    _quill.document = _documentFrom(_pageBodies[index]);
    _listenDoc();
    _loadingPage = false;
    if (_editorScroll.hasClients) _editorScroll.jumpTo(0);
  }

  void _addOverlayPage() {
    _captureCurrentBody();
    _pageBodies.add('');
    _draw.addOverlayPage();
    _loadShownPage();
    _onChanged();
    if (mounted) setState(() {});
  }

  void _deleteOverlayPage() {
    if (_draw.overlayPageCount <= 1) return;
    _pageBodies.removeAt(_draw.overlayPageIndex);
    _draw.deleteOverlayPage();
    while (_pageBodies.length < _draw.overlayPageCount) {
      _pageBodies.add('');
    }
    _loadShownPage();
    _onChanged();
    if (mounted) setState(() {});
  }

  void _goToPage(int index) {
    if (index == _draw.overlayPageIndex) return;
    _captureCurrentBody();
    _draw.setOverlayPage(index);
    _loadShownPage();
    if (mounted) setState(() {});
  }

  String _plainOf(String raw) {
    if (raw.trim().isEmpty) return '';
    try {
      return _documentFrom(raw).toPlainText().trim();
    } catch (_) {
      return '';
    }
  }

  String _encodeNoteBody() {
    if (_pageBodies.isEmpty) return '';
    if (_pageBodies.length == 1) return _pageBodies.first;
    return jsonEncode({
      'pages': [
        for (final body in _pageBodies)
          body.trim().isEmpty ? <dynamic>[] : jsonDecode(body),
      ],
    });
  }

  void _useTextTool() {
    _draw.cancel();
    setState(() => _inkActive = false);
    _editorFocus.requestFocus();
  }

  bool _inkColorReady = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_inkColorReady || !_inkActive) return;
    _inkColorReady = true;
    _adaptInkColor();
  }

  void _adaptInkColor() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (!isDark ||
        _draw.tool == DrawTool.highlighter ||
        _draw.tool == DrawTool.eraser) {
      return;
    }
    if (_draw.color.toARGB32() ==
        NoteDrawingController.palette.first.toARGB32()) {
      _draw.setColor(NoteDrawingController.palette[1]);
    }
  }

  void _useInkTool() {
    _editorFocus.unfocus();
    _adaptInkColor();
    setState(() => _inkActive = true);
  }

  String _lastTitle = '';

  void _onTitleChanged() {
    if (_title.text == _lastTitle) return;
    _lastTitle = _title.text;
    _onChanged();
  }

  void _onChanged() {
    if (_closed) return;
    if (_dirty) return;
    if (mounted) {
      setState(() => _dirty = true);
    } else {
      _dirty = true;
    }
  }

  UserNote _buildNote() {
    _captureCurrentBody();
    final pages = _draw.drawing.overlayPages;
    for (var i = 0; i < pages.length && i < _pageBodies.length; i++) {
      pages[i].bodyJson = _pageBodies[i];
    }
    final plain = [
      for (final body in _pageBodies) _plainOf(body),
    ].where((text) => text.isNotEmpty).join('\n');
    return _note.copyWith(
      title: _title.text.trim(),
      bodyJson: _encodeNoteBody(),
      plainText: plain,
      drawingJson: _draw.drawing.encode(),
      reminder: _reminder,
      clearReminder: _reminder == null,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
  }

  Future<void> _editReminder() async {
    final result = await showNoteReminderDialog(context, current: _reminder);
    if (!mounted || result == null) return;
    setState(() => _reminder = result.reminder);
    _onChanged();
  }

  /// زر «حفظ»: يحفظ ويرجّع للقائمة.
  Future<void> _close() async {
    if (_closed) return;
    final built = _buildNote();
    _closed = true;
    if (built.isBlank) {
      if (_persisted) await NotesStore.delete(built);
      widget.onClose(null);
      return;
    }
    if (_dirty || !_persisted) await NotesStore.upsert(built);
    _persisted = true;
    widget.onClose(built);
  }

  /// زر الرجوع: لو في تعديلات غير محفوظة نسأل المستخدم.
  Future<void> _requestExit() async {
    if (_closed) return;
    if (!_dirty || (!_persisted && _buildNote().isBlank)) {
      _closed = true;
      widget.onClose(null);
      return;
    }
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('حفظ الملاحظة'),
          content: const Text('هل تريد حفظ التغييرات قبل الخروج؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'cancel'),
              child: const Text('إلغاء'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'discard'),
              child: const Text('لا أريد الحفظ'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'save'),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || _closed) return;
    if (choice == 'save') {
      await _close();
    } else if (choice == 'discard') {
      _closed = true;
      widget.onClose(null);
    }
  }

  Future<void> _dictate() async {
    final text = await VoiceNoteRecordDialog.show(context);
    if (!mounted || text == null || text.trim().isEmpty) return;
    final len = _quill.document.length;
    final sel = _quill.selection;
    final start = sel.isValid ? sel.start.clamp(0, len - 1) : len - 1;
    final end = sel.isValid ? sel.end.clamp(0, len - 1) : start;
    final plain = _quill.document.toPlainText();
    final prev =
        start > 0 && start - 1 < plain.length ? plain[start - 1] : '\n';
    final needsSpace = prev.trim().isNotEmpty;
    final inserted = '${needsSpace ? ' ' : ''}${text.trim()}';
    _quill.replaceText(
      start,
      end - start,
      inserted,
      TextSelection.collapsed(offset: start + inserted.length),
    );
    _editorFocus.requestFocus();
  }

  @override
  void dispose() {
    final tour = widget.tour;
    if (tour != null) {
      if (tour.isDrawMode == _tourIsDrawMode) tour.isDrawMode = null;
      if (tour.setDrawMode == _tourSetDrawMode) tour.setDrawMode = null;
    }
    _docSub?.cancel();
    _title.removeListener(_onTitleChanged);
    _title.dispose();
    _quill.dispose();
    _draw.dispose();
    _editorFocus.dispose();
    _editorScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF0F3047) : Colors.white;
    final border = isDark ? const Color(0xFF2A4559) : const Color(0xFFE2E8F0);

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_requestExit());
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _topBar(isDark),
          const SizedBox(height: 8),
          _surfaceTools(isDark),
          const SizedBox(height: 8),
          Expanded(child: _surfaceBody(surface, border)),
        ],
      ),
    );
  }

  /// حجم النص الافتراضي في المحرر (نفس حجم «كبير»).
  static const _defaultFontSize = 18.0;

  final GlobalKey _editorKey = GlobalKey();

  Widget _surfaceTools(bool isDark) {
    return switch (_surface) {
      _NoteSurface.pen => KeyedSubtree(
          key: widget.tour?.penToolsKey,
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: NoteDrawingToolbar(controller: _draw),
          ),
        ),
      _NoteSurface.text => KeyedSubtree(
          key: widget.tour?.textToolsKey,
          child: _textToolbar(isDark),
        ),
      _NoteSurface.both => _inkActive
          ? KeyedSubtree(
              key: widget.tour?.penToolsKey,
              child: NoteDrawingToolbar(
                controller: _draw,
                overlayHistory: true,
                showPages: false,
              ),
            )
          : KeyedSubtree(
              key: widget.tour?.textToolsKey,
              child: _textToolbar(isDark),
            ),
    };
  }

  /// مفتاح الكتابة والقلم في مكان مفتاح الأوضاع. الأدوات اللي تحت بتتغير معاه.
  Widget _mixedToolSwitch(bool isDark) {
    final idle = isDark ? Colors.white70 : const Color(0xFF334155);
    Widget choice(
      String label,
      IconData icon,
      bool selected,
      VoidCallback onTap,
      Key key,
    ) {
      return Material(
        color: selected ? _accent : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: selected ? Colors.white : idle),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: selected ? Colors.white : idle,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF123B52) : const Color(0xFFE8EEF5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? const Color(0xFF2A4559) : const Color(0xFFD5DEE8),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          choice(
            'كتابة',
            Icons.keyboard_rounded,
            !_inkActive,
            _useTextTool,
            const Key('note_mixed_keyboard'),
          ),
          const SizedBox(width: 4),
          choice(
            'قلم',
            Icons.edit_rounded,
            _inkActive,
            _useInkTool,
            const Key('note_mixed_pen'),
          ),
        ],
      ),
    );
  }

  Widget _surfaceBody(Color surface, Color border) {
    return switch (_surface) {
      _NoteSurface.pen => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: KeyedSubtree(
                key: widget.tour?.penCanvasKey,
                child: NoteDrawingCanvas(controller: _draw),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: KeyedSubtree(
                key: widget.tour?.penPagerKey,
                child: NoteDrawingPager(controller: _draw),
              ),
            ),
          ],
        ),
      _NoteSurface.text => _textSurface(surface, border, ink: false),
      _NoteSurface.both => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: _textSurface(surface, border, ink: true)),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: KeyedSubtree(
                key: widget.tour?.penPagerKey,
                child: NoteDrawingPager(
                  controller: _draw,
                  overlay: true,
                  onSelectPage: _goToPage,
                ),
              ),
            ),
          ],
        ),
    };
  }

  Widget _textSurface(Color surface, Color border, {required bool ink}) {
    return Container(
      key: widget.tour?.textAreaKey,
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 8),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: ink
          ? KeyedSubtree(
              key: widget.tour?.penCanvasKey,
              child: Stack(
                children: [
                  Positioned.fill(child: _quillEditor()),
                  Positioned.fill(
                    child: NoteInkOverlay(
                      controller: _draw,
                      scrollController: _editorScroll,
                      enabled: _inkActive,
                    ),
                  ),
                ],
              ),
            )
          : _quillEditor(),
    );
  }

  Widget _quillEditor() {
    return QuillEditor(
      key: _editorKey,
      controller: _quill,
      focusNode: _editorFocus,
      scrollController: _editorScroll,
      config: QuillEditorConfig(
        placeholder: 'اكتب ملاحظتك هنا...',
        padding: EdgeInsets.zero,
        expands: true,
        customStyles: _editorStyles(context),
        // في العربي (RTL) مربع المهمة بيترسم يمين لكن منطقة
        // الضغط بتاعته في Quill بتفضل شمال، فنرسمه إحنا
        // ونتعامل مع الضغط عليه بنفسنا.
        // ignore: experimental_member_use
        customLeadingBlockBuilder: _checkboxLeading,
        onTapUp: _onEditorTapUp,
      ),
    );
  }

  /// مربع المهمة: في السطر الإنجليزي (LTR) بيتضغط عليه مباشرة، وفي السطر
  /// العربي (RTL) بيتعالج من `_onEditorTapUp`.
  Widget? _checkboxLeading(Node node, LeadingConfig config) {
    if (config.attribute != Attribute.checked &&
        config.attribute != Attribute.unchecked) {
      return null; // باقي أنواع القوائم تفضل بالشكل الافتراضي.
    }
    final size = config.lineSize ?? _defaultFontSize;
    final checked = config.value;
    final box = Container(
      alignment: AlignmentDirectional.centerEnd,
      padding: EdgeInsetsDirectional.only(end: size / 2),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: checked ? _accent : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: checked ? _accent : const Color(0xFF94A3B8),
            width: 1.6,
          ),
        ),
        child: checked
            ? Icon(Icons.check_rounded, size: size - 2, color: Colors.white)
            : null,
      ),
    );
    // سطر RTL: الضغط عليه بيتعالج في _onEditorTapUp (من يمين الشاشة).
    if (node is Line && _lineIsRtl(node, _isRtl(context))) {
      return IgnorePointer(child: box);
    }
    // سطر LTR: منطقة الضغط في Quill بتتطابق مع مكان الرسم.
    return GestureDetector(
      key: ValueKey('note-check-${node.hashCode}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => config.onCheckboxTap(!checked),
      child: box,
    );
  }

  /// عرض منطقة الضغط على مربع المهمة في السطر العربي (من يمين).
  static const _checkZone = 44.0;

  bool _onEditorTapUp(
    TapUpDetails details,
    TextPosition Function(Offset offset) positionOf,
  ) {
    if (!_isRtl(context)) return false;
    final box = _editorKey.currentContext?.findRenderObject();
    if (box is! RenderBox) return false;
    final local = box.globalToLocal(details.globalPosition);
    if (local.dx < box.size.width - _checkZone) return false;
    final line = _lineAt(positionOf(details.globalPosition).offset);
    if (line == null || !_lineIsRtl(line, true)) return false;
    final list = line.style.attributes[Attribute.list.key]?.value;
    if (list != 'checked' && list != 'unchecked') return false;
    _quill.formatText(
      line.documentOffset,
      0,
      list == 'checked' ? Attribute.unchecked : Attribute.checked,
    );
    return true;
  }

  bool _isRtl(BuildContext context) =>
      Directionality.of(context) == TextDirection.rtl;

  // ---- اتجاه السطر تلقائياً ----
  // Quill في editor RTL: الخاصية `direction: rtl` على السطر بتقلبه لـ LTR.
  // فالسطر العربي بدون خاصية، والسطر اللي أول حرف فيه إنجليزي بيتعلّم عليه rtl.

  static final _arabicChar = RegExp(
    r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF\uFB50-\uFDFF\uFE70-\uFEFF]',
  );
  static final _latinChar = RegExp(r'[A-Za-z]');

  /// أول حرف قوي في النص: true = عربي (RTL)، false = إنجليزي (LTR)، null = مفيش.
  static bool? _firstStrongIsRtl(String text) {
    for (final ch in text.split('')) {
      if (_arabicChar.hasMatch(ch)) return true;
      if (_latinChar.hasMatch(ch)) return false;
    }
    return null;
  }

  /// هل السطر فعلياً RTL (بعد احتساب خاصية الاتجاه).
  bool _lineIsRtl(Line line, bool ambientRtl) {
    final flipped =
        line.style.attributes[Attribute.direction.key]?.value == 'rtl';
    return ambientRtl ? !flipped : flipped;
  }

  Line? _lineAt(int offset) {
    if (offset < 0 || offset >= _quill.document.length) return null;
    final node = _quill.document.queryChild(offset).node;
    return node is Line ? node : null;
  }

  /// السطر اللي فيه الكاريت دلوقتي (null لو مفيش كاريت صالح).
  Line? _caretLine() {
    final sel = _quill.selection;
    if (!sel.isValid) return null;
    return _lineAt(sel.baseOffset);
  }

  /// بيضبط اتجاه السطر اللي فيه الكاريت حسب أول حرف فيه.
  void _syncLineDirection() {
    if (_closed || !mounted || _surface == _NoteSurface.pen) return;
    final sel = _quill.selection;
    final line = _caretLine();
    if (line == null) return;
    final plain = _quill.document.toPlainText();
    final start = line.documentOffset;
    final end = (start + line.length - 1).clamp(start, plain.length);
    final wantRtl = _firstStrongIsRtl(plain.substring(start, end));
    if (wantRtl == null) return;
    final ambientRtl = _isRtl(context);
    if (_lineIsRtl(line, ambientRtl) == wantRtl) return;
    final needFlip = ambientRtl ? !wantRtl : wantRtl;
    _quill.formatText(
      start,
      0,
      needFlip ? Attribute.rtl : Attribute.clone(Attribute.direction, null),
    );
    if (sel.isValid) _quill.updateSelection(sel, ChangeSource.local);
  }

  DefaultStyles _editorStyles(BuildContext context) {
    final base = DefaultStyles.getInstance(context);
    final paragraph = base.paragraph;
    if (paragraph == null) return base;
    return DefaultStyles(
      paragraph: paragraph.copyWith(
        style: paragraph.style.copyWith(fontSize: _defaultFontSize),
      ),
    );
  }

  Widget _textToolbar(bool isDark) {
    Widget group(List<Widget> children) => _toolGroup(isDark, children);
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF123B52) : const Color(0xFFF4F7FB),
        borderRadius: BorderRadius.circular(10),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: group([
                _colorMenu(isDark),
                QuillToolbarFontSizeButton(
                  controller: _quill,
                  options: const QuillToolbarFontSizeButtonOptions(
                    items: {
                      'صغير': 'small',
                      'كبير': 'large',
                      'كبير جداً': 'huge',
                    },
                  ),
                ),
                _highlightMenu(isDark),
              ]),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: group([
                QuillToolbarToggleStyleButton(
                  controller: _quill,
                  attribute: Attribute.bold,
                ),
                QuillToolbarToggleStyleButton(
                  controller: _quill,
                  attribute: Attribute.italic,
                ),
                QuillToolbarToggleStyleButton(
                  controller: _quill,
                  attribute: Attribute.underline,
                ),
              ]),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: group([
                QuillToolbarHistoryButton(controller: _quill, isUndo: true),
                QuillToolbarHistoryButton(controller: _quill, isUndo: false),
              ]),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: group([
                QuillToolbarToggleStyleButton(
                  controller: _quill,
                  attribute: Attribute.ol,
                ),
                QuillToolbarToggleStyleButton(
                  controller: _quill,
                  attribute: Attribute.ul,
                ),
                QuillToolbarToggleCheckListButton(controller: _quill),
              ]),
            ),
            const SizedBox(width: 6),
            Expanded(child: group([_alignmentButtons(isDark)])),
          ],
        ),
      ),
    );
  }

  /// مجموعة أزرار مرتبطة جوه حاوية خفيفة بتاخد عرضها بالكامل.
  /// لو العرض ضاق، [FittedBox] يصغّر الأدوات بدل ما يعمل overflow.
  Widget _toolGroup(bool isDark, List<Widget> children) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0E3144) : Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isDark ? const Color(0xFF2A4559) : const Color(0xFFE2E8F0),
        ),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: children,
        ),
      ),
    );
  }

  /// لون سمة مضمّنة (لون النص أو خلفية التمييز) على التحديد الحالي.
  Color? _currentInlineColor(String key) {
    final value = _quill.getSelectionStyle().attributes[key]?.value;
    if (value is! String) return null;
    final hex = value.replaceFirst('#', '');
    if (hex.length != 6) return null;
    final parsed = int.tryParse(hex, radix: 16);
    if (parsed == null) return null;
    return Color(0xFF000000 | parsed);
  }

  /// لون النص المطبّق على التحديد الحالي، أو null لو افتراضي.
  Color? _currentTextColor() => _currentInlineColor(Attribute.color.key);

  static const _textColors = <(String, Color?)>[
    ('الافتراضي', null),
    ('أسود', Color(0xFF111827)),
    ('أحمر', Color(0xFFDC2626)),
    ('برتقالي', Color(0xFFEA580C)),
    ('أخضر', Color(0xFF16A34A)),
    ('أزرق', Color(0xFF2563EB)),
    ('بنفسجي', Color(0xFF7C3AED)),
  ];

  String _hex(Color c) {
    final v = c.toARGB32() & 0xFFFFFF;
    return '#${v.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  static const _highlightColors = <(String, Color?)>[
    ('بدون', null),
    ('أصفر', Color(0xFFFACC15)),
    ('أخضر', Color(0xFFBBF7D0)),
    ('وردي', Color(0xFFFBCFE8)),
    ('سماوي', Color(0xFFBAE6FD)),
    ('برتقالي', Color(0xFFFED7AA)),
    ('بنفسجي', Color(0xFFDDD6FE)),
  ];

  /// تمييز خلفية النص المحدد. نفس مكانه بعد زر حجم الخط.
  Widget _highlightMenu(bool isDark) {
    final idle = isDark ? Colors.white70 : const Color(0xFF475569);
    return ListenableBuilder(
      listenable: _quill,
      builder: (context, _) {
        final current = _currentInlineColor(Attribute.background.key);
        return PopupMenuButton<int>(
          key: const Key('note_text_highlight_button'),
          tooltip: 'تمييز الخلفية',
          position: PopupMenuPosition.under,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 130),
          icon: _highlightIcon(current, idle),
          onSelected: (i) => _applyHighlight(_highlightColors[i].$2),
          itemBuilder: (_) => [
            for (var i = 0; i < _highlightColors.length; i++)
              PopupMenuItem<int>(
                value: i,
                height: 38,
                child: Row(
                  children: [
                    Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        color: _highlightColors[i].$2 ?? Colors.transparent,
                        border: Border.all(
                          color: _highlightColors[i].$2 == null
                              ? Colors.grey
                              : Colors.transparent,
                        ),
                      ),
                      child: _highlightColors[i].$2 == null
                          ? const Icon(Icons.format_clear_rounded, size: 12)
                          : null,
                    ),
                    const SizedBox(width: 10),
                    Text(_highlightColors[i].$1),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  /// نفس أيقونة ماركر الوارد حديثاً، وبتتلوّن بلون التمييز الحالي.
  Widget _highlightIcon(Color? background, Color idle) {
    return FaIcon(
      FontAwesomeIcons.highlighter,
      key: const Key('note_text_highlight_swatch'),
      size: 20,
      color: background ?? idle,
    );
  }

  /// قائمة منسدلة صغيرة بألوان أساسية للنص.
  /// الأيقونة حرف «A» وتحته شريط بلون النص الحالي.
  Widget _colorMenu(bool isDark) {
    final idle = isDark ? Colors.white70 : const Color(0xFF475569);
    return ListenableBuilder(
      listenable: _quill,
      builder: (context, _) {
        return PopupMenuButton<int>(
          key: const Key('note_text_color_button'),
          tooltip: 'لون النص',
          position: PopupMenuPosition.under,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 130),
          icon: _colorIcon(_currentTextColor() ?? idle, idle),
          onSelected: (i) {
            final color = _textColors[i].$2;
            _quill.formatSelection(
              color == null
                  ? Attribute.clone(Attribute.color, null)
                  : ColorAttribute(_hex(color)),
            );
            _editorFocus.requestFocus();
          },
          itemBuilder: (_) => [
            for (var i = 0; i < _textColors.length; i++)
              PopupMenuItem<int>(
                value: i,
                height: 38,
                child: Row(
                  children: [
                    Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _textColors[i].$2 ?? Colors.transparent,
                        border: Border.all(
                          color: _textColors[i].$2 == null
                              ? Colors.grey
                              : Colors.transparent,
                        ),
                      ),
                      child: _textColors[i].$2 == null
                          ? const Icon(Icons.format_clear_rounded, size: 12)
                          : null,
                    ),
                    const SizedBox(width: 10),
                    Text(_textColors[i].$1),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  /// حرف «A» وتحته شريط اللون.
  Widget _colorIcon(Color bar, Color letter) {
    return SizedBox(
      width: 22,
      height: 22,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'A',
            style: TextStyle(
              fontSize: 14,
              height: 1,
              fontWeight: FontWeight.w800,
              color: letter,
            ),
          ),
          const SizedBox(height: 2),
          Container(
            key: const Key('note_text_color_bar'),
            width: 16,
            height: 3,
            decoration: BoxDecoration(
              color: bar,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ),
    );
  }

  /// أزرار المحاذاة بترتيب وأيقونات بصرية ثابتة (يسار / وسط / يمين / ضبط).
  /// في Quill قيمة `left` معناها «بداية السطر» (يعني يمين في العربي)، فبنقلب
  /// الربط حسب اتجاه النص عشان الأيقونة تطابق مكان النص فعلياً.
  Widget _alignmentButtons(bool isDark) {
    // نقرا اتجاه المحرر من هنا (برّه الـ Directionality بتاعة الأزرار).
    final ambientRtl = _isRtl(context);
    final startAttr = Attribute.leftAlignment; // بداية السطر
    final endAttr = Attribute.rightAlignment; // نهاية السطر
    final idle = isDark ? Colors.white70 : const Color(0xFF475569);
    return Directionality(
      textDirection: TextDirection.ltr,
      child: ListenableBuilder(
        listenable: _quill,
        builder: (context, _) {
          final current =
              _quill.getSelectionStyle().attributes[Attribute.align.key];
          // الأزرار بتتربط حسب اتجاه السطر اللي فيه الكاريت (عربي أو إنجليزي).
          final line = _caretLine();
          final lineRtl =
              line == null ? ambientRtl : _lineIsRtl(line, ambientRtl);
          final items = <(IconData, String, Attribute)>[
            (
              Icons.format_align_left_rounded,
              'محاذاة لليسار',
              lineRtl ? endAttr : startAttr
            ),
            (
              Icons.format_align_center_rounded,
              'توسيط',
              Attribute.centerAlignment
            ),
            (
              Icons.format_align_right_rounded,
              'محاذاة لليمين',
              lineRtl ? startAttr : endAttr
            ),
            (
              Icons.format_align_justify_rounded,
              'ضبط',
              Attribute.justifyAlignment
            ),
          ];
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final item in items)
                IconButton(
                  tooltip: item.$2,
                  iconSize: 20,
                  color: (current ?? startAttr) == item.$3 ? _accent : idle,
                  isSelected: (current ?? startAttr) == item.$3,
                  style: IconButton.styleFrom(
                    backgroundColor: (current ?? startAttr) == item.$3
                        ? _accent.withValues(alpha: 0.14)
                        : Colors.transparent,
                  ),
                  icon: Icon(item.$1),
                  onPressed: () => _quill.formatSelection(item.$3),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _topBar(bool isDark) {
    final titleColor = isDark ? Colors.white : const Color(0xFF1E293B);
    final hint = isDark ? Colors.white38 : const Color(0xFF94A3B8);
    return LayoutBuilder(
      builder: (context, constraints) {
        return Row(
          children: [
            IconButton.filled(
              tooltip: 'رجوع',
              onPressed: _requestExit,
              style: IconButton.styleFrom(
                backgroundColor:
                    isDark ? const Color(0xFF1E5675) : const Color(0xFFE2EAF3),
                foregroundColor:
                    isDark ? Colors.white : const Color(0xFF1E3A5F),
                side: BorderSide(
                  color: isDark
                      ? const Color(0xFF3A6F8F)
                      : const Color(0xFFB7C6D8),
                ),
                fixedSize: const Size(40, 40),
                shape: const CircleBorder(),
              ),
              icon: const Icon(Icons.arrow_back_rounded, size: 22),
            ),
            Expanded(
              child: TextField(
                controller: _title,
                textInputAction: TextInputAction.next,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: titleColor,
                ),
                decoration: InputDecoration(
                  hintText: 'عنوان الملاحظة',
                  hintStyle: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: hint,
                  ),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                ),
              ),
            ),
            const SizedBox(width: 10),
            if (_surface != _NoteSurface.pen) ...[
              KeyedSubtree(
                key: widget.tour?.micKey,
                child: Tooltip(
                  message: 'إملاء صوتي',
                  child: IconButton.filledTonal(
                    onPressed: _dictate,
                    icon: const Icon(Icons.mic_rounded, size: 20),
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            KeyedSubtree(
              key: widget.tour?.alarmKey,
              child: Tooltip(
                message: _reminder == null
                    ? 'إضافة منبّه'
                    : 'المنبّه: ${_reminder!.summary}',
                child: IconButton.filledTonal(
                  onPressed: _editReminder,
                  style: _reminder == null
                      ? null
                      : IconButton.styleFrom(
                          backgroundColor: _accent,
                          foregroundColor: Colors.white,
                        ),
                  icon: Icon(
                    _reminder == null
                        ? Icons.add_alarm_rounded
                        : Icons.alarm_on_rounded,
                    size: 20,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            KeyedSubtree(
              key: widget.tour?.modeToggleKey,
              child: _kShowSeparateNoteSurfaces
                  ? _modeToggle(isDark)
                  : _mixedToolSwitch(isDark),
            ),
            const SizedBox(width: 8),
            KeyedSubtree(
              key: widget.tour?.saveKey,
              child: FilledButton.icon(
                onPressed: _close,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF195A8C),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                icon: const Icon(Icons.save_rounded, size: 18),
                label: const Text(
                  'حفظ',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _modeToggle(bool isDark) {
    Widget segment(
        String label, IconData icon, bool selected, VoidCallback onTap) {
      return InkWell(
        borderRadius: BorderRadius.circular(9),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? _accent : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected
                    ? Colors.white
                    : (isDark ? Colors.white70 : const Color(0xFF475569)),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: selected
                      ? Colors.white
                      : (isDark ? Colors.white70 : const Color(0xFF475569)),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF123B52) : const Color(0xFFE8EEF5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          segment('نص', Icons.text_fields_rounded, _surface == _NoteSurface.text,
              () => _setSurface(_NoteSurface.text)),
          segment('قلم', Icons.edit_rounded, _surface == _NoteSurface.pen,
              () => _setSurface(_NoteSurface.pen)),
          segment('معاً', Icons.edit_note_rounded, _surface == _NoteSurface.both,
              () => _setSurface(_NoteSurface.both)),
        ],
      ),
    );
  }
}

/// وضع النص ووضع القلم لسه موجودين. ارجعهما بـ true.
const _kShowSeparateNoteSurfaces = false;

enum _NoteSurface { text, pen, both }
