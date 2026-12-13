class Signature {
  static const String originLocal = 'local';
  static const String originServer = 'server';

  final int? id;
  final String name;
  final String signaturePath;
  final String color;
  final DateTime? lastUsed;
  /// `local` = من التابلت | `server` = من الويب
  final String origin;
  /// يُرفق تاريخ اليوم على الورقة عند التثبيت (ليس داخل صورة التوقيع).
  final bool withDate;
  /// سُمك خط التاريخ — يُحفظ فقط عندما [withDate] = true.
  final double? dateStrokeWidth;

  Signature({
    this.id,
    required this.name,
    required this.signaturePath,
    required this.color,
    this.lastUsed,
    this.origin = originLocal,
    this.withDate = false,
    this.dateStrokeWidth,
  });

  bool get isFromServer => origin == originServer;
  bool get isLocal => origin == originLocal;
  bool get canDelete => isLocal;

  Map<String, dynamic> toMap() => {
        'id': id,
        'name': name,
        'signature_path': signaturePath,
        'color': color,
        'last_used': lastUsed?.toIso8601String(),
        'origin': origin,
        'with_date': withDate ? 1 : 0,
        'date_stroke_width': dateStrokeWidth,
      };

  static Signature fromMap(Map<String, dynamic> map) => Signature(
        id: map['id'],
        name: map['name'],
        signaturePath: map['signature_path'],
        color: map['color'],
        lastUsed: map['last_used'] != null
            ? DateTime.tryParse(map['last_used'].toString())
            : null,
        origin: _normalizeOrigin(map['origin']),
        withDate: _readBool(map['with_date']),
        dateStrokeWidth: _readDouble(map['date_stroke_width']),
      );

  static bool _readBool(dynamic value) {
    if (value == null) return false;
    if (value is bool) return value;
    if (value is num) return value.toInt() == 1;
    return value.toString() == '1' || value.toString().toLowerCase() == 'true';
  }

  static double? _readDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  static String _normalizeOrigin(dynamic raw) {
    final value = raw?.toString().trim().toLowerCase() ?? '';
    if (value == originServer) return originServer;
    return originLocal;
  }

  Signature copyWith({
    int? id,
    String? name,
    String? signaturePath,
    String? color,
    DateTime? lastUsed,
    String? origin,
    bool? withDate,
    double? dateStrokeWidth,
  }) {
    return Signature(
      id: id ?? this.id,
      name: name ?? this.name,
      signaturePath: signaturePath ?? this.signaturePath,
      color: color ?? this.color,
      lastUsed: lastUsed ?? this.lastUsed,
      origin: origin ?? this.origin,
      withDate: withDate ?? this.withDate,
      dateStrokeWidth: dateStrokeWidth ?? this.dateStrokeWidth,
    );
  }
}
