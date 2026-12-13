import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/notes/note_reminder.dart';
import 'package:newmsdcarcheive/view/widgets/notes/note_time_wheel.dart';

/// نتيجة نافذة المنبّه: [reminder] = null معناها «احذف المنبّه».
class NoteReminderResult {
  const NoteReminderResult(this.reminder);

  final NoteReminder? reminder;
}

/// يفتح نافذة ضبط منبّه الملاحظة. يرجّع null لو المستخدم لغى من غير تغيير.
Future<NoteReminderResult?> showNoteReminderDialog(
  BuildContext context, {
  NoteReminder? current,
}) {
  return showDialog<NoteReminderResult>(
    context: context,
    builder: (_) => Directionality(
      textDirection: TextDirection.rtl,
      child: _NoteReminderDialog(current: current),
    ),
  );
}

class _NoteReminderDialog extends StatefulWidget {
  const _NoteReminderDialog({this.current});

  final NoteReminder? current;

  @override
  State<_NoteReminderDialog> createState() => _NoteReminderDialogState();
}

class _NoteReminderDialogState extends State<_NoteReminderDialog> {
  static const _accent = Color(0xFF0D91E8);

  late TimeOfDay _time;
  late NoteReminderRepeat _repeat;
  late DateTime _date;
  late Set<int> _weekdays;

  @override
  void initState() {
    super.initState();
    final c = widget.current;
    final now = DateTime.now();
    if (c != null) {
      _time = TimeOfDay(hour: c.hour, minute: c.minute);
      _repeat = c.repeat;
      _date = c.date ?? DateTime(now.year, now.month, now.day);
      _weekdays = {...c.weekdays};
    } else {
      // الافتراضي: أول ساعة كاملة جاية.
      final next = DateTime(now.year, now.month, now.day, now.hour + 1);
      _time = TimeOfDay(hour: next.hour, minute: 0);
      _repeat = NoteReminderRepeat.once;
      _date = DateTime(next.year, next.month, next.day);
      _weekdays = {};
    }
  }

  NoteReminder get _draft => NoteReminder(
        hour: _time.hour,
        minute: _time.minute,
        repeat: _repeat,
        date: _repeat == NoteReminderRepeat.once ? _date : null,
        weekdays: _repeat == NoteReminderRepeat.weekly ? _weekdays : const {},
      );

  DateTime? get _next => _draft.nextFire(DateTime.now());

  String? get _error {
    switch (_repeat) {
      case NoteReminderRepeat.once:
        return _next == null
            ? 'هذا الموعد انتهى، اختر وقتاً أو تاريخاً قادماً'
            : null;
      case NoteReminderRepeat.daily:
        return null;
      case NoteReminderRepeat.weekly:
        return _weekdays.isEmpty ? 'اختر يوماً واحداً على الأقل' : null;
    }
  }

  Future<void> _pickDate() async {
    final today = DateTime.now();
    final first = DateTime(today.year, today.month, today.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _date.isBefore(first) ? first : _date,
      firstDate: first,
      lastDate: DateTime(today.year + 5, today.month, today.day),
    );
    if (picked != null) setState(() => _date = picked);
  }

  String _nextLabel(DateTime at) {
    final r = NoteReminder(hour: at.hour, minute: at.minute);
    final d = '${at.day.toString().padLeft(2, '0')}/'
        '${at.month.toString().padLeft(2, '0')}/${at.year}';
    return '${NoteReminder.weekdayName(at.weekday)} $d • ${r.timeLabel}';
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? Colors.white70 : const Color(0xFF475569);
    final fill = isDark ? const Color(0xFF123B52) : const Color(0xFFF4F7FB);
    final error = _error;
    final next = _next;

    Widget chipButton(IconData icon, String label, VoidCallback onTap) {
      return InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _accent.withValues(alpha: 0.5)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: _accent),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.alarm_rounded, color: _accent),
          SizedBox(width: 10),
          Text('منبّه الملاحظة'),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('الوقت', style: TextStyle(color: muted, fontSize: 13)),
              const SizedBox(height: 6),
              Center(
                child: NoteTimeWheel(
                  initial: _time,
                  onChanged: (t) => setState(() => _time = t),
                ),
              ),
              const SizedBox(height: 16),
              Text('التكرار', style: TextStyle(color: muted, fontSize: 13)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  for (final entry in const {
                    NoteReminderRepeat.once: 'مرة واحدة',
                    NoteReminderRepeat.daily: 'يومياً',
                    NoteReminderRepeat.weekly: 'أيام محددة',
                  }.entries)
                    ChoiceChip(
                      label: Text(entry.value),
                      selected: _repeat == entry.key,
                      onSelected: (_) => setState(() => _repeat = entry.key),
                    ),
                ],
              ),
              if (_repeat == NoteReminderRepeat.once) ...[
                const SizedBox(height: 16),
                Text('التاريخ', style: TextStyle(color: muted, fontSize: 13)),
                const SizedBox(height: 6),
                chipButton(
                  Icons.calendar_today_rounded,
                  NoteReminder(hour: 0, minute: 0, date: _date).dateLabel,
                  _pickDate,
                ),
              ],
              if (_repeat == NoteReminderRepeat.weekly) ...[
                const SizedBox(height: 16),
                Text('الأيام', style: TextStyle(color: muted, fontSize: 13)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    for (final w in NoteReminder.weekdayOrder)
                      FilterChip(
                        label: Text(NoteReminder.weekdayName(w)),
                        selected: _weekdays.contains(w),
                        onSelected: (on) => setState(() {
                          on ? _weekdays.add(w) : _weekdays.remove(w);
                        }),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              if (error != null)
                Text(
                  error,
                  style: const TextStyle(
                    color: Color(0xFFDC2626),
                    fontWeight: FontWeight.w700,
                  ),
                )
              else if (next != null)
                Text(
                  'أقرب تنبيه: ${_nextLabel(next)}',
                  style: TextStyle(color: muted, fontWeight: FontWeight.w700),
                ),
            ],
          ),
        ),
      ),
      actions: [
        if (widget.current != null)
          TextButton(
            onPressed: () =>
                Navigator.pop(context, const NoteReminderResult(null)),
            style: TextButton.styleFrom(
              foregroundColor: const Color(0xFFDC2626),
            ),
            child: const Text('حذف المنبّه'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          onPressed: error != null
              ? null
              : () => Navigator.pop(context, NoteReminderResult(_draft)),
          child: const Text('تفعيل المنبّه'),
        ),
      ],
    );
  }
}
