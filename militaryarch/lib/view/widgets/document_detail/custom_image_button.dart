import 'package:flutter/material.dart';

class CustomImageButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;
  final GestureLongPressEndCallback? onLongPressEnd;
  final String imagePath;
  final double imageSize;
  final double iconSize;
  /// حجم مربع الزر بالكامل (الإطار + الصورة).
  final double buttonSize;
  final Color borderColor;
  final EdgeInsets padding;
  final BoxFit fit;
  final bool isEnabled;
  final Color? imageColor;
  final Color? iconColor;
  final IconData? icon;
  final Widget? iconChild;
  final String? tooltipMessage;

  const CustomImageButton({
    super.key,
    required this.onPressed,
    this.onLongPress,
    this.onLongPressEnd,
    required this.imagePath,
    this.imageSize = 20,
    this.iconSize = 30,
    this.buttonSize = 70,
    this.borderColor = Colors.black,
    this.padding = const EdgeInsets.all(8),
    this.fit = BoxFit.contain,
    this.isEnabled = true,
    this.imageColor,
    this.iconColor,
    this.icon,
    this.iconChild,
    this.tooltipMessage,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && isEnabled;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final disabledColor =
        isDark ? Colors.white38 : Colors.grey;
    final resolvedIconColor = iconColor ?? (enabled ? null : disabledColor);
    final resolvedImageColor = imageColor ?? (enabled ? null : disabledColor);
    final resolvedBorderColor = enabled
        ? borderColor
        : (isDark ? Colors.white38 : borderColor);

    return Tooltip(
      message: tooltipMessage ?? "",
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onPressed : null,
        onLongPress: enabled ? onLongPress : null,
        onLongPressEnd: enabled ? onLongPressEnd : null,
        child: Container(
          height: buttonSize,
          width: buttonSize,
          padding: padding,
          decoration: BoxDecoration(
            color: Colors.transparent,
            border: Border.all(width: 2, color: resolvedBorderColor),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Opacity(
            opacity: enabled ? 1.0 : 0.55,
            child: iconChild != null
                ? iconChild!
                : icon != null
                ? Icon(
                    icon,
                    size: iconSize,
                    color: resolvedIconColor,
                  )
                : Padding(padding: EdgeInsets.all(6), child: Image.asset(
                    imagePath,
                    width: imageSize,
                    height: imageSize,
                    fit: fit,
                    color: resolvedImageColor,
                  ),),
          ),
        ),
      ),
    );
  }
}
