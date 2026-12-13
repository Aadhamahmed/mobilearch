import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

class DrawerItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool extended;
  final VoidCallback onTap;
  final bool selected;
  final Widget? trailing;
  final bool? exit;
  const DrawerItem({
    super.key,
    required this.icon,
    required this.label,
    required this.extended,
    required this.onTap,
    required this.exit,
    this.selected = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final unselectedIconColor = isDark ? Colors.white : AppColor.primaryColor;

    final iconColor = exit!
        ? Colors.red
        : selected
            ? Colors.white
            : unselectedIconColor;

    final textColor = selected
        ? Colors.white
        : isDark
            ? Colors.white
            : AppColor.primaryColor;

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: selected
          ? BoxDecoration(
              color: AppColor.primaryColor,
              borderRadius: BorderRadius.circular(12),
            )
          : null,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: extended ? 16 : 0,
              vertical: 8,
            ),
            child: extended
                ? Row(
                    children: [
                      Icon(icon, color: iconColor, size: 24),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          label,
                          style: TextStyle(
                            fontSize: 14,
                            color: textColor,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (trailing != null) trailing!,
                    ],
                  )
                : SizedBox(
                    height: 48,
                    child: Center(
                      child: Icon(icon, color: iconColor, size: 24),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
