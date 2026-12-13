import 'dart:convert';

import 'note_reminder.dart';

/// مقاس الصفحة الافتراضي للكتابة بالقلم — الإحداثيات تُحفظ عليه وتتكبّر/تتصغّر مع الشاشة.
const double kNoteDrawingPageWidth = 1000;
const double kNoteDrawingPageHeight = 600;

/// خط واحد مرسوم بالقلم (نقاط x,y متتابعة على مقاس الصفحة الافتراضي).
class DrawingStroke {
  DrawingStroke({
    required this.color,
    required this.width,
    required this.highlighter,
    required this.points,
  });

  final int color;
  final double width;
  final bool highlighter;
  final List<double> points;

  Map<String, dynamic> toJson() => {
        'c': color,
        'w': double.parse(width.toStringAsFixed(2)),
        if (highlighter) 'h': 1,
        'p': points.map((e) => double.parse(e.toStringAsFixed(1))).toList(),
      };

  factory DrawingStroke.fromJson(Map<String, dynamic> json) {
    final raw = json['p'];
    return DrawingStroke(
      color: (json['c'] as num?)?.toInt() ?? 0xFF000000,
      width: (json['w'] as num?)?.toDouble() ?? 3,
      highlighter: json['h'] == 1,
      points: raw is List
          ? raw.map((e) => (e as num).toDouble()).toList()
          : <double>[],
    );
  }
}

class DrawingPage {
  DrawingPage([List<DrawingStroke>? strokes, this.bodyJson = ''])
      : strokes = strokes ?? [];

  List<DrawingStroke> strokes;

  /// نص الصفحة في الوضع المدمج (Delta JSON). فاضي لصفحات القلم المنفصلة.
  String bodyJson;

  bool get isEmpty => strokes.isEmpty;
}

/// رسم الملاحظة بالكامل: صفحات القلم، وصفحات الخط المدمج فوق النص.
class NoteDrawing {
  NoteDrawing([List<DrawingPage>? pages, List<DrawingStroke>? overlay])
      : pages = (pages == null || pages.isEmpty) ? [DrawingPage()] : pages,
        overlayPages = [DrawingPage(overlay ?? [])];

  final List<DrawingPage> pages;

  /// صفحات خط «معاً». كل صفحة خطوطها بإحداثيات عرض الصفحة المنطقي (1000)،
  /// والمحور الرأسي بيمتد مع تمرير النص.
  final List<DrawingPage> overlayPages;

  /// الصفحة الظاهرة من خط «معاً».
  int overlayPageIndex = 0;

  /// خطوط الصفحة المدمجة الظاهرة دلوقتي.
  List<DrawingStroke> get overlay => overlayPages[overlayPageIndex].strokes;
  set overlay(List<DrawingStroke> value) =>
      overlayPages[overlayPageIndex].strokes = value;

  bool get isEmpty =>
      pages.every((p) => p.isEmpty) &&
      overlayPages.every(
        (p) => p.strokes.isEmpty && p.bodyJson.trim().isEmpty,
      );

  /// نقطة واحدة بس في الرسم كله — غالباً لمسة بالغلط على لوحة القلم (الملاحظة
  /// الجديدة بتفتح على القلم)، فمنعتبرهاش رسم.
  bool get isStrayDot {
    final strokes = [
      for (final p in pages) ...p.strokes,
      for (final p in overlayPages) ...p.strokes,
    ];
    return strokes.length == 1 && strokes.first.points.length <= 2;
  }

  /// في خطوط مدمجة حقيقية فوق النص (مش لمسة واحدة بالغلط).
  bool get hasOverlayInk {
    final strokes = [for (final p in overlayPages) ...p.strokes];
    return strokes.length > 1 || strokes.any((s) => s.points.length > 2);
  }

  /// مفيش رسم حقيقي (فاضي أو لمسة بالغلط).
  bool get hasNoContent => isEmpty || isStrayDot;

  String encode() {
    if (hasNoContent) return '';
    return jsonEncode({
      'pages': [
        for (final page in pages)
          {'s': page.strokes.map((s) => s.toJson()).toList()},
      ],
      if (_hasOverlayToSave)
        'o': [
          for (final page in overlayPages)
            {
              's': page.strokes.map((s) => s.toJson()).toList(),
              if (_overlayBodyValue(page.bodyJson) != null)
                'b': _overlayBodyValue(page.bodyJson),
            },
        ],
    });
  }

  bool get _hasOverlayToSave =>
      overlayPages.length > 1 ||
      overlayPages.any(
        (p) => p.strokes.isNotEmpty || p.bodyJson.trim().isNotEmpty,
      );

  factory NoteDrawing.decode(String raw) {
    if (raw.trim().isEmpty) return NoteDrawing();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return NoteDrawing();
      final pages = decoded['pages'];
      if (pages is! List) return NoteDrawing();
      final overlayRaw = decoded['o'];
      final drawing = NoteDrawing(
        [
          for (final page in pages)
            DrawingPage([
              if (page is Map && page['s'] is List)
                for (final s in page['s'] as List)
                  if (s is Map)
                    DrawingStroke.fromJson(Map<String, dynamic>.from(s)),
            ]),
        ],
      );
      drawing.overlayPages
        ..clear()
        ..addAll(_decodeOverlayPages(overlayRaw));
      return drawing;
    } catch (_) {
      return NoteDrawing();
    }
  }
}

