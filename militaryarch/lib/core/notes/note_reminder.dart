import 'dart:convert';

/// نوع تكرار منبّه الملاحظة.
enum NoteReminderRepeat { once, daily, weekly }

/// منبّه مربوط بملاحظة: مرة واحدة في تاريخ معيّن، أو يومياً، أو أيام محددة
/// من الأسبوع. كل الحسابات بالتوقيت المحلي للجهاز.
class NoteReminder {
  const NoteReminder({
    this.enabled = true,
    required this.hour,
    required this.minute,
    this.repeat = NoteReminderRepeat.once,
    this.date,
    this.weekdays = const {},
  });

  final bool enabled;
  final int hour;
  final int minute;
  final NoteReminderRepeat repeat;

  /// تاريخ المنبّه في وضع «مرة واحدة» (يُستخدم اليوم/الشهر/السنة فقط).
  final DateTime? date;

  /// أيام الأسبوع لوضع «أيام محددة» بترقيم `DateTime.monday`..`DateTime.sunday`.
  final Set<int> weekdays;

  NoteReminder copyWith({
    bool? enabled,
    int? hour,
    int? minute,
    NoteReminderRepeat? repeat,
    DateTime? date,
    Set<int>? weekdays,
  }) {
    return NoteReminder(
      enabled: enabled ?? this.enabled,
      hour: hour ?? this.hour,
      minute: minute ?? this.minute,
      repeat: repeat ?? this.repeat,
      date: date ?? this.date,
      weekdays: weekdays ?? this.weekdays,
    );
  }

  DateTime _at(DateTime day) =>
      DateTime(day.year, day.month, day.day, hour, minute);

  /// أقرب موعد قادم بعد [now]، أو null لو مفيش (منتهي أو مش مكتمل).
  DateTime? nextFire(DateTime now) {
    if (!enabled) return null;
    switch (repeat) {
      case NoteReminderRepeat.once:
        final d = date;
        if (d == null) return null;
        final at = _at(d);
        return at.isAfter(now) ? at : null;
      case NoteReminderRepeat.daily:
        for (var i = 0; i <= 1; i++) {
          final at = _at(DateTime(now.year, now.month, now.day + i));
          if (at.isAfter(now)) return at;
        }
        return null;
      case NoteReminderRepeat.weekly:
        if (weekdays.isEmpty) return null;
        for (var i = 0; i <= 7; i++) {
          final at = _at(DateTime(now.year, now.month, now.day + i));
          if (weekdays.contains(at.weekday) && at.isAfter(now)) return at;
        }
        return null;
    }
  }

  /// آخر موعد حصل (≤ [now] + [tolerance]) خلال [within] الأخيرة، أو null.
  DateTime? latestFire(
    DateTime now, {
    Duration within = const Duration(minutes: 10),
    Duration tolerance = const Duration(seconds: 1),
  }) {
    if (!enabled) return null;
    final limit = now.add(tolerance);
    final earliest = now.subtract(within);
    DateTime? found;
    switch (repeat) {
      case NoteReminderRepeat.once:
        final d = date;
        if (d == null) return null;
        final at = _at(d);
        if (!at.isAfter(limit)) found = at;
      case NoteReminderRepeat.daily:
        for (var i = 0; i >= -1; i--) {
          final at = _at(DateTime(now.year, now.month, now.day + i));
          if (!at.isAfter(limit)) {
            found = at;
            break;
          }
        }
      case NoteReminderRepeat.weekly:
        if (weekdays.isEmpty) return null;
        for (var i = 0; i >= -7; i--) {
          final at = _at(DateTime(now.year, now.month, now.day + i));
          if (weekdays.contains(at.weekday) && !at.isAfter(limit)) {
            found = at;
            break;
          }
        }
    }
    if (found == null || found.isBefore(earliest)) return null;
    return found;
  }

  /// منبّه «مرة واحدة» فات موعده.
  bool isExpired(DateTime now) =>
      enabled && repeat == NoteReminderRepeat.once && nextFire(now) == null;

  /// الصيغة المستخدمة في إشعار الأندرويد لكل مكوّن في الجدولة.
  String get signature => jsonEncode(toJson());

  Map<String, Object?> toJson() => {
        'on': enabled ? 1 : 0,
        'h': hour,
        'm': minute,
        'r': repeat.name,
        if (date != null) 'd': _dateKey(date!),
        if (weekdays.isNotEmpty) 'w': (weekdays.toList()..sort()),
      };

  static String _dateKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static NoteReminder? tryDecode(String raw) {
    if (raw.trim().isEmpty) return null;
    try {
      final map = jsonDecode(raw);
      if (map is! Map) return null;
      final hour = (map['h'] as num?)?.toInt();
      final minute = (map['m'] as num?)?.toInt();
      if (hour == null || minute == null) return null;
      if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
      final repeat = NoteReminderRepeat.values.firstWhere(
        (r) => r.name == map['r'],
        orElse: () => NoteReminderRepeat.once,
      );
      DateTime? date;
      final d = map['d']?.toString();
      if (d != null) {
        final p = d.split('-');
        if (p.length == 3) {
          final y = int.tryParse(p[0]);
          final m = int.tryParse(p[1]);
          final day = int.tryParse(p[2]);
          if (y != null && m != null && day != null) {
            date = DateTime(y, m, day);
          }
        }
      }
      final weekdays = <int>{
        if (map['w'] is List)
          for (final w in map['w'] as List)
            if (w is num && w >= 1 && w <= 7) w.toInt(),
      };
      return NoteReminder(
        enabled: map['on'] != 0,
        hour: hour,
        minute: minute,
        repeat: repeat,
        date: date,
        weekdays: weekdays,
      );
    } catch (_) {
      return null;
    }
  }

  // ---- نصوص العرض ----

  static const _weekdayNames = <int, String>{
    DateTime.saturday: 'السبت',
    DateTime.sunday: 'الأحد',
    DateTime.monday: 'الاثنين',
    DateTime.tuesday: 'الثلاثاء',
    DateTime.wednesday: 'الأربعاء',
    DateTime.thursday: 'الخميس',
    DateTime.friday: 'الجمعة',
  };

  /// ترتيب الأيام في الواجهة (الأسبوع المصري يبدأ بالسبت).
  static const weekdayOrder = <int>[
    DateTime.saturday,
    DateTime.sunday,
    DateTime.monday,
    DateTime.tuesday,
    DateTime.wednesday,
    DateTime.thursday,
    DateTime.friday,
  ];

  static String weekdayName(int weekday) => _weekdayNames[weekday] ?? '';

  String get timeLabel {
    final isAm = hour < 12;
    final h12 = hour % 12 == 0 ? 12 : hour % 12;
    return '${isAm ? 'ص' : 'م'} ${h12.toString().padLeft(2, '0')}:'
        '${minute.toString().padLeft(2, '0')}';
  }

  String get dateLabel {
    final d = date;
    if (d == null) return '';
    return '${d.day.toString().padLeft(2, '0')}/'
        '${d.month.toString().padLeft(2, '0')}/${d.year}';
  }

  /// وصف مختصر: «يومياً • ص 08:30» أو «السبت، الإثنين • م 06:00».
  String get summary {
    switch (repeat) {
      case NoteReminderRepeat.once:
        return date == null ? timeLabel : '$dateLabel • $timeLabel';
      case NoteReminderRepeat.daily:
        return 'يومياً • $timeLabel';
      case NoteReminderRepeat.weekly:
        final names = [
          for (final w in weekdayOrder)
            if (weekdays.contains(w)) weekdayName(w),
        ];
        return '${names.join('، ')} • $timeLabel';
    }
  }
}
