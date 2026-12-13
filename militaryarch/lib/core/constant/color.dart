import 'package:flutter/material.dart';

class AppColor {
  static const Color primaryColor = Color(0xFF03416A);
  static const Color secondaryColor = Color(0xFF02A0C7);
  static const Color backgroundColor = Colors.white;
  static const Color thirdColor = Color(0xFFFAFAFA);
  static const Color textColor = Color(0xFF333333);
  static const Color errorColor = Color(0xFFD32F2F);
  static const Color successColor = Color(0xFF388E3C);
  static const Color warningColor = Color(0xFFF57C00);
  static const Color forthColor = Color(0xFFECEFF5);

  /// أحمر/أخضر/أزرق التحريق والتوقيع. الأخضر من قياس حبر الويب في المقارنة (#056404).
  static const Color pdfBurnRed = Color(0xFFD50000);
  static const Color pdfBurnGreen = Color(0xFF056404);
  static const Color pdfBurnBlue = Color(0xFF3400EF);

  /// وزن خط التأشيرة/التوزيعة المحروقة — يطابق bold على الويب.
  static const FontWeight pdfAnnotationFontWeight = FontWeight.w700;

  static Color inkForLevel({required bool isDeputy}) =>
      isDeputy ? pdfBurnGreen : pdfBurnRed;

  static Color inkForManagerLevel(String? managerLevel) {
    if (managerLevel == null) return pdfBurnBlue;
    final lvl = managerLevel.trim();
    if (lvl == '2' || lvl == '2.0') return pdfBurnGreen;
    if (lvl == '1' || lvl == '1.0') return pdfBurnRed;
    return pdfBurnBlue;
  }

  static Color migrateLegacyInk(Color color) {
    if (color == Colors.red ||
        color == const Color(0xFFF44336) ||
        color == const Color(0xFFC62828)) {
      return pdfBurnRed;
    }
    if (color == Colors.green ||
        color == const Color(0xFF4CAF50) ||
        color == const Color(0xFF2E7D32) ||
        color == const Color(0xFF00873E) ||
        color == const Color(0xFF007B02) ||
        color == const Color(0xFF008001) ||
        color == const Color(0xFF005E01) ||
        color == const Color(0xFF056404) ||
        color == const Color(0xFF006B01) ||
        color == const Color(0xFF15803D)) {
      return pdfBurnGreen;
    }
    if (color == Colors.blue ||
        color == const Color(0xFF2196F3) ||
        color == const Color(0xFF1976D2) ||
        color == const Color(0xFF3500FA)) {
      return pdfBurnBlue;
    }
    return color;
  }
}
