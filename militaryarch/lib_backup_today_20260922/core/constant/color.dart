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

  /// أحمر/أخضر التحريق والقلم ورسم التوقيع — ألوان زاهية وواضحة غير بهتانة.
  static const Color pdfBurnRed = Color(0xFFD50000);
  static const Color pdfBurnGreen = Color(0xFF00873E);

  static Color inkForLevel({required bool isDeputy}) =>
      isDeputy ? pdfBurnGreen : pdfBurnRed;

  static Color inkForManagerLevel(String? managerLevel) =>
      managerLevel == '2' ? pdfBurnGreen : pdfBurnRed;

  static Color migrateLegacyInk(Color color) {
    if (color == Colors.red ||
        color == const Color(0xFFF44336) ||
        color == const Color(0xFFC62828)) {
      return pdfBurnRed;
    }
    if (color == Colors.green ||
        color == const Color(0xFF4CAF50) ||
        color == const Color(0xFF2E7D32)) {
      return pdfBurnGreen;
    }
    return color;
  }
}
