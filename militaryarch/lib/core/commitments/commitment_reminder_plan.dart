import 'commitment.dart';

enum CommitmentReminderSlot { dayBefore, twoHoursBefore }

/// لحظة إطلاق التذكير محسوبة من موعد الالتزام فقط.
class PlannedCommitmentReminder {
  const PlannedCommitmentReminder({
    required this.commitment,
    required this.slot,
    required this.fireAt,
    required this.commitmentAt,
  });

  final Commitment commitment;
  final CommitmentReminderSlot slot;
  final DateTime fireAt;
  final DateTime commitmentAt;

  String get key {
    final day = commitment.day;
    final date =
        '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
    return '$date|${commitment.commitmentTime.trim()}|${slot.name}|${commitment.title}';
  }
}

const commitmentReminderLeads = <CommitmentReminderSlot, Duration>{
  CommitmentReminderSlot.dayBefore: Duration(hours: 24),
  CommitmentReminderSlot.twoHoursBefore: Duration(hours: 2),
};

const commitmentReminderPopupWindow = Duration(minutes: 3);

/// موعد الالتزام من حقل `commitmentTime` فقط. الفاضي أو غير المقروء يُهمل.
DateTime? commitmentInstant(Commitment item) {
  final text = item.commitmentTime.trim();
  if (text.isEmpty) return null;
  final match = RegExp(r'(\d{1,2})\s*:\s*(\d{2})').firstMatch(text);
  if (match == null) return null;
  var hour = int.parse(match.group(1)!);
  final minute = int.parse(match.group(2)!);
  if (minute > 59 || hour > 23) return null;
  final isPm = text.contains('م');
  final isAm = text.contains('ص');
  if (isPm && hour < 12) hour += 12;
  if (isAm && hour == 12) hour = 0;
  if (hour > 23) return null;
  final day = item.day;
  return DateTime(day.year, day.month, day.day, hour, minute);
}

/// تذكيرات لم تأتِ بعد لدور المستخدم الحالي (`1` مدير، `2` نائب).
List<PlannedCommitmentReminder> planCommitmentReminders({
  required Iterable<Commitment> items,
  required int? role,
  required DateTime now,
}) {
  if (role != 1 && role != 2) return const [];
  final planned = <PlannedCommitmentReminder>[];
  for (final item in items) {
    if (item.roleLevel != role) continue;
    final at = commitmentInstant(item);
    if (at == null) continue;
    for (final entry in commitmentReminderLeads.entries) {
      final fireAt = at.subtract(entry.value);
      if (!fireAt.isAfter(now)) continue;
      planned.add(
        PlannedCommitmentReminder(
          commitment: item,
          slot: entry.key,
          fireAt: fireAt,
          commitmentAt: at,
        ),
      );
    }
  }
  planned.sort((a, b) => a.fireAt.compareTo(b.fireAt));
  return planned;
}

/// تذكير حان وقته والتطبيق مفتوح، خلال نافذة قصيرة بعد الموعد.
List<PlannedCommitmentReminder> dueCommitmentPopups({
  required Iterable<Commitment> items,
  required int? role,
  required DateTime now,
  Set<String> alreadyShown = const {},
  Duration window = commitmentReminderPopupWindow,
}) {
  if (role != 1 && role != 2) return const [];
  final due = <PlannedCommitmentReminder>[];
  for (final item in items) {
    if (item.roleLevel != role) continue;
    final at = commitmentInstant(item);
    if (at == null) continue;
    for (final entry in commitmentReminderLeads.entries) {
      final fireAt = at.subtract(entry.value);
      if (now.isBefore(fireAt)) continue;
      if (now.difference(fireAt) > window) continue;
      final reminder = PlannedCommitmentReminder(
        commitment: item,
        slot: entry.key,
        fireAt: fireAt,
        commitmentAt: at,
      );
      if (alreadyShown.contains(reminder.key)) continue;
      due.add(reminder);
    }
  }
  due.sort((a, b) => a.fireAt.compareTo(b.fireAt));
  return due;
}

const _bidiRlm = '\u200F';
const _bidiRle = '\u202B';
const _bidiPdf = '\u202C';

/// يغلّف النص لفرضه بالكامل باتجاه اليمين لليسار (RTL) ومنع انقلاب
/// الترتيب أو النقطتين الرأسيتين عند وجود نصوص إنجليزية أو أرقام في لوحة الإشعارات.
String _bidiWrapRtl(String text) {
  if (text.isEmpty) return text;
  return '$_bidiRle$_bidiRlm$text$_bidiRlm$_bidiPdf';
}

String commitmentNotificationTitle(CommitmentReminderSlot slot) {
  final raw = switch (slot) {
    CommitmentReminderSlot.dayBefore => 'التزام بعد 24 ساعة',
    CommitmentReminderSlot.twoHoursBefore => 'التزام بعد ساعتين',
  };
  return _bidiWrapRtl(raw);
}

String commitmentNotificationBody(PlannedCommitmentReminder reminder) {
  final title = reminder.commitment.title.replaceAll('\n', ' ').trim();
  final time = reminder.commitment.commitmentTime.replaceAll('\n', ' ').trim();
  final location = reminder.commitment.location.replaceAll('\n', ' ').trim();
  final dress = reminder.commitment.dressCode.replaceAll('\n', ' ').trim();

  final detailsList = [
    if (time.isNotEmpty) 'توقيت الالتزام$_bidiRlm $time',
    if (location.isNotEmpty) 'المكان:$_bidiRlm $location',
    if (dress.isNotEmpty) 'الزي:$_bidiRlm $dress',
  ];

  final details = detailsList.isEmpty
      ? ''
      : _bidiWrapRtl(detailsList.join('$_bidiRlm - $_bidiRlm'));

  final wrappedTitle = title.isEmpty ? '' : _bidiWrapRtl(title);

  if (wrappedTitle.isNotEmpty && details.isNotEmpty) {
    return '$wrappedTitle\n$details';
  }
  if (wrappedTitle.isNotEmpty) return wrappedTitle;
  return details;
}

String commitmentNotificationCollapsedBody(PlannedCommitmentReminder reminder) {
  final title = reminder.commitment.title.replaceAll('\n', ' ').trim();
  final location = reminder.commitment.location.replaceAll('\n', ' ').trim();

  if (title.isEmpty && location.isEmpty) return '';
  if (location.isEmpty) return _bidiWrapRtl(title);
  if (title.isEmpty) {
    return _bidiWrapRtl('المكان:$_bidiRlm $location');
  }

  // يضمن اتجاه القراءة العربي الصحيح: [عنوان الالتزام] - المكان: [اسم المكان]
  return _bidiWrapRtl('$title$_bidiRlm - $_bidiRlmالمكان:$_bidiRlm $location');
}



