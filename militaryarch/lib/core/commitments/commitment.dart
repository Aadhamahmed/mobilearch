import 'dart:convert';

import 'package:flutter/material.dart';

import '../utils/document_datetime.dart';

enum CommitmentKind { personal, highLevel, otherBranch }

class Commitment {
  const Commitment({
    required this.day,
    required this.title,
    required this.start,
    required this.end,
    required this.kind,
    this.location = '',
    this.presenceTime = '',
    this.commitmentTime = '',
    this.dressCode = '',
    this.roleLevel,
  });

  final DateTime day;
  final String title;
  final TimeOfDay start;
  final TimeOfDay end;
  final CommitmentKind kind;
  final String location;
  final String presenceTime;
  final String commitmentTime;
  final String dressCode;

  /// `1` مدير، `2` نائب، `3` أفرع. من حقل `levelrole` في رد التقويم.
  final int? roleLevel;

  bool get hasPresenceDetails =>
      location.isNotEmpty ||
      presenceTime.isNotEmpty ||
      commitmentTime.isNotEmpty ||
      dressCode.isNotEmpty;

  Map<String, dynamic> toJson() => {
        'day':
            '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}',
        'title': title,
        'start': '${start.hour}:${start.minute}',
        'end': '${end.hour}:${end.minute}',
        'kind': kind.name,
        'location': location,
        'presenceTime': presenceTime,
        'commitmentTime': commitmentTime,
        'dressCode': dressCode,
        'roleLevel': roleLevel,
      };

  static Commitment? fromJson(Map<String, dynamic> json) {
    final day = DocumentDateTime.parse(json['day']?.toString());
    final title = json['title']?.toString().trim() ?? '';
    if (day == null || title.isEmpty) return null;
    return Commitment(
      day: DateTime(day.year, day.month, day.day),
      title: title,
      start: _clock(json['start']),
      end: _clock(json['end']),
      kind: CommitmentKind.values.firstWhere(
        (value) => value.name == json['kind'],
        orElse: () => CommitmentKind.otherBranch,
      ),
      location: json['location']?.toString().trim() ?? '',
      presenceTime: json['presenceTime']?.toString().trim() ?? '',
      commitmentTime: json['commitmentTime']?.toString().trim() ?? '',
      dressCode: json['dressCode']?.toString().trim() ?? '',
      roleLevel: _roleLevel(json),
    );
  }

  static List<Commitment> decodeList(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    final items = <Commitment>[];
    for (final item in decoded) {
      if (item is! Map) continue;
      final parsed = fromJson(Map<String, dynamic>.from(item));
      if (parsed != null) items.add(parsed);
    }
    return items;
  }

  static String encodeList(List<Commitment> items) =>
      jsonEncode([for (final item in items) item.toJson()]);

  /// يقرأ جدول الالتزامات من رد `getcalenderdata_tablet_all`.
  static List<Commitment> parseApi(dynamic raw) {
    final rows = _rows(raw);
    if (rows.isEmpty) {
      debugPrint('[COMMITMENTS] لا توجد صفوف في الرد');
      return const [];
    }
    debugPrint(
      '[COMMITMENTS] rows=${rows.length} columns=${rows.first.keys.toList()}',
    );

    final items = <Commitment>[];
    for (final row in rows) {
      final parsed = _fromApiRow(row);
      if (parsed != null) items.add(parsed);
    }
    items.sort((a, b) {
      final day = a.day.compareTo(b.day);
      if (day != 0) return day;
      return (a.start.hour * 60 + a.start.minute)
          .compareTo(b.start.hour * 60 + b.start.minute);
    });
    debugPrint('[COMMITMENTS] parsed=${items.length}');
    return items;
  }

  static Commitment? _fromApiRow(Map<String, dynamic> row) {
    if (_isTablet2(row)) return _fromTablet2Row(row);
    final rawTitle = _text(row, const [
      'COMMITMENT_TITLE',
      'commitment_title',
      'TITLE',
      'title',
      'SUBJECT',
      'subject',
      'COMMIT_NAME',
      'NAME',
      'name',
      'NOTES',
      'DESCRIPTION',
      'ELTZAM_TITLE',
      'CAL_TITLE',
    ]);
    final day = DocumentDateTime.parse(_text(row, const [
      'COMM_DATE',
      'comm_date',
      'COMMITMENT_DATE',
      'commitment_date',
      'CAL_DATE',
      'cal_date',
      'CALENDER_DATE',
      'DATE',
      'date',
      'FROM_DATE',
      'DAY_DATE',
      'ELTZAM_DATE',
      'DOC_DATE',
    ]));
    if (rawTitle == null || day == null) return null;
    if (day.year < 1900 || day.year > 2100) return null;

    var start = _clock(_text(row, const [
      'FROM_TIME',
      'from_time',
      'START_TIME',
      'start_time',
      'TIME_FROM',
      'BEGIN_TIME',
      'FROMTIME',
    ]));
    if (start.hour == 0 && start.minute == 0) {
      start = _clockFromTitle(rawTitle) ?? start;
    }
    var end = _clock(_text(row, const [
      'TO_TIME',
      'to_time',
      'END_TIME',
      'end_time',
      'TIME_TO',
      'FINISH_TIME',
      'TOTIME',
    ]));
    if (end.hour == 0 &&
        end.minute == 0 &&
        (start.hour != 0 || start.minute != 0)) {
      end = start;
    }

    return Commitment(
      day: DateTime(day.year, day.month, day.day),
      title: _displayTitle(rawTitle),
      start: start,
      end: end,
      kind: _kind(row),
      roleLevel: _roleLevel(row),
    );
  }