List<DrawingPage> _decodeOverlayPages(Object? raw) {
  if (raw is! List || raw.isEmpty) return [DrawingPage()];
  final first = raw.first;
  // الشكل القديم: قائمة خطوط. الجديد: قائمة صفحات فيها المفتاح s.
  final paged = first is Map && first.containsKey('s');
  if (!paged) {
    return [
      DrawingPage([
        for (final s in raw)
          if (s is Map)
            DrawingStroke.fromJson(Map<String, dynamic>.from(s)),
      ]),
    ];
  }
  final pages = [
    for (final page in raw)
      if (page is Map)
        DrawingPage([
          if (page['s'] is List)
            for (final s in page['s'] as List)
              if (s is Map)
                DrawingStroke.fromJson(Map<String, dynamic>.from(s)),
        ], _overlayBodyString(page['b'])),
  ];
  return pages.isEmpty ? [DrawingPage()] : pages;
}

Object? _overlayBodyValue(String raw) {
  if (raw.trim().isEmpty) return null;
  try {
    final decoded = jsonDecode(raw);
    if (decoded is List) return decoded;
  } catch (_) {}
  return null;
}

String _overlayBodyString(Object? raw) {
  if (raw is List) return jsonEncode(raw);
  return '';
}

enum NoteKind { text, checklist, drawing }

/// سطر من معاينة نص الملاحظة على الكرت.
class NotePreviewLine {
  const NotePreviewLine(this.text, this.list);

  final String text;

  /// `bullet` / `ordered` / `checked` / `unchecked` أو null لسطر عادي.
  final String? list;
}

