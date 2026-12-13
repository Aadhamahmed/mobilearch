import 'package:flutter/material.dart';
import 'package:get/get.dart';

class DocumentActionDialogStyle {
  DocumentActionDialogStyle._();

  static DocumentActionDialogStyle of(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark || Get.isDarkMode;
    return DocumentActionDialogStyle._()
      ..isDark = isDark
      ..surface = isDark ? const Color(0xFF1E3A4A) : Colors.white
      ..primaryText = isDark ? Colors.white : Colors.black87
      ..secondaryText = isDark ? Colors.white70 : Colors.grey[700]!
      ..subtleFill = isDark ? const Color(0xFF243B4D) : Colors.grey[100]!
      ..borderColor = isDark ? Colors.white24 : Colors.grey[300]!
      ..accent = const Color(0xff0D91E8);
  }

  late bool isDark;
  late Color surface;
  late Color primaryText;
  late Color secondaryText;
  late Color subtleFill;
  late Color borderColor;
  late Color accent;

  InputDecoration searchDecoration({required String hint}) {
    return InputDecoration(
      prefixIcon: Icon(Icons.search, color: secondaryText),
      hintText: hint,
      hintStyle: TextStyle(color: secondaryText),
      filled: true,
      fillColor: subtleFill,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    );
  }
}
