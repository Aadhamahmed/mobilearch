import 'note_reminder.dart';
import 'user_note.dart';

/// طريقة تكرار الإشعار على مستوى النظام.
enum NoteAlarmMatch { none, time, weekdayAndTime }

/// إشعار واحد مطلوب جدولته لمنبّه ملاحظة.
class PlannedNoteAlarm {
  const PlannedNoteAlarm({
    required this.note,
    required this.slot,
    required this.fireAt,
    required this.match,
  });

  final UserNote note;

  /// `o` مرة واحدة، `d` يومي، `w1`..`w7` يوم من الأسبوع.
  final String slot;

  /// أول موعد قادم (وبعده بيتكرر حسب [match]).
  final DateTime fireAt;
  final NoteAlarmMatch match;

  bool get repeating => match != NoteAlarmMatch.none;

  String get key => '${note.ownerId}|${note.id}|$slot';
}

/// يحسب الإشعارات المطلوبة لكل الملاحظات اللي ليها منبّه شغّال.
List<PlannedNoteAlarm> planNoteAlarms(Iterable<UserNote> notes, DateTime now) {
  final out = <PlannedNoteAlarm>[];
  for (final note in notes) {
    final r = note.reminder;
    if (r == null || !r.enabled) continue;
    switch (r.repeat) {
      case NoteReminderRepeat.once:
        final at = r.nextFire(now);
        if (at != null) {
          out.add(PlannedNoteAlarm(
            note: note,
            slot: 'o',
            fireAt: at,
            match: NoteAlarmMatch.none,
          ));
        }
      case NoteReminderRepeat.daily:
        final at = r.nextFire(now);
        if (at != null) {
          out.add(PlannedNoteAlarm(
            note: note,
            slot: 'd',
            fireAt: at,
            match: NoteAlarmMatch.time,
          ));
        }
      case NoteReminderRepeat.weekly:
        for (final weekday in r.weekdays) {
          for (var i = 0; i <= 7; i++) {
            final at = DateTime(
              now.year,
              now.month,
              now.day + i,
              r.hour,
              r.minute,
            );
            if (at.weekday == weekday && at.isAfter(now)) {
              out.add(PlannedNoteAlarm(
                note: note,
                slot: 'w$weekday',
                fireAt: at,
                match: NoteAlarmMatch.weekdayAndTime,
              ));
              break;
            }
          }
        }
    }
  }
  out.sort((a, b) => a.fireAt.compareTo(b.fireAt));
  return out;
}

String _clip(String value, int max) {
  final text = value.replaceAll(RegExp(r'\s+'), ' ').trim();
  return text.length <= max ? text : '${text.substring(0, max)}…';
}

/// عنوان إشعار المنبّه.
String noteAlarmTitle(UserNote note) => _clip(note.displayTitle, 80);

/// نص الإشعار: مقتطف من نص الملاحظة (من غير سطر العنوان لو مفيش عنوان).
String noteAlarmBody(UserNote note) {
  final lines = note.plainText
      .split('\n')
      .map((l) => l.trim())
      .where((l) => l.isNotEmpty)
      .toList();
  if (note.title.trim().isEmpty && lines.isNotEmpty) lines.removeAt(0);
  if (lines.isEmpty) return '';
  return _clip(lines.join(' • '), 180);
}