  static bool _isTablet2(Map<String, dynamic> row) {
    const keys = [
      'rawTitle',
      'RAW_TITLE',
      'commitmentTime',
      'presenceTime',
      'dressCode',
      'levelrole',
      'levelRole',
      'LEVELROLE',
      'roleLevel',
    ];
    for (final key in keys) {
      if (row.containsKey(key)) return true;
    }
    return false;
  }

  static Commitment? _fromTablet2Row(Map<String, dynamic> row) {
    final title = _tablet2Title(row);
    final day = DocumentDateTime.parse(
      _text(row, const ['start', 'START'])?.split('T').first,
    );
    if (title == null || day == null) return null;
    if (day.year < 1900 || day.year > 2100) return null;

    final commitmentTime =
        _text(row, const ['commitmentTime', 'COMMITMENT_TIME']) ?? '';
    final presenceTime =
        _text(row, const ['presenceTime', 'PRESENCE_TIME']) ?? '';
    final location = _text(row, const ['location', 'LOCATION']) ?? '';
    final dressCode = _text(row, const ['dressCode', 'DRESS_CODE']) ?? '';

    var start = const TimeOfDay(hour: 0, minute: 0);
    if (commitmentTime.isNotEmpty) {
      start = _clock(commitmentTime);
    } else if (presenceTime.isNotEmpty) {
      start = _clock(presenceTime);
    } else {
      final iso = _text(row, const ['start', 'START']);
      if (iso != null && iso.contains('T')) {
        start = _clock(iso.split('T').last);
      }
    }

    return Commitment(
      day: DateTime(day.year, day.month, day.day),
      title: title,
      start: start,
      end: start,
      kind: _kind(row),
      location: location,
      presenceTime: presenceTime,
      commitmentTime: commitmentTime,
      dressCode: dressCode,
      roleLevel: _roleLevel(row),
    );
  }

  static String? _tablet2Title(Map<String, dynamic> row) {
    final raw = _text(row, const ['rawTitle', 'RAW_TITLE', 'raw_title']);
    if (raw != null) return raw;
    final title = _text(row, const ['title', 'TITLE']);
    if (title == null) return null;
    final stripped = title.replaceFirst(RegExp(r'^الالتزام\s*[:：]\s*'), '');
    final subject = stripped.split('/').first.trim();
    return subject.isEmpty ? stripped.trim() : subject;
  }

  static TimeOfDay? _clockFromTitle(String title) {
    final match = RegExp(r'سعت\s*(\d{3,4})').firstMatch(title);
    if (match == null) return null;
    final value = int.tryParse(match.group(1)!);
    if (value == null) return null;
    final hour = value ~/ 100;
    final minute = value % 100;
    if (hour > 23 || minute > 59) return null;
    return TimeOfDay(hour: hour, minute: minute);
  }

  static String _displayTitle(String raw) {
    var text = raw.replaceAll('\r', ' ').replaceAll('\n', ' ').trim();
    text = text.replaceFirst(RegExp(r'^الالتزام\s*[:：]\s*'), '');
    final place = _segment(text, 'المكان');
    final owner = _segment(text, 'المسئول') ?? _segment(text, 'المسؤول');
    final subject = text.split('/').first.trim();
    final lines = <String>[
      if (subject.isNotEmpty) subject,
      if (place != null && place.isNotEmpty) 'المكان: $place',
      if (owner != null && owner.isNotEmpty) 'المسئول: $owner',
    ];
    return lines.isEmpty ? text : lines.join('\n');
  }

  static String? _segment(String text, String label) {
    final match = RegExp('$label\\s*[:：]\\s*([^/]+)').firstMatch(text);
    final value = match?.group(1)?.trim();
    if (value == null || value.isEmpty) return null;
    return value;
  }

  /// `1` مدير، `2` نائب، `3` أفرع. اللون الرمادي القديم يُعامل كمدير.
  static int? _roleLevel(Map<String, dynamic> row) {
    const keys = [
      'levelrole',
      'levelRole',
      'LEVELROLE',
      'LevelRole',
      'LEVEL_ROLE',
      'level_role',
      'roleLevel',
      'ROLE_LEVEL',
      'role_level',
      'LEVEL',
      'level',
      'MGR_LEVEL',
      'mgr_level',
    ];
    for (final key in keys) {
      final parsed = _levelNumber(row[key]);
      if (parsed != null) return parsed;
    }
    final color = (_text(row, const ['COLOR', 'color']) ?? '').trim().toLowerCase();
    if (color.contains('28a745') ||
        color == 'green' ||
        color == 'اخضر' ||
        color == 'أخضر') {
      return 2;
    }
    if (color == 'gray' ||
        color == 'grey' ||
        color == 'رمادي' ||
        color.contains('dc3545') ||
        color == 'red' ||
        color == 'احمر' ||
        color == 'أحمر') {
      return 1;
    }
    return null;
  }