/// ملاحظة خاصة بمستخدم واحد — محفوظة محلياً في SQLite.
class UserNote {
  UserNote({
    required this.id,
    required this.ownerId,
    this.title = '',
    this.bodyJson = '',
    this.plainText = '',
    this.drawingJson = '',
    this.color = 0,
    this.pinned = false,
    this.reminder,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String ownerId;
  final String title;

  /// Delta JSON الخاص بمحرر النص.
  final String bodyJson;
  final String plainText;
  final String drawingJson;

  /// فهرس لون الكرت (0 = افتراضي حسب النوع).
  final int color;
  final bool pinned;

  /// منبّه الملاحظة (null = مفيش منبّه).
  final NoteReminder? reminder;
  final int createdAt;
  final int updatedAt;

  factory UserNote.create(String ownerId) {
    final now = DateTime.now().millisecondsSinceEpoch;
    return UserNote(
      id: '${ownerId}_${DateTime.now().microsecondsSinceEpoch}',
      ownerId: ownerId,
      createdAt: now,
      updatedAt: now,
    );
  }

  UserNote copyWith({
    String? title,
    String? bodyJson,
    String? plainText,
    String? drawingJson,
    int? color,
    bool? pinned,
    NoteReminder? reminder,
    bool clearReminder = false,
    int? updatedAt,
  }) {
    return UserNote(
      id: id,
      ownerId: ownerId,
      title: title ?? this.title,
      bodyJson: bodyJson ?? this.bodyJson,
      plainText: plainText ?? this.plainText,
      drawingJson: drawingJson ?? this.drawingJson,
      color: color ?? this.color,
      pinned: pinned ?? this.pinned,
      reminder: clearReminder ? null : (reminder ?? this.reminder),
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  late final bool hasDrawing = drawingJson.trim().isNotEmpty &&
      !NoteDrawing.decode(drawingJson).hasNoContent;
  bool get hasText => plainText.trim().isNotEmpty;
  bool get isBlank => title.trim().isEmpty && !hasText && !hasDrawing;

  DateTime get updatedDate => DateTime.fromMillisecondsSinceEpoch(updatedAt);

  NoteKind get kind {
    if (!hasText && hasDrawing) return NoteKind.drawing;
    if (bodyJson.contains('"list":"checked"') ||
        bodyJson.contains('"list":"unchecked"')) {
      return NoteKind.checklist;
    }
    return NoteKind.text;
  }

  /// العنوان المعروض: العنوان، أو أول سطر نص، أو نص افتراضي.
  String get displayTitle {
    final t = title.trim();
    if (t.isNotEmpty) return t;
    for (final line in plainText.split('\n')) {
      final l = line.trim();
      if (l.isNotEmpty) return l;
    }
    return hasDrawing ? 'رسم بالقلم' : 'ملاحظة بدون عنوان';
  }

  /// أسطر معاينة النص من Delta (مع نوع القائمة لكل سطر).
  List<NotePreviewLine> previewLines({int maxLines = 5}) {
    final lines = <NotePreviewLine>[];
    for (final delta in _bodyDeltas()) {
      _appendPreviewLines(delta, lines, maxLines);
      if (lines.length >= maxLines) break;
    }
    return lines;
  }

  Iterable<List<dynamic>> _bodyDeltas() sync* {
    if (bodyJson.trim().isEmpty) return;
    try {
      final decoded = jsonDecode(bodyJson);
      if (decoded is List) {
        yield decoded;
      } else if (decoded is Map && decoded['pages'] is List) {
        for (final page in decoded['pages'] as List) {
          if (page is List) yield page;
        }
      }
    } catch (_) {}
  }

  void _appendPreviewLines(
    List<dynamic> decoded,
    List<NotePreviewLine> lines,
    int maxLines,
  ) {
    final buffer = StringBuffer();
    for (final op in decoded) {
      if (op is! Map) continue;
      final insert = op['insert'];
      if (insert is! String) continue;
      final attrs = op['attributes'];
      final listType = attrs is Map ? attrs['list']?.toString() : null;
      final parts = insert.split('\n');
      for (var i = 0; i < parts.length; i++) {
        buffer.write(parts[i]);
        final isLineEnd = i < parts.length - 1;
        if (!isLineEnd) continue;
        final text = buffer.toString().trim();
        buffer.clear();
        if (text.isEmpty) continue;
        lines.add(NotePreviewLine(text, _normalizeList(listType)));
        if (lines.length >= maxLines) return;
      }
    }
    final tail = buffer.toString().trim();
    if (tail.isNotEmpty && lines.length < maxLines) {
      lines.add(NotePreviewLine(tail, null));
    }
  }

  /// يقلب حالة (تم / لم يتم) لسطر المهمة رقم [previewIndex] كما يظهر في
  /// [previewLines]، ويرجّع الملاحظة بعد التعديل (أو null لو السطر مش مهمة).
  UserNote? toggleChecklistLine(int previewIndex) {
    if (bodyJson.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(bodyJson);
      if (decoded is! List) return null;

      // نفصل كل سطر لعملية مستقلة عشان نعدّل خاصية القائمة بتاعته بس.
      final ops = <Map<String, Object?>>[];
      for (final op in decoded) {
        if (op is! Map) continue;
        final insert = op['insert'];
        final attrs = op['attributes'];
        if (insert is! String) {
          ops.add(Map<String, Object?>.from(op));
          continue;
        }
        final parts = insert.split('\n');
        for (var i = 0; i < parts.length; i++) {
          if (parts[i].isNotEmpty) {
            ops.add({
              'insert': parts[i],
              if (attrs is Map) 'attributes': Map<String, Object?>.from(attrs),
            });
          }
          if (i < parts.length - 1) {
            ops.add({
              'insert': '\n',
              if (attrs is Map) 'attributes': Map<String, Object?>.from(attrs),
            });
          }
        }
      }

      var index = 0;
      final buffer = StringBuffer();
      for (final op in ops) {
        final insert = op['insert'];
        if (insert is! String) continue;
        if (insert != '\n') {
          buffer.write(insert);
          continue;
        }
        final text = buffer.toString().trim();
        buffer.clear();
        if (text.isEmpty) continue;
        if (index++ != previewIndex) continue;
        final attrs = op['attributes'];
        if (attrs is! Map) return null;
        final list = attrs['list'];
        if (list == 'checked') {
          attrs['list'] = 'unchecked';
        } else if (list == 'unchecked') {
          attrs['list'] = 'checked';
        } else {
          return null;
        }
        return copyWith(bodyJson: jsonEncode(ops));
      }
    } catch (_) {}
    return null;
  }

  static String? _normalizeList(String? raw) {
    switch (raw) {
      case 'bullet':
        return 'bullet';
      case 'ordered':
        return 'ordered';
      case 'checked':
        return 'checked';
      case 'unchecked':
        return 'unchecked';
    }
    return null;
  }

  Map<String, Object?> toRow() => {
        'id': id,
        'owner_id': ownerId,
        'title': title,
        'body_json': bodyJson,
        'plain_text': plainText,
        'drawing_json': drawingJson,
        'color': color,
        'pinned': pinned ? 1 : 0,
        'reminder_json': reminder == null ? '' : jsonEncode(reminder!.toJson()),
        'created_at': createdAt,
        'updated_at': updatedAt,
      };

  factory UserNote.fromRow(Map<String, Object?> row) {
    int asInt(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return UserNote(
      id: '${row['id']}',
      ownerId: '${row['owner_id']}',
      title: '${row['title'] ?? ''}',
      bodyJson: '${row['body_json'] ?? ''}',
      plainText: '${row['plain_text'] ?? ''}',
      drawingJson: '${row['drawing_json'] ?? ''}',
      color: asInt(row['color']),
      pinned: asInt(row['pinned']) == 1,
      reminder: NoteReminder.tryDecode('${row['reminder_json'] ?? ''}'),
      createdAt: asInt(row['created_at']),
      updatedAt: asInt(row['updated_at']),
    );
  }
}
