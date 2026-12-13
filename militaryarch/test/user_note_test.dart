import 'package:flutter_test/flutter_test.dart';
import 'package:newmsdcarcheive/core/notes/user_note.dart';

void main() {
  test('NoteDrawing encode/decode keeps pages and strokes', () {
    final drawing = NoteDrawing([
      DrawingPage([
        DrawingStroke(
          color: 0xFF2563EB,
          width: 4.5,
          highlighter: false,
          points: [10, 20, 30, 40],
        ),
      ]),
      DrawingPage(),
    ]);
    final decoded = NoteDrawing.decode(drawing.encode());
    expect(decoded.pages.length, 2);
    expect(decoded.pages.first.strokes.single.points, [10, 20, 30, 40]);
    expect(decoded.pages.first.strokes.single.color, 0xFF2563EB);
    expect(decoded.pages.last.isEmpty, isTrue);
    expect(decoded.overlay, isEmpty);
  });

  test('overlay ink roundtrips without touching pen pages', () {
    final drawing = NoteDrawing(
      [
        DrawingPage([
          DrawingStroke(
            color: 0xFF111827,
            width: 2.5,
            highlighter: false,
            points: [1, 2, 3, 4],
          ),
        ]),
      ],
      [
        DrawingStroke(
          color: 0xFF2563EB,
          width: 4,
          highlighter: false,
          points: [10, 20, 30, 80],
        ),
      ],
    );
    final decoded = NoteDrawing.decode(drawing.encode());
    expect(decoded.pages.first.strokes.single.points, [1, 2, 3, 4]);
    expect(decoded.overlay.single.points, [10, 20, 30, 80]);
    expect(decoded.hasOverlayInk, isTrue);
    expect(decoded.encode().contains('"o"'), isTrue);
  });

  test('each overlay page keeps its own text', () {
    final drawing = NoteDrawing();
    drawing.overlayPages[0].bodyJson = '[{"insert":"اول\\n"}]';
    drawing.overlayPages.add(DrawingPage([], '[{"insert":"تاني\\n"}]'));
    final decoded = NoteDrawing.decode(drawing.encode());
    expect(decoded.overlayPages.length, 2);
    expect(decoded.overlayPages[0].bodyJson, contains('اول'));
    expect(decoded.overlayPages[1].bodyJson, contains('تاني'));
    decoded.overlayPageIndex = 1;
    expect(decoded.overlay, isEmpty);
  });

  test('empty drawing encodes to empty string and decodes safely', () {
    expect(NoteDrawing().encode(), '');
    expect(NoteDrawing.decode('').pages.length, 1);
    expect(NoteDrawing.decode('not json').pages.length, 1);
  });

  test('UserNote kind and preview lines', () {
    final base = UserNote.create('123');
    expect(base.isBlank, isTrue);

    final checklist = base.copyWith(
      plainText: 'مهمة 1\nمهمة 2',
      bodyJson:
          '[{"insert":"مهمة 1"},{"insert":"\\n","attributes":{"list":"checked"}},'
          '{"insert":"مهمة 2"},{"insert":"\\n","attributes":{"list":"unchecked"}}]',
    );
    expect(checklist.kind, NoteKind.checklist);
    final lines = checklist.previewLines();
    expect(lines.map((l) => l.list), ['checked', 'unchecked']);
    expect(lines.first.text, 'مهمة 1');

    final drawn = base.copyWith(
      drawingJson: NoteDrawing([
        DrawingPage([
          DrawingStroke(
            color: 0xFF000000,
            width: 3,
            highlighter: false,
            points: [0, 0, 10, 10, 20, 5],
          ),
        ]),
      ]).encode(),
    );
    expect(drawn.kind, NoteKind.drawing);
  });

  test('لمسة واحدة بالغلط على لوحة القلم مش بتتحسب رسم', () {
    DrawingStroke stroke(List<double> pts) => DrawingStroke(
          color: 0xFF000000,
          width: 3,
          highlighter: false,
          points: pts,
        );

    final stray = NoteDrawing([
      DrawingPage([
        stroke([5, 5])
      ]),
    ]);
    expect(stray.isStrayDot, isTrue);
    expect(stray.encode(), '');

    // نقطتين (زي نقط الحروف) أو خط حقيقي = رسم.
    final dots = NoteDrawing([
      DrawingPage([
        stroke([5, 5]),
        stroke([30, 5])
      ]),
    ]);
    expect(dots.encode(), isNotEmpty);

    // ملاحظة قديمة اتحفظ فيها لمسة بالغلط: ما تظهرش كرسم.
    final legacyJson =
        '{"pages":[{"s":[{"c":4278190080,"w":4.5,"p":[100.0,100.0]}]}]}';
    final note =
        UserNote.create('1').copyWith(plainText: 'نص', drawingJson: legacyJson);
    expect(note.hasDrawing, isFalse);
  });

  test('UserNote row roundtrip', () {
    final note = UserNote.create('999').copyWith(
      title: 'عنوان',
      pinned: true,
      color: 3,
    );
    final back = UserNote.fromRow(note.toRow());
    expect(back.id, note.id);
    expect(back.ownerId, '999');
    expect(back.title, 'عنوان');
    expect(back.pinned, isTrue);
    expect(back.color, 3);
  });
}
