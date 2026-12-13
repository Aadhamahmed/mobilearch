import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/constant/inbox_toolbar.dart';

enum FilterOption { option1, option2, option3, option4, amanah }

class FilterSwitchOption extends StatelessWidget {
  final String label;
  final FilterOption value;
  final FilterOption groupValue;
  final ValueChanged<FilterOption?> onChanged;

  const FilterSwitchOption({
    super.key,
    required this.label,
    required this.value,
    required this.groupValue,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final h = InboxToolbarMetrics.heightFor(screenW);
    final font = InboxToolbarMetrics.fontSizeFor(screenW);
    final check = InboxToolbarMetrics.checkSizeFor(screenW);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isSelected = value == groupValue;
    final subtleSurface =
        isDark ? const Color(0xFF243B4D) : const Color(0xffECEFF5);
    final selectedFill =
        isDark ? AppColor.secondaryColor.withOpacity(0.22) : Colors.green.shade100;
    final selectedBorder =
        isDark ? AppColor.secondaryColor : Colors.green.shade300;
    final unselectedBorder =
        isDark ? Colors.white24 : Colors.grey.shade300;
    final labelColor = isSelected
        ? (isDark ? Colors.white : Colors.green.shade800)
        : (isDark ? Colors.white : Colors.grey.shade700);
    final checkBg = isSelected
        ? (isDark ? AppColor.secondaryColor : Colors.green.shade600)
        : (isDark ? const Color(0xFF1E3A4A) : Colors.white);
    final checkBorder = isSelected
        ? (isDark ? AppColor.secondaryColor : Colors.green.shade800)
        : (isDark ? Colors.white54 : Colors.grey.shade600);

    return SizedBox(
      height: h,
      child: Container(
        decoration: BoxDecoration(
          color: isSelected ? selectedFill : subtleSurface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? selectedBorder : unselectedBorder,
            width: 1,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => onChanged(value),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: checkBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: checkBorder,
                        width: 1.5,
                      ),
                    ),
                    child: SizedBox(
                      width: check,
                      height: check,
                      child: isSelected
                          ? Icon(
                              Icons.check,
                              color: Colors.white,
                              size: check * 0.7,
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: font,
                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                      color: labelColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
