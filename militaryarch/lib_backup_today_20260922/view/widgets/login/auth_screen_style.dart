import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/constant/imageasset.dart';

class AuthScreenStyle {
  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  static Color primaryTextColor(BuildContext context) =>
      isDark(context) ? Colors.white : AppColor.primaryColor;

  static BoxDecoration backgroundDecoration(BuildContext context) {
    final dark = isDark(context);
    return BoxDecoration(
      color: dark ? const Color(0xFF002B46) : null,
      image: DecorationImage(
        image: const AssetImage(AppImageAsset.background),
        fit: BoxFit.cover,
        opacity: dark ? 0.3 : 0.7,
        colorFilter: dark
            ? ColorFilter.mode(Colors.black.withValues(alpha: 0.35), BlendMode.darken)
            : null,
      ),
    );
  }

  static Color shimmerHighlight(BuildContext context) =>
      isDark(context) ? Colors.white24 : Colors.grey.shade300;

  static Color shimmerBase(BuildContext context) =>
      isDark(context) ? AppColor.secondaryColor : AppColor.primaryColor;
}
