import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

class NavDocButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String tooltip;
  final VoidCallback? onTap;
  final bool disabled;
  final bool isTrailing;
  final double? height;

  const NavDocButton({
    super.key,
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onTap,
    this.disabled = false,
    this.isTrailing = false,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    final isDark =
        Theme.of(context).brightness == Brightness.dark || Get.isDarkMode;

    final activeBgColor =
        isDark ? const Color(0xFF1B4965) : AppColor.primaryColor;

    final disabledBgColor =
        isDark ? Colors.white.withValues(alpha: 0.07) : const Color(0xFFE2E8F0);

    final activeFgColor = Colors.white;
    final disabledFgColor = isDark ? Colors.white38 : Colors.grey.shade500;

    final borderColor = disabled
        ? (isDark ? Colors.white10 : Colors.grey.shade300)
        : (isDark
            ? const Color(0xFF62B6CB).withValues(alpha: 0.4)
            : AppColor.primaryColor.withValues(alpha: 0.4));

    final buttonHeight = height;
    final button = ElevatedButton(
        onPressed: disabled ? null : onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: disabled ? disabledBgColor : activeBgColor,
          foregroundColor: disabled ? disabledFgColor : activeFgColor,
          disabledBackgroundColor: disabledBgColor,
          disabledForegroundColor: disabledFgColor,
          elevation: disabled ? 0 : 2,
          shadowColor: isDark
              ? Colors.black54
              : activeBgColor.withValues(alpha: 0.25),
          padding: EdgeInsets.symmetric(
            horizontal: 12,
            vertical: buttonHeight == null ? 7 : 0,
          ),
          minimumSize: buttonHeight == null ? Size.zero : Size(0, buttonHeight),
          maximumSize: buttonHeight == null
              ? null
              : Size(double.infinity, buttonHeight),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          side: BorderSide(color: borderColor, width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (!isTrailing) ...[
                Icon(
                  icon,
                  size: 16,
                  color: disabled ? disabledFgColor : activeFgColor,
                ),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13.5,
                  fontFamily: 'Cairo',
                  color: disabled ? disabledFgColor : activeFgColor,
                  height: 1.2,
                ),
              ),
              if (isTrailing) ...[
                const SizedBox(width: 5),
                Icon(
                  icon,
                  size: 16,
                  color: disabled ? disabledFgColor : activeFgColor,
                ),
              ],
            ],
          ),
        ),
    );

    return Tooltip(
      message: tooltip,
      child: buttonHeight == null
          ? button
          : SizedBox(height: buttonHeight, child: button),
    );
  }
}
