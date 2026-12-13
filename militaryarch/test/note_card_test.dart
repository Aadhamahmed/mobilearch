import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newmsdcarcheive/core/notes/note_reminder.dart';
import 'package:newmsdcarcheive/core/notes/user_note.dart';
import 'package:newmsdcarcheive/view/widgets/notes/note_card.dart';

void main() {
  test('toggleChecklistLine يقلب المهمة المطلوبة فقط', () {
    final ops = [
      {'insert': 'أول'},
      {
        'insert': '\n',
        'attributes': {'list': 'unchecked'},
      },
      {'insert': 'ثاني'},
      {
        'insert': '\n',
        'attributes': {'list': 'checked'},
      },
    ];
    final note = UserNote.create('1').copyWith(
      plainText: 'أول\nثاني',
      bodyJson: jsonEncode(ops),
    );
    final first = note.toggleChecklistLine(0)!;
    expect(first.previewLines().map((l) => l.list), ['checked', 'checked']);
    final second = first.toggleChecklistLine(1)!;
    expect(second.previewLines().map((l) => l.list), ['checked', 'unchecked']);
    expect(second.previewLines().map((l) => l.text), ['أول', 'ثاني']);
    expect(note.toggleChecklistLine(5), isNull);
  });

  testWidgets('الضغط على مربع المهمة في الكرت يقلب الحالة ولا يفتح الملاحظة',
      (tester) async {
    final ops = [
      {'insert': 'مهمة'},
      {
        'insert': '\n',
        'attributes': {'list': 'unchecked'},
      },
    ];
    final note = UserNote.create('1').copyWith(
      plainText: 'مهمة',
      bodyJson: jsonEncode(ops),
    );
    var opened = 0;
    final toggled = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 290,
              height: 190,
              child: NoteCard(
                note: note,
                compact: false,
                onOpen: () => opened++,
                onMenu: (_) {},
                onToggleCheck: toggled.add,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byIcon(Icons.check_box_outline_blank_rounded));
    await tester.pump();
    expect(toggled, [0]);
    expect(opened, 0);
  });

  testWidgets('كرت الشبكة بنص طويل (ومعاه قائمة) من غير overflow',
      (tester) async {
    final ops = <Map<String, dynamic>>[
      for (var i = 1; i <= 8; i++) ...[
        {'insert': 'سطر رقم $i في الملاحظة'},
        {
          'insert': '\n',
          'attributes': {'list': i.isEven ? 'checked' : 'unchecked'},
        },
      ],
    ];
    final note = UserNote.create('123').copyWith(
      title: 'عنوان',
      plainText:
          [for (var i = 1; i <= 8; i++) 'سطر رقم $i في الملاحظة'].join('\n'),
      bodyJson: jsonEncode(ops),
      drawingJson:
          '{"pages":[{"s":[{"c":4278190080,"w":4.5,"p":[1.0,1.0,50.0,60.0]}]}]}',
      reminder: const NoteReminder(
        hour: 18,
        minute: 30,
        repeat: NoteReminderRepeat.daily,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 290,
                height: 190,
                child: NoteCard(
                  note: note,
                  compact: false,
                  onOpen: () {},
                  onMenu: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('ملاحظة نص + رسم: أيقونتا النص والقلم جنب بعض في أعلى الكرت',
      (tester) async {
    final note = UserNote.create('7').copyWith(
      title: 'عنوان',
      plainText: 'نص',
      bodyJson: jsonEncode([
        {'insert': 'نص\n'},
      ]),
      drawingJson:
          '{"pages":[{"s":[{"c":4278190080,"w":4.5,"p":[1.0,1.0,50.0,60.0]}]}]}',
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: 290,
                height: 190,
                child: NoteCard(
                  note: note,
                  compact: false,
                  onOpen: () {},
                  onMenu: (_) {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final text = tester.getCenter(find.byIcon(Icons.description_rounded));
    final pen = tester.getCenter(find.byIcon(Icons.draw_rounded));
    final title = tester.getCenter(find.text('عنوان'));
    expect((text.dy - pen.dy).abs(), lessThan(1));
    expect((text.dy - title.dy).abs(), lessThan(8));
    expect((text.dx - pen.dx).abs(), lessThan(40));
    expect(find.byIcon(Icons.draw_rounded), findsOneWidget);
  });
}
