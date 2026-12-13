import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/notes/note_reminder.dart';
import 'package:newmsdcarcheive/core/notes/user_note.dart';
import 'package:newmsdcarcheive/view/widgets/notes/note_drawing_board.dart';

/// ألوان الكروت المتاحة (الفهرس 0 = لون افتراضي حسب نوع الملاحظة).
const List<Color?> kNoteAccents = [
  null,
  Color(0xFF3B82F6),
  Color(0xFF22C55E),
  Color(0xFFEAB308),
  Color(0xFFEC4899),
  Color(0xFF8B5CF6),
  Color(0xFFF97316),
];

enum NoteMenuAction { pin, color, delete }

({IconData icon, Color color}) _kindStyle(NoteKind kind) {
  switch (kind) {
    case NoteKind.checklist:
      return (icon: Icons.checklist_rounded, color: const Color(0xFF16A34A));
    case NoteKind.drawing:
      return (icon: Icons.draw_rounded, color: const Color(0xFFDB2777));
    case NoteKind.text:
      return (icon: Icons.description_rounded, color: const Color(0xFF2563EB));
  }
}

String formatNoteDate(DateTime d) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${d.year}/${two(d.month)}/${two(d.day)}';
}

/// كرت ملاحظة في الشبكة أو القائمة.
class NoteCard extends StatelessWidget {
  const NoteCard({
    super.key,
    required this.note,
    required this.compact,
    required this.onOpen,
    required this.onMenu,
    this.onToggleCheck,
  });

  final UserNote note;
  final bool compact;
  final VoidCallback onOpen;
  final ValueChanged<NoteMenuAction> onMenu;