  static int? _levelNumber(dynamic raw) {
    if (raw == null) return null;
    final text = raw.toString().trim();
    if (text.isEmpty) return null;
    final number = raw is num ? raw.toInt() : num.tryParse(text)?.toInt();
    if (number == 1 || number == 2 || number == 3) return number;
    if (text.contains('نائب')) return 2;
    if (text.contains('مدير')) return 1;
    if (text.contains('أفرع') || text.contains('افرع') || text.contains('فرع')) {
      return 3;
    }
    return null;
  }

  static CommitmentKind _kind(Map<String, dynamic> row) {
    final level = _roleLevel(row);
    if (level == 3) return CommitmentKind.otherBranch;
    if (level == 2) return CommitmentKind.otherBranch;
    if (level == 1) return CommitmentKind.highLevel;
    final color = (_text(row, const ['COLOR', 'color']) ?? '').trim().toLowerCase();
    if (color == 'gray' || color == 'grey' || color == 'رمادي') {
      return CommitmentKind.personal;
    }
    if (color == 'red' || color == 'أحمر' || color == 'احمر') {
      return CommitmentKind.highLevel;
    }
    final raw = _text(row, const [
      'COMMITMENT_TYPE',
      'commitment_type',
      'TYPE',
      'type',
      'KIND',
      'kind',
      'LEVEL',
      'level',
      'COMMITMENT_LEVEL',
      'CAL_TYPE',
      'roleLevel',
      'ROLE_LEVEL',
      'role_level',
    ]);
    final text = (raw ?? '').trim().toLowerCase();
    if (text.isEmpty) return CommitmentKind.otherBranch;
    final number = num.tryParse(text);
    if (number == 1 ||
        text.contains('شخص') ||
        text.contains('personal') ||
        text.contains('self')) {
      return CommitmentKind.personal;
    }
    if (number == 2 ||
        text.contains('أعلى') ||
        text.contains('عليا') ||
        text.contains('مستوى') ||
        text.contains('high') ||
        text.contains('mgr')) {
      return CommitmentKind.highLevel;
    }
    return CommitmentKind.otherBranch;
  }

  static List<Map<String, dynamic>> _rows(dynamic raw) {
    if (raw is List) return _maps(raw);
    if (raw is! Map) return const [];
    final root = Map<String, dynamic>.from(raw);
    final data = root['data'] ?? root['Data'];
    if (data is List) return _maps(data);
    final map = data is Map ? Map<String, dynamic>.from(data) : root;

    const preferred = [
      'COMMITMENTSCALENDERDATA',
      'commitmentscalenderdata',
      'CALENDERDATA',
      'CALENDARDATA',
      'COMMITMENTS',
      'commitments',
    ];
    for (final key in preferred) {
      final rows = _maps(map[key]);
      if (rows.isNotEmpty) return rows;
    }
    for (final entry in map.entries) {
      final key = entry.key.toString().toLowerCase();
      if (!key.contains('calend') &&
          !key.contains('commit') &&
          !key.contains('eltzam')) {
        continue;
      }
      final rows = _maps(entry.value);
      if (rows.isNotEmpty) return rows;
    }
    for (final value in map.values) {
      final rows = _maps(value);
      if (rows.isNotEmpty) return rows;
    }
    return const [];
  }

  static List<Map<String, dynamic>> _maps(dynamic value) {
    if (value is! List) return const [];
    return [
      for (final item in value)
        if (item is Map) Map<String, dynamic>.from(item),
    ];
  }

  static String? _text(Map<String, dynamic> row, List<String> keys) {
    for (final key in keys) {
      final value = row[key];
      if (value == null) continue;
      final text = value.toString().trim();
      if (text.isNotEmpty && text.toLowerCase() != 'null') return text;
    }
    return null;
  }

  static TimeOfDay _clock(dynamic raw) {
    var text = raw?.toString().trim() ?? '';
    if (text.isEmpty) return const TimeOfDay(hour: 0, minute: 0);
    final isPm = text.contains('م');
    final isAm = text.contains('ص');
    text = text.replaceAll(RegExp(r'[صم\s]'), '');
    final parts = text.split(':');
    var hour = int.tryParse(parts.first) ?? 0;
    final minute = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
    if (isPm && hour < 12) hour += 12;
    if (isAm && hour == 12) hour = 0;
    return TimeOfDay(hour: hour.clamp(0, 23), minute: minute.clamp(0, 59));
  }
}
