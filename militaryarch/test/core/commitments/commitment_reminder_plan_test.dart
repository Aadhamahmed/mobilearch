import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newmsdcarcheive/core/commitments/commitment.dart';
import 'package:newmsdcarcheive/core/commitments/commitment_reminder_plan.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

Commitment _item({
  required int role,
  String commitmentTime = '10:30',
  String presenceTime = '09:00',
  String title = 'اجتماع متابعة',
  DateTime? day,
}) {
  return Commitment(
    day: day ?? DateTime(2026, 11, 5),
    title: title,
    start: const TimeOfDay(hour: 9, minute: 0),
    end: const TimeOfDay(hour: 9, minute: 0),
    kind: CommitmentKind.highLevel,
    commitmentTime: commitmentTime,
    presenceTime: presenceTime,
    roleLevel: role,
    location: 'قاعة المؤتمرات',
  );
}

void main() {
  final now = DateTime(2026, 11, 3, 9);

  test('schedules 24h and 2h from commitment time for the viewer role only', () {
    final planned = planCommitmentReminders(
      items: [
        _item(role: 1),
        _item(role: 2, title: 'اجتماع النائب'),
        _item(role: 1, commitmentTime: '', title: 'بدون ساعة'),
      ],
      role: 1,
      now: now,
    );

    expect(planned, hasLength(2));
    expect(planned.map((item) => item.slot).toList(), [
      CommitmentReminderSlot.dayBefore,
      CommitmentReminderSlot.twoHoursBefore,
    ]);
    expect(planned.first.fireAt, DateTime(2026, 11, 4, 10, 30));
    expect(planned.last.fireAt, DateTime(2026, 11, 5, 8, 30));
    expect(planned.every((item) => item.commitment.title == 'اجتماع متابعة'), isTrue);
  });

  test('skips a lead that is already in the past', () {
    final planned = planCommitmentReminders(
      items: [_item(role: 1)],
      role: 1,
      now: DateTime(2026, 11, 4, 11),
    );

    expect(planned, hasLength(1));
    expect(planned.single.slot, CommitmentReminderSlot.twoHoursBefore);
  });

  test('ignores presence time when commitment time is empty', () {
    final planned = planCommitmentReminders(
      items: [_item(role: 1, commitmentTime: '')],
      role: 1,
      now: now,
    );

    expect(planned, isEmpty);
    expect(
      commitmentInstant(_item(role: 1, commitmentTime: '10:30 م')),
      DateTime(2026, 11, 5, 22, 30),
    );
  });

  test('does not plan reminders for other roles or unknown viewers', () {
    expect(
      planCommitmentReminders(items: [_item(role: 3)], role: 1, now: now),
      isEmpty,
    );
    expect(
      planCommitmentReminders(items: [_item(role: 1)], role: null, now: now),
      isEmpty,
    );
  });

  test('popup is due only inside the short window and once', () {
    final item = _item(role: 2);
    final fireAt = DateTime(2026, 11, 4, 10, 30);

    expect(
      dueCommitmentPopups(
        items: [item],
        role: 2,
        now: fireAt.subtract(const Duration(seconds: 1)),
      ),
      isEmpty,
    );

    final due = dueCommitmentPopups(
      items: [item],
      role: 2,
      now: fireAt.add(const Duration(minutes: 1)),
    );
    expect(due, hasLength(1));
    expect(due.single.slot, CommitmentReminderSlot.dayBefore);

    expect(
      dueCommitmentPopups(
        items: [item],
        role: 2,
        now: fireAt.add(const Duration(minutes: 1)),
        alreadyShown: {due.single.key},
      ),
      isEmpty,
    );

    expect(
      dueCommitmentPopups(
        items: [item],
        role: 2,
        now: fireAt.add(const Duration(minutes: 4)),
      ),
      isEmpty,
    );
  });

  group('commitmentNotificationBody and title formatting', () {
    test('formats two lines with title, time, location and dress code', () {
      final reminder = PlannedCommitmentReminder(
        commitment: Commitment(
          day: DateTime(2026, 11, 5),
          title: 'اجتماع التخطيط السنوي',
          start: const TimeOfDay(hour: 12, minute: 14),
          end: const TimeOfDay(hour: 13, minute: 0),
          kind: CommitmentKind.highLevel,
          commitmentTime: '12:14',
          location: 'النادي العام',
          dressCode: 'مدني كامل',
        ),
        slot: CommitmentReminderSlot.twoHoursBefore,
        fireAt: DateTime(2026, 11, 5, 10, 14),
        commitmentAt: DateTime(2026, 11, 5, 12, 14),
      );

      expect(
        commitmentNotificationTitle(reminder.slot),
        contains('التزام بعد ساعتين'),
      );
      expect(
        commitmentNotificationBody(reminder),
        contains('اجتماع التخطيط السنوي'),
      );
      expect(
        commitmentNotificationBody(reminder),
        contains('توقيت الالتزام'),
      );
      expect(
        commitmentNotificationBody(reminder),
        contains('المكان:'),
      );
      expect(
        commitmentNotificationBody(reminder),
        contains('الزي:'),
      );
    });

    test('omits dress code when empty', () {
      final reminder = PlannedCommitmentReminder(
        commitment: Commitment(
          day: DateTime(2026, 11, 5),
          title: 'طابور الصباح',
          start: const TimeOfDay(hour: 7, minute: 30),
          end: const TimeOfDay(hour: 8, minute: 0),
          kind: CommitmentKind.highLevel,
          commitmentTime: '07:30',
          location: 'أرض الطابور',
          dressCode: '',
        ),
        slot: CommitmentReminderSlot.dayBefore,
        fireAt: DateTime(2026, 11, 4, 7, 30),
        commitmentAt: DateTime(2026, 11, 5, 7, 30),
      );

      expect(
        commitmentNotificationTitle(reminder.slot),
        contains('التزام بعد 24 ساعة'),
      );
      expect(
        commitmentNotificationBody(reminder),
        contains('طابور الصباح'),
      );
      expect(
        commitmentNotificationBody(reminder),
        contains('المكان:'),
      );
      expect(
        commitmentNotificationBody(reminder),
        isNot(contains('الزي:')),
      );
    });

    test('omits location when empty but shows dress code', () {
      final reminder = PlannedCommitmentReminder(
        commitment: Commitment(
          day: DateTime(2026, 11, 5),
          title: 'لقاء عبر الفيديو',
          start: const TimeOfDay(hour: 14, minute: 0),
          end: const TimeOfDay(hour: 15, minute: 0),
          kind: CommitmentKind.highLevel,
          commitmentTime: '14:00',
          location: '',
          dressCode: 'رسمي',
        ),
        slot: CommitmentReminderSlot.twoHoursBefore,
        fireAt: DateTime(2026, 11, 5, 12, 0),
        commitmentAt: DateTime(2026, 11, 5, 14, 0),
      );

      expect(
        commitmentNotificationBody(reminder),
        contains('الزي:'),
      );
      expect(
        commitmentNotificationBody(reminder),
        isNot(contains('المكان:')),
      );
    });

    test('shows only title and time when location and dress are empty', () {
      final reminder = PlannedCommitmentReminder(
        commitment: Commitment(
          day: DateTime(2026, 11, 5),
          title: 'مكالمة هاتفية',
          start: const TimeOfDay(hour: 11, minute: 0),
          end: const TimeOfDay(hour: 11, minute: 30),
          kind: CommitmentKind.highLevel,
          commitmentTime: '11:00',
          location: '',
          dressCode: '',
        ),
        slot: CommitmentReminderSlot.twoHoursBefore,
        fireAt: DateTime(2026, 11, 5, 9, 0),
        commitmentAt: DateTime(2026, 11, 5, 11, 0),
      );

      expect(
        commitmentNotificationBody(reminder),
        contains('مكالمة هاتفية'),
      );
      expect(
        commitmentNotificationBody(reminder),
        contains('توقيت الالتزام'),
      );
      expect(
        commitmentNotificationBody(reminder),
        isNot(contains('المكان:')),
      );
      expect(
        commitmentNotificationBody(reminder),
        isNot(contains('الزي:')),
      );
    });

    test('collapsed body starts with RTL embedding and orders title then location', () {
      final reminder = PlannedCommitmentReminder(
        commitment: Commitment(
          day: DateTime(2026, 11, 5),
          title: 'ttttttt',
          start: const TimeOfDay(hour: 13, minute: 8),
          end: const TimeOfDay(hour: 14, minute: 0),
          kind: CommitmentKind.highLevel,
          commitmentTime: '13:08',
          location: 'fdcf',
          dressCode: 'زيتي',
        ),
        slot: CommitmentReminderSlot.twoHoursBefore,
        fireAt: DateTime(2026, 11, 5, 11, 8),
        commitmentAt: DateTime(2026, 11, 5, 13, 8),
      );

      final collapsed = commitmentNotificationCollapsedBody(reminder);
      // \u202B (RLE) and \u200F (RLM) must precede the text to force RTL on English/numbers
      expect(collapsed.startsWith('\u202B\u200F'), isTrue);
      expect(collapsed.endsWith('\u200F\u202C'), isTrue);
      // Title must come before location in the RTL string
      final titleIndex = collapsed.indexOf('ttttttt');
      final locIndex = collapsed.indexOf('fdcf');
      expect(titleIndex, isNonNegative);
      expect(locIndex, isNonNegative);
      expect(titleIndex < locIndex, isTrue);
      // Colon must be isolated with RLM so it never flips to :المكان
      expect(collapsed, contains('المكان:\u200F fdcf'));
    });

    test('collapsed body shows only title when location is empty', () {
      final reminder = PlannedCommitmentReminder(
        commitment: Commitment(
          day: DateTime(2026, 11, 5),
          title: 'مراجعة أمنية',
          start: const TimeOfDay(hour: 10, minute: 0),
          end: const TimeOfDay(hour: 10, minute: 30),
          kind: CommitmentKind.highLevel,
          commitmentTime: '10:00',
          location: '',
          dressCode: 'مدني',
        ),
        slot: CommitmentReminderSlot.dayBefore,
        fireAt: DateTime(2026, 11, 4, 10, 0),
        commitmentAt: DateTime(2026, 11, 5, 10, 0),
      );

      final collapsed = commitmentNotificationCollapsedBody(reminder);
      expect(collapsed.startsWith('\u202B\u200F'), isTrue);
      expect(collapsed, contains('مراجعة أمنية'));
      expect(collapsed, isNot(contains('المكان:')));
    });

    test('TZDateTime conversion preserves millisecond instant', () {
      tzdata.initializeTimeZones();
      final localDt = DateTime(2026, 11, 4, 10, 0);
      final whenUtc = tz.TZDateTime.from(localDt, tz.UTC);
      expect(whenUtc.millisecondsSinceEpoch, equals(localDt.millisecondsSinceEpoch));
    });
  });
}
