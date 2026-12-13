import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newmsdcarcheive/core/notes/note_reminder.dart';
import 'package:newmsdcarcheive/core/notes/note_reminder_plan.dart';
import 'package:newmsdcarcheive/core/notes/user_note.dart';
import 'package:newmsdcarcheive/view/widgets/notes/note_reminder_dialog.dart';
import 'package:newmsdcarcheive/view/widgets/notes/note_time_wheel.dart';

void main() {
  // الأربعاء 2027-03-10 الساعة 10:00
  final now = DateTime(2027, 3, 10, 10, 0);

  group('NoteReminder.nextFire', () {
    test('مرة واحدة: في المستقبل بس', () {
      final future = NoteReminder(
        hour: 12,
        minute: 30,
        date: DateTime(2027, 3, 10),
      );
      expect(future.nextFire(now), DateTime(2027, 3, 10, 12, 30));

      final past = NoteReminder(
        hour: 9,
        minute: 0,
        date: DateTime(2027, 3, 10),
      );
      expect(past.nextFire(now), isNull);
      expect(past.isExpired(now), isTrue);
    });

    test('يومي: النهارده لو لسه، وإلا بكرة', () {
      const later = NoteReminder(
        hour: 18,
        minute: 0,
        repeat: NoteReminderRepeat.daily,
      );
      expect(later.nextFire(now), DateTime(2027, 3, 10, 18));

      const earlier = NoteReminder(
        hour: 8,
        minute: 0,
        repeat: NoteReminderRepeat.daily,
      );
      expect(earlier.nextFire(now), DateTime(2027, 3, 11, 8));
    });

    test('أيام محددة: أقرب يوم مطابق', () {
      // الأربعاء 10:00 → السبت (6) و الاثنين (1)
      const r = NoteReminder(
        hour: 9,
        minute: 0,
        repeat: NoteReminderRepeat.weekly,
        weekdays: {DateTime.saturday, DateTime.monday},
      );
      expect(r.nextFire(now), DateTime(2027, 3, 13, 9));
      expect(
        const NoteReminder(
          hour: 9,
          minute: 0,
          repeat: NoteReminderRepeat.weekly,
        ).nextFire(now),
        isNull,
      );
    });

    test('المنبّه المعطّل ملوش موعد', () {
      const r = NoteReminder(
        enabled: false,
        hour: 18,
        minute: 0,
        repeat: NoteReminderRepeat.daily,
      );
      expect(r.nextFire(now), isNull);
    });
  });

  group('NoteReminder.latestFire', () {
    test('بيلقط الموعد اللي لسه فايت من دقايق', () {
      const r = NoteReminder(
        hour: 9,
        minute: 58,
        repeat: NoteReminderRepeat.daily,
      );
      expect(r.latestFire(now), DateTime(2027, 3, 10, 9, 58));
      expect(r.latestFire(now, within: const Duration(minutes: 1)), isNull);
    });

    test('مبيرجعش موعد لسه جاي', () {
      const r = NoteReminder(
        hour: 10,
        minute: 30,
        repeat: NoteReminderRepeat.daily,
      );
      expect(r.latestFire(now), isNull);
    });
  });

  test('الحفظ والقراءة من JSON ومن UserNote', () {
    final reminder = NoteReminder(
      hour: 7,
      minute: 5,
      repeat: NoteReminderRepeat.weekly,
      weekdays: const {DateTime.sunday, DateTime.thursday},
      date: DateTime(2027, 3, 10),
    );
    final note = UserNote.create('1').copyWith(title: 'x', reminder: reminder);
    final restored = UserNote.fromRow(note.toRow());
    expect(restored.reminder?.signature, reminder.signature);
    expect(restored.reminder?.weekdays, {DateTime.sunday, DateTime.thursday});

    final cleared = note.copyWith(clearReminder: true);
    expect(UserNote.fromRow(cleared.toRow()).reminder, isNull);
    expect(NoteReminder.tryDecode('garbage'), isNull);
  });

  test('الوصف المختصر', () {
    expect(
      const NoteReminder(
        hour: 8,
        minute: 30,
        repeat: NoteReminderRepeat.daily,
      ).summary,
      'يومياً • ص 08:30',
    );
    expect(
      const NoteReminder(
        hour: 18,
        minute: 0,
        repeat: NoteReminderRepeat.weekly,
        weekdays: {DateTime.monday, DateTime.saturday},
      ).summary,
      'السبت، الاثنين • م 06:00',
    );
  });

  group('planNoteAlarms', () {
    UserNote note(String id, NoteReminder? r, {String title = 'مهمة'}) =>
        UserNote.create('1').copyWith(title: title, reminder: r);

    test('كل نوع بيطلع إشعاراته', () {
      final plan = planNoteAlarms([
        note(
          'a',
          NoteReminder(hour: 12, minute: 0, date: DateTime(2027, 3, 10)),
        ),
        note(
          'b',
          const NoteReminder(
            hour: 18,
            minute: 0,
            repeat: NoteReminderRepeat.daily,
          ),
        ),
        note(
          'c',
          const NoteReminder(
            hour: 9,
            minute: 0,
            repeat: NoteReminderRepeat.weekly,
            weekdays: {DateTime.monday, DateTime.saturday},
          ),
        ),
        note('d', null),
        note(
          'e',
          NoteReminder(hour: 9, minute: 0, date: DateTime(2027, 3, 10)),
        ),
      ], now);
      expect(plan.length, 4); // مرة + يومي + يومين أسبوعي (الفايت متجاهل)
      expect(
        plan.map((p) => p.match).toSet(),
        {
          NoteAlarmMatch.none,
          NoteAlarmMatch.time,
          NoteAlarmMatch.weekdayAndTime,
        },
      );
      expect(plan.first.fireAt, DateTime(2027, 3, 10, 12));
      expect(plan.where((p) => p.repeating).length, 3);
    });

    test('نص الإشعار من الملاحظة', () {
      final n = UserNote.create('1').copyWith(
        title: 'اجتماع',
        plainText: 'تحضير الملف\nمراجعة الأرقام',
      );
      expect(noteAlarmTitle(n), 'اجتماع');
      expect(noteAlarmBody(n), 'تحضير الملف • مراجعة الأرقام');
      final bare = UserNote.create('1').copyWith(title: 'فاضية');
      expect(noteAlarmBody(bare), '');
    });
  });

  test('صوت التك: ملف WAV سليم', () {
    final wav = buildTickWav();
    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    expect(wav.length, greaterThan(1000));
    expect(wav.length.isEven, isTrue);
  });

  testWidgets('بكرة الوقت: اللف بيغيّر الدقيقة والفترة', (tester) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    TimeOfDay? latest;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: NoteTimeWheel(
              initial: const TimeOfDay(hour: 9, minute: 0),
              onChanged: (t) => latest = t,
            ),
          ),
        ),
      ),
    );

    await tester.drag(
      find.byKey(const ValueKey('wheel-minute')),
      const Offset(0, -46 * 5),
    );
    await tester.pumpAndSettle();
    expect(latest, const TimeOfDay(hour: 9, minute: 5));

    await tester.drag(
      find.byKey(const ValueKey('wheel-period')),
      const Offset(0, -46),
    );
    await tester.pumpAndSettle();
    expect(latest, const TimeOfDay(hour: 21, minute: 5));
  });

  testWidgets('نافذة المنبّه: افتراضي مرة واحدة وتحفظ منبّه صالح', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    NoteReminderResult? result;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar'), Locale('en')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async =>
                    result = await showNoteReminderDialog(context),
                child: const Text('فتح'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();

    expect(find.text('منبّه الملاحظة'), findsOneWidget);
    expect(find.text('حذف المنبّه'), findsNothing);

    // «أيام محددة» بدون أيام → التفعيل معطّل.
    await tester.tap(find.text('أيام محددة'));
    await tester.pumpAndSettle();
    expect(find.text('اختر يوماً واحداً على الأقل'), findsOneWidget);
    final disabled = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'تفعيل المنبّه'),
    );
    expect(disabled.onPressed, isNull);

    await tester.tap(find.text('السبت'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('تفعيل المنبّه'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.reminder!.repeat, NoteReminderRepeat.weekly);
    expect(result!.reminder!.weekdays, {DateTime.saturday});
  });
}