  /// يُستدعى عند الضغط على مربع مهمة في المعاينة (رقم السطر في [UserNote.previewLines]).
  final ValueChanged<int>? onToggleCheck;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final kind = note.kind;
    final style = _kindStyle(kind);
    final chosen = note.color > 0 && note.color < kNoteAccents.length
        ? kNoteAccents[note.color]
        : null;
    final accent = chosen ?? style.color;
    final base = isDark ? const Color(0xFF123B52) : Colors.white;
    final tint = chosen == null ? 0.04 : (isDark ? 0.22 : 0.12);
    final bg = Color.alphaBlend(accent.withValues(alpha: tint), base);
    final borderColor = chosen == null
        ? (isDark ? const Color(0xFF2A4559) : const Color(0xFFE2E8F0))
        : accent.withValues(alpha: 0.45);
    final titleColor = isDark ? Colors.white : const Color(0xFF1E293B);
    final bodyColor = isDark ? Colors.white70 : const Color(0xFF475569);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onOpen,
        child: Ink(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: borderColor, width: 1.2),
          ),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
          child: compact
              ? _compactBody(style, accent, titleColor, bodyColor)
              : _gridBody(style, accent, titleColor, bodyColor),
        ),
      ),
    );
  }

  Widget _header(
    ({IconData icon, Color color}) style,
    Color accent,
    Color titleColor,
  ) {
    return Row(
      children: [
        Expanded(
          child: Text(
            note.displayTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: titleColor,
            ),
          ),
        ),
        if (note.pinned) ...[
          const SizedBox(width: 6),
          Icon(Icons.push_pin_rounded, size: 17, color: accent),
        ],
        const SizedBox(width: 8),
        Icon(style.icon, size: 22, color: accent),
        // ملاحظة فيها نص ورسم بالقلم: أيقونة الرسم بجانب أيقونة النص.
        if (note.hasText && note.hasDrawing) ...[
          const SizedBox(width: 6),
          Icon(Icons.draw_rounded, size: 22, color: accent),
        ],
      ],
    );
  }

  /// الفوتر (من اليمين لليسار): أيقونة التاريخ ثم التاريخ، وزر القائمة على اليسار.
  Widget _footer(Color bodyColor) {
    return Row(
      children: [
        Icon(Icons.calendar_today_rounded, size: 13, color: bodyColor),
        const SizedBox(width: 4),
        Text(
          formatNoteDate(note.updatedDate),
          style: TextStyle(fontSize: 12, color: bodyColor),
        ),
        if (note.reminder != null) ...[
          const SizedBox(width: 8),
          _reminderBadge(note.reminder!, bodyColor),
        ],
        const Spacer(),
        _menu(bodyColor),
      ],
    );
  }

  /// علامة المنبّه: ملوّنة لو شغّال، وباهتة لو منبّه «مرة واحدة» فات.
  Widget _reminderBadge(NoteReminder reminder, Color bodyColor) {
    final expired = reminder.isExpired(DateTime.now());
    // كرت الشبكة ضيّق فنكتفي بالأيقونة (الوقت في التلميح)، والقائمة تعرض الوقت.
    final showTime = compact;
    return Tooltip(
      message: expired
          ? 'منبّه منتهي • ${reminder.summary}'
          : 'منبّه • ${reminder.summary}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: expired ? const Color(0xFF94A3B8) : const Color(0xFF0D91E8),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              expired ? Icons.alarm_off_rounded : Icons.alarm_on_rounded,
              size: 16,
              color: Colors.white,
            ),
            if (showTime) ...[
              const SizedBox(width: 4),
              Text(
                reminder.timeLabel,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _menu(Color color) {
    return PopupMenuButton<NoteMenuAction>(
      tooltip: 'خيارات',
      padding: EdgeInsets.zero,
      iconSize: 22,
      style: IconButton.styleFrom(
        minimumSize: const Size(30, 30),
        maximumSize: const Size(30, 30),
        padding: EdgeInsets.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: Icon(Icons.more_horiz_rounded, color: color),
      onSelected: onMenu,
      itemBuilder: (_) => [
        PopupMenuItem(
          value: NoteMenuAction.pin,
          child: Row(
            children: [
              Icon(
                note.pinned ? Icons.push_pin_outlined : Icons.push_pin_rounded,
                size: 19,
              ),
              const SizedBox(width: 10),
              Text(note.pinned ? 'إلغاء التثبيت' : 'تثبيت في البداية'),
            ],
          ),
        ),
        const PopupMenuItem(
          value: NoteMenuAction.color,
          child: Row(
            children: [
              Icon(Icons.palette_outlined, size: 19),
              SizedBox(width: 10),
              Text('لون الكرت'),
            ],
          ),
        ),
        const PopupMenuItem(
          value: NoteMenuAction.delete,
          child: Row(
            children: [
              Icon(Icons.delete_outline_rounded,
                  size: 19, color: Color(0xFFDC2626)),
              SizedBox(width: 10),
              Text('حذف', style: TextStyle(color: Color(0xFFDC2626))),
            ],
          ),
        ),
      ],
    );
  }

  Widget _gridBody(
    ({IconData icon, Color color}) style,
    Color accent,
    Color titleColor,
    Color bodyColor,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(style, accent, titleColor),
        const SizedBox(height: 8),
        Expanded(child: _preview(bodyColor, accent)),
        _footer(bodyColor),
      ],
    );
  }

  Widget _preview(Color bodyColor, Color accent) {
    if (note.kind == NoteKind.drawing) {
      return NoteDrawingThumbnail(
          drawing: NoteDrawing.decode(note.drawingJson));
    }
    final allLines = note.previewLines(maxLines: 8);
    if (allLines.isEmpty) {
      return Align(
        alignment: AlignmentDirectional.topStart,
        child: Text(
          note.hasDrawing ? 'ملاحظة مكتوبة بالقلم' : 'ملاحظة فارغة',
          style: TextStyle(fontSize: 13, color: bodyColor),
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        // عدد الأسطر اللي تسعها المساحة المتاحة فعلاً (السطر ≈ 21 بكسل).
        final fit = constraints.maxHeight.isFinite
            ? (constraints.maxHeight / 21).floor().clamp(1, allLines.length)
            : allLines.length;
        final lines = allLines.take(fit);
        var order = 0;
        var lineIndex = -1;
        return ClipRect(
          child: SingleChildScrollView(
            physics: const NeverScrollableScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final line in lines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: _previewLine(
                      line,
                      ++order,
                      ++lineIndex,
                      bodyColor,
                      accent,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _previewLine(
    NotePreviewLine line,
    int order,
    int lineIndex,
    Color bodyColor,
    Color accent,
  ) {
    final checked = line.list == 'checked';
    Widget? marker;
    switch (line.list) {
      case 'checked':
        marker = Icon(Icons.check_box_rounded, size: 16, color: accent);
      case 'unchecked':
        marker = Icon(Icons.check_box_outline_blank_rounded,
            size: 16, color: bodyColor);
      case 'bullet':
        marker = Text('•', style: TextStyle(fontSize: 14, color: bodyColor));
      case 'ordered':
        marker =
            Text('$order.', style: TextStyle(fontSize: 12, color: bodyColor));
    }
    final toggle = onToggleCheck;
    if (marker != null && toggle != null && line.list != null) {
      final isCheck = line.list == 'checked' || line.list == 'unchecked';
      if (isCheck) {
        final box = marker;
        // مساحة ضغط أكبر من المربع نفسه، وبتمنع فتح الملاحظة.
        marker = GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => toggle(lineIndex),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            child: box,
          ),
        );
      }
    }
    return Row(
      children: [
        if (marker != null) ...[marker, const SizedBox(width: 2)],
        Expanded(
          child: Text(
            line.text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              height: 1.3,
              color: bodyColor,
              decoration: checked ? TextDecoration.lineThrough : null,
            ),
          ),
        ),
      ],
    );
  }

  Widget _compactBody(
    ({IconData icon, Color color}) style,
    Color accent,
    Color titleColor,
    Color bodyColor,
  ) {
    final firstLine = note.previewLines(maxLines: 1);
    final subtitle = firstLine.isNotEmpty
        ? firstLine.first.text
        : (note.hasDrawing ? 'ملاحظة مكتوبة بالقلم' : '');
    return Row(
      children: [
        if (note.kind == NoteKind.drawing)
          SizedBox(
            width: 92,
            height: 56,
            child: NoteDrawingThumbnail(
              drawing: NoteDrawing.decode(note.drawingJson),
            ),
          )
        else
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(style.icon, color: accent, size: 22),
          ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (note.pinned) ...[
                    Icon(Icons.push_pin_rounded, size: 16, color: accent),
                    const SizedBox(width: 6),
                  ],
                  Expanded(
                    child: Text(
                      note.displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: titleColor,
                      ),
                    ),
                  ),
                ],
              ),
              if (subtitle.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: bodyColor),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Text(
          formatNoteDate(note.updatedDate),
          style: TextStyle(fontSize: 12, color: bodyColor),
        ),
        const SizedBox(width: 4),
        Icon(Icons.calendar_today_rounded, size: 13, color: bodyColor),
        _menu(bodyColor),
      ],
    );
  }
}
