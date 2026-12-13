import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart'
    show
        Attribute,
        BackgroundAttribute,
        ChangeSource,
        Document,
        FlutterQuillLocalizations,
        QuillController,
        QuillEditor;
import 'package:flutter_test/flutter_test.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:newmsdcarcheive/core/notes/notes_tour.dart';
import 'package:newmsdcarcheive/core/notes/user_note.dart';
import 'package:newmsdcarcheive/view/widgets/notes/note_drawing_board.dart';
import 'package:newmsdcarcheive/view/widgets/notes/note_editor.dart';

void main() {
  test('بدون لا يرجّع آخر لون تمييز مع الكتابة الجديدة', () {
    final controller = QuillController(
      document: Document()..insert(0, 'نص'),
      selection: const TextSelection.collapsed(offset: 2),
    );
    addTearDown(controller.dispose);
    controller.formatText(0, 2, const BackgroundAttribute('#FACC15'));
    controller.updateSelection(
      const TextSelection.collapsed(offset: 2),
      ChangeSource.local,
    );

    final clear = Attribute.clone(Attribute.background, null);
    controller.formatSelection(clear);
    // التركيز بيعيد ضبط الستايل المؤقت، زي ما المحرر بيعمل.
    controller.updateSelection(controller.selection, ChangeSource.local);
    controller.onSelectionChanged = (_) {
      controller.toggledStyle = controller.toggledStyle.put(clear);
    };
    controller.updateSelection(controller.selection, ChangeSource.local);

    controller.replaceText(
      2,
      0,
      'ا',
      const TextSelection.collapsed(offset: 3),
    );

    final ops = controller.document.toDelta().toJson();
    expect(ops[0]['attributes']['background'], '#FACC15');
    expect(ops[1]['insert'], startsWith('ا'));
    expect(ops[1]['attributes'], isNull);
  });

  testWidgets('إضافة وحذف الصفحة مثبّتين في أقصى الشمال من غير overflow',
      (tester) async {
    final c = NoteDrawingController(NoteDrawing());
    for (final width in [1000.0, 420.0]) {
      tester.view.physicalSize = Size(width, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('ar'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Align(
                alignment: AlignmentDirectional.centerStart,
                child: NoteDrawingToolbar(controller: c),
              ),
            ),
          ),
        ),
      );
      final add = tester.getCenter(find.byIcon(Icons.note_add_rounded));
      final del = tester.getCenter(find.byIcon(Icons.delete_forever_rounded));
      final pen = tester.getCenter(find.byWidgetPredicate(
          (w) => w is FaIcon && w.icon == FontAwesomeIcons.pen.data));
      expect(add.dx, lessThan(pen.dx));
      expect(del.dx, lessThan(add.dx));
      expect(add.dx, lessThan(120));
      expect(tester.takeException(), isNull);
    }
  });

  group('NoteDrawingController', () {
    NoteDrawingController make() => NoteDrawingController(NoteDrawing());

    void stroke(NoteDrawingController c, Offset a, Offset b) {
      c.begin(a);
      c.update(b);
      c.end();
    }

    test('draw, undo and redo', () {
      final c = make();
      var changes = 0;
      c.onChanged = () => changes++;
      stroke(c, const Offset(10, 10), const Offset(100, 100));
      expect(c.page.strokes.length, 1);
      expect(changes, 1);
      c.undo();
      expect(c.page.strokes, isEmpty);
      expect(c.canRedo, isTrue);
      c.redo();
      expect(c.page.strokes.length, 1);
    });

    test('eraser removes the touched stroke only and is undoable', () {
      final c = make();
      stroke(c, const Offset(10, 10), const Offset(100, 10));
      stroke(c, const Offset(10, 300), const Offset(100, 300));
      c.setTool(DrawTool.eraser);
      c.begin(const Offset(50, 12));
      c.end();
      expect(c.page.strokes.length, 1);
      expect(c.page.strokes.single.points[1], 300);
      c.undo();
      expect(c.page.strokes.length, 2);
    });

    test('الهايلايتر له ألوانه الأساسية الخاصة ويتذكّر لون كل أداة', () {
      final c = make();
      expect(c.activePalette, NoteDrawingController.palette);
      c.setColor(NoteDrawingController.palette[2]);

      c.setTool(DrawTool.highlighter);
      expect(c.activePalette, NoteDrawingController.highlighterPalette);
      expect(c.color, NoteDrawingController.highlighterPalette.first);
      c.setColor(NoteDrawingController.highlighterPalette[2]);
      stroke(c, const Offset(1, 1), const Offset(50, 50));
      expect(c.page.strokes.single.highlighter, isTrue);
      expect(c.page.strokes.single.color,
          NoteDrawingController.highlighterPalette[2].toARGB32());

      // الممحاة بعد الهايلايتر تعرض نفس ألوانه، واختيار لون يرجّعه للهايلايتر.
      c.setTool(DrawTool.eraser);
      expect(c.activePalette, NoteDrawingController.highlighterPalette);
      c.setColor(NoteDrawingController.highlighterPalette[1]);
      expect(c.tool, DrawTool.highlighter);

      c.setTool(DrawTool.pen);
      expect(c.activePalette, NoteDrawingController.palette);
      expect(c.color, NoteDrawingController.palette[2]);
    });

    test('overlay strokes stay off the pen page and undo separately', () {
      final c = make();
      stroke(c, const Offset(1, 1), const Offset(40, 40));
      c.beginOverlay(const Offset(8, 8));
      c.updateOverlay(const Offset(80, 30));
      c.endOverlay();
      expect(c.page.strokes.length, 1);
      expect(c.drawing.overlay.length, 1);
      expect(c.drawing.hasOverlayInk, isTrue);

      c.undo();
      expect(c.page.strokes, isEmpty);
      expect(c.drawing.overlay.length, 1);

      c.redo();
      c.undoOverlay();
      expect(c.page.strokes.length, 1);
      expect(c.drawing.overlay, isEmpty);
      c.redoOverlay();
      expect(c.drawing.overlay.length, 1);

      c.addOverlayPage();
      expect(c.overlayPageCount, 2);
      expect(c.overlayPageIndex, 1);
      expect(c.drawing.overlay, isEmpty);
      expect(c.page.strokes.length, 1);
      c.setOverlayPage(0);
      expect(c.drawing.overlay.length, 1);
      c.deleteOverlayPage();
      expect(c.overlayPageCount, 1);
      expect(c.page.strokes.length, 1);

      c.setTool(DrawTool.eraser);
      c.beginOverlay(const Offset(20, 12));
      c.endOverlay();
      expect(c.drawing.overlay, isEmpty);
      expect(c.page.strokes.length, 1);
    });

    test('pages: add, switch, delete', () {
      final c = make();
      stroke(c, const Offset(1, 1), const Offset(50, 50));
      c.addPage();
      expect(c.pageCount, 2);
      expect(c.pageIndex, 1);
      expect(c.page.isEmpty, isTrue);
      c.setPage(0);
      expect(c.page.strokes.length, 1);
      c.setPage(1);
      c.deletePage();
      expect(c.pageCount, 1);
      expect(c.pageIndex, 0);
    });
  });

  testWidgets('NoteEditor renders text and pen modes without overflow',
      (tester) async {
    tester.view.physicalSize = const Size(1000, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final note = UserNote.create('123');
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          FlutterQuillLocalizations.delegate,
        ],
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(12),
            child: NoteEditor(
              note: note,
              persisted: false,
              onClose: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.takeException(), isNull);
    expect(find.text('حفظ'), findsOneWidget);
    expect(find.text('نص'), findsNothing);
    expect(find.text('معاً'), findsNothing);

    // المحرر بيفتح على القلم.
    expect(find.text('1 من 1'), findsOneWidget);
    expect(find.byTooltip('إملاء صوتي'), findsOneWidget);
    expect(find.byKey(const Key('note_mixed_pen')), findsOneWidget);
    expect(find.byIcon(Icons.format_bold), findsNothing);
    expect(find.byTooltip('ممحاة'), findsOneWidget);
    expect(find.byIcon(Icons.note_add_rounded), findsOneWidget);

    await tester.tap(find.byKey(const Key('note_mixed_keyboard')));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byIcon(Icons.format_bold), findsOneWidget);
    expect(find.byTooltip('ممحاة'), findsNothing);
    expect(find.byIcon(Icons.note_add_rounded), findsOneWidget);

    await tester.tap(find.byKey(const Key('note_mixed_pen')));
    await tester.pump();
    expect(find.byIcon(Icons.format_bold), findsNothing);
    expect(find.byTooltip('ممحاة'), findsOneWidget);

    // فك الشجرة وسيب مؤقتات شريط الأدوات (Quill) تخلص.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('نص كل صفحة مستقل وأزرار الصفحات ظاهرة في الكتابة',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          FlutterQuillLocalizations.delegate,
        ],
        home: Scaffold(
          body: NoteEditor(
            note: UserNote.create('1'),
            persisted: false,
            onClose: (_) {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.byIcon(Icons.note_add_rounded), findsOneWidget);

    tester.widget<QuillEditor>(find.byType(QuillEditor)).controller.replaceText(
          0,
          0,
          'اول',
          const TextSelection.collapsed(offset: 3),
        );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.note_add_rounded));
    await tester.pump();
    expect(find.text('2 من 2'), findsOneWidget);
    expect(
      tester
          .widget<QuillEditor>(find.byType(QuillEditor))
          .controller
          .document
          .toPlainText()
          .trim(),
      isEmpty,
    );

    tester.widget<QuillEditor>(find.byType(QuillEditor)).controller.replaceText(
          0,
          0,
          'تاني',
          const TextSelection.collapsed(offset: 4),
        );
    await tester.pump();

    await tester.tap(find.byTooltip('الصفحة السابقة'));
    await tester.pump();
    expect(
      tester
          .widget<QuillEditor>(find.byType(QuillEditor))
          .controller
          .document
          .toPlainText()
          .trim(),
      'اول',
    );

    await tester.tap(find.byTooltip('الصفحة التالية'));
    await tester.pump();
    expect(
      tester
          .widget<QuillEditor>(find.byType(QuillEditor))
          .controller
          .document
          .toPlainText()
          .trim(),
      'تاني',
    );

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('شريط النص: اللون ثم الحجم ثم B I U والباقي بنفس الترتيب',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          FlutterQuillLocalizations.delegate,
        ],
        home: Scaffold(
          body: NoteEditor(
            note: UserNote.create('1'),
            persisted: false,
            onClose: (_) {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('note_mixed_keyboard')));
    await tester.pump();

    double x(Finder finder) => tester.getCenter(finder).dx;
    final order = <double>[
      x(find.byKey(const Key('note_text_color_button'))),
      x(find.text('حجم الخط')),
      x(find.byKey(const Key('note_text_highlight_button'))),
      x(find.byIcon(Icons.format_bold)),
      x(find.byIcon(Icons.format_italic)),
      x(find.byIcon(Icons.format_underlined)),
      x(find.byIcon(Icons.undo_outlined)),
      x(find.byIcon(Icons.redo_outlined)),
      x(find.byIcon(Icons.format_list_numbered)),
      x(find.byIcon(Icons.format_list_bulleted)),
      x(find.byIcon(Icons.check_box)),
      x(find.byIcon(Icons.format_align_right_rounded)),
    ];
    for (var i = 0; i < order.length - 1; i++) {
      expect(order[i], greaterThan(order[i + 1]));
    }
    expect(find.text('A'), findsOneWidget);

    double groupHeight(Finder icon) {
      final box = find
          .ancestor(
            of: icon,
            matching: find.byWidgetPredicate(
              (w) =>
                  w is Container &&
                  w.decoration is BoxDecoration &&
                  (w.decoration as BoxDecoration).borderRadius ==
                      BorderRadius.circular(8),
            ),
          )
          .first;
      return tester.getSize(box).height;
    }

    final heights = [
      groupHeight(find.byKey(const Key('note_text_color_button'))),
      groupHeight(find.byIcon(Icons.format_bold)),
      groupHeight(find.byIcon(Icons.undo_outlined)),
      groupHeight(find.byIcon(Icons.format_list_bulleted)),
      groupHeight(find.byIcon(Icons.format_align_right_rounded)),
    ];
    expect(heights.toSet().length, 1);

    await tester.tap(find.byKey(const Key('note_text_color_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أحمر'));
    await tester.pump();
    final bar = tester.widget<Container>(
      find.byKey(const Key('note_text_color_bar')),
    );
    expect((bar.decoration as BoxDecoration).color, const Color(0xFFDC2626));

    await tester.tap(find.byKey(const Key('note_text_highlight_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أصفر'));
    await tester.pump();
    final swatch = tester.widget<FaIcon>(
      find.byKey(const Key('note_text_highlight_swatch')),
    );
    expect(swatch.color, const Color(0xFFFACC15));

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('أزرار المحاذاة تطابق مكان النص في العربي', (tester) async {
    tester.view.physicalSize = const Size(1000, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          FlutterQuillLocalizations.delegate,
        ],
        home: Scaffold(
          body: NoteEditor(
            note: UserNote.create('123'),
            persisted: false,
            onClose: (_) {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('note_mixed_keyboard')));
    await tester.pump();
    final quill =
        tester.widget<QuillEditor>(find.byType(QuillEditor)).controller;
    quill.replaceText(0, 0, 'مرحبا', null);
    await tester.pump();

    // RTL: «يمين» بصرياً = بداية السطر = left في Quill، و«يسار» = right.
    await tester.tap(find.byTooltip('محاذاة لليسار'));
    await tester.pump();
    expect(
      quill.getSelectionStyle().attributes[Attribute.align.key],
      Attribute.rightAlignment,
    );
    await tester.tap(find.byTooltip('محاذاة لليمين'));
    await tester.pump();
    expect(
      quill.getSelectionStyle().attributes[Attribute.align.key],
      Attribute.leftAlignment,
    );

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('السطر الإنجليزي في العربي بيتعلّم LTR والعربي يفضل RTL', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          FlutterQuillLocalizations.delegate,
        ],
        home: Scaffold(
          body: NoteEditor(
            note: UserNote.create('123'),
            persisted: false,
            onClose: (_) {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    final quill =
        tester.widget<QuillEditor>(find.byType(QuillEditor)).controller;

    String? directionOfFirstLine() => quill.document
        .queryChild(0)
        .node
        ?.style
        .attributes[Attribute.direction.key]
        ?.value as String?;

    quill.replaceText(0, 0, 'hello', null);
    await tester.pump();
    expect(directionOfFirstLine(), 'rtl');

    quill.replaceText(0, 5, 'مرحبا', null);
    await tester.pump();
    expect(directionOfFirstLine(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('مربع المهمة بيتفعّل بالضغط عليه مكان ما بيظهر في العربي',
      (tester) async {
    tester.view.physicalSize = const Size(1000, 500);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          FlutterQuillLocalizations.delegate,
        ],
        home: Scaffold(
          body: NoteEditor(
            note: UserNote.create('123'),
            persisted: false,
            onClose: (_) {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const Key('note_mixed_keyboard')));
    await tester.pump();
    final quill =
        tester.widget<QuillEditor>(find.byType(QuillEditor)).controller;
    quill.replaceText(
      0,
      0,
      'مهمة اولى\nمهمة ثانية',
      const TextSelection.collapsed(offset: 3),
    );
    await tester.pump();
    await tester.tap(find.byTooltip('قائمة للمهام'));
    await tester.pump(const Duration(milliseconds: 200));

    String? listOfFirstLine() => quill.document
        .queryChild(0)
        .node
        ?.style
        .attributes[Attribute.list.key]
        ?.value as String?;
    expect(listOfFirstLine(), 'unchecked');

    final editor = tester.getRect(find.byType(QuillEditor));
    final firstLine = tester.getRect(find
        .descendant(
          of: find.byType(QuillEditor),
          matching: find.byType(RichText),
        )
        .first);
    final y = firstLine.center.dy;

    // الضغط على أقصى الشمال (مكان منطقة الضغط القديمة) ما يعملش حاجة.
    await tester.tapAt(Offset(editor.left + 18, y));
    await tester.pump(const Duration(milliseconds: 300));
    expect(listOfFirstLine(), 'unchecked');

    // الضغط على المربع في مكانه الظاهر (يمين) يفعّله، ومرة تانية يلغيه.
    await tester.tapAt(Offset(editor.right - 18, y));
    await tester.pump(const Duration(milliseconds: 300));
    expect(listOfFirstLine(), 'checked');
    await tester.tapAt(Offset(editor.right - 18, y));
    await tester.pump(const Duration(milliseconds: 300));
    expect(listOfFirstLine(), 'unchecked');

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('دليل الملاحظات: مفاتيح الوضعين تظهر والتبديل من الدليل شغال',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final tour = NotesTourHandles();
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          FlutterQuillLocalizations.delegate,
        ],
        home: Scaffold(
          body: NoteEditor(
            note: UserNote.create('123'),
            persisted: false,
            onClose: (_) {},
            tour: tour,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    // الصفحة المدمجة تبدأ بالقلم.
    expect(tour.isDrawMode!(), isTrue);
    for (final k in [
      tour.modeToggleKey,
      tour.penToolsKey,
      tour.penCanvasKey,
      tour.textAreaKey,
      tour.micKey,
      tour.alarmKey,
      tour.saveKey,
      tour.penPagerKey,
    ]) {
      expect(k.currentContext, isNotNull);
    }
    expect(tour.textToolsKey.currentContext, isNull);

    tour.setDrawMode!(false);
    await tester.pump(const Duration(milliseconds: 200));
    expect(tour.isDrawMode!(), isFalse);
    for (final k in [
      tour.textToolsKey,
      tour.textAreaKey,
      tour.micKey,
      tour.alarmKey,
      tour.saveKey,
    ]) {
      expect(k.currentContext, isNotNull);
    }
    expect(tour.penToolsKey.currentContext, isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 300));
    expect(tour.setDrawMode, isNull);
  });

  testWidgets('رجوع بعد تعديل يسأل عن الحفظ ولا يظهر نص حفظ تلقائي',
      (tester) async {
    tester.view.physicalSize = const Size(1000, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var closed = 0;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          FlutterQuillLocalizations.delegate,
        ],
        home: Scaffold(
          body: NoteEditor(
            note: UserNote.create('123'),
            persisted: false,
            onClose: (_) => closed++,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    await tester.enterText(find.byType(TextField).first, 'عنوان');
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('تلقائياً'), findsNothing);
    expect(find.text('جارٍ الحفظ…'), findsNothing);

    await tester.tap(find.byTooltip('رجوع'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('هل تريد حفظ التغييرات قبل الخروج؟'), findsOneWidget);

    await tester.tap(find.text('إلغاء'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(closed, 0);

    await tester.tap(find.byTooltip('رجوع'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('لا أريد الحفظ'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(closed, 1);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 300));
  });
}
