// ignore_for_file: public_member_api_docs, sort_constructors_first

import 'package:flutter/material.dart';

class DistributionTap extends StatelessWidget {
  const DistributionTap({
    super.key,
    required this.height,
    required this.isSelected,
    required this.theme,
    required this.onTap,
    this.up = true,
  });

  final bool up;
  final double height;
  final bool isSelected;
  final ThemeData theme;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = theme.brightness == Brightness.dark;
    final accent = const Color(0xff0D91E8);
    final unselectedBg =
        isDark ? const Color(0xFF243B4D) : Colors.white;
    final unselectedText = accent;

    return GestureDetector(
      onTap: onTap,
      child: Container(
          height: height * 0.5,
          width: 100,
          decoration: BoxDecoration(
              border: Border(
                left: BorderSide(color: accent, width: 1),
              ),
              color: isSelected ? accent : unselectedBg,
              borderRadius: BorderRadius.only(
                topRight: up ? const Radius.circular(10) : Radius.zero,
                bottomRight: !up ? const Radius.circular(10) : Radius.zero,
              )),
          child: up
              ? Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Image.asset(
                      isSelected
                          ? 'assets/icons/branch_icon_white.png'
                          : 'assets/icons/branch_icon_blue.png',
                      height: 40,
                    ),
                    Text(
                      'الأفرع',
                      style: theme.textTheme.titleMedium!.copyWith(
                          color: isSelected ? Colors.white : unselectedText),
                    ),
                  ],
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Image.asset(
                      isSelected
                          ? 'assets/icons/officer_icon.png'
                          : 'assets/icons/officer_icon_outlined.png',
                      height: 40,
                    ),
                    Text(
                      'الضباط',
                      style: theme.textTheme.titleMedium!.copyWith(
                          color: isSelected ? Colors.white : unselectedText),
                    ),
                  ],
                )),
    );
  }
}
