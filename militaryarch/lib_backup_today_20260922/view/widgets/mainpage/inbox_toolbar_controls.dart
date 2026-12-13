import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/constant/inbox_toolbar.dart';

class InboxToolbarBar extends StatelessWidget {
  const InboxToolbarBar({
    super.key,
    required this.search,
    required this.actions,
    this.afterSearch,
    this.dateFilter,
    this.trailing,
  });

  final Widget search;
  final Widget? afterSearch;
  final List<Widget> actions;
  final Widget? dateFilter;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final barH = InboxToolbarMetrics.heightFor(screenW);
    final pad = (screenW * 0.008).clamp(8.0, 16.0);

    return Padding(
      padding: EdgeInsets.fromLTRB(pad, 8, pad, 8),
      child: SizedBox(
        height: barH,
        width: double.infinity,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final w = constraints.maxWidth;
            final searchW = InboxToolbarMetrics.searchWidthFor(w);
            final gap = (w * 0.008).clamp(6.0, 12.0);
            return Row(
              children: [
                SizedBox(
                  width: searchW,
                  height: barH,
                  child: search,
                ),
                if (afterSearch != null) ...[
                  SizedBox(width: gap),
                  afterSearch!,
                ],
                SizedBox(width: gap),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: actions,
                    ),
                  ),
                ),
                if (dateFilter != null) ...[
                  SizedBox(width: gap),
                  dateFilter!,
                ],
                if (trailing != null) ...[
                  SizedBox(width: gap),
                  trailing!,
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class InboxToggleChip extends StatelessWidget {
  const InboxToggleChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final h = InboxToolbarMetrics.heightFor(screenW);
    final font = InboxToolbarMetrics.fontSizeFor(screenW);
    final check = InboxToolbarMetrics.checkSizeFor(screenW);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subtleSurface =
        isDark ? const Color(0xFF243B4D) : const Color(0xffECEFF5);
    final selectedFill = isDark
        ? AppColor.secondaryColor.withOpacity(0.22)
        : Colors.green.shade100;
    final selectedBorder =
        isDark ? AppColor.secondaryColor : Colors.green.shade300;
    final unselectedBorder = isDark ? Colors.white24 : Colors.grey.shade300;
    final labelColor = selected
        ? (isDark ? Colors.white : Colors.green.shade800)
        : (isDark ? Colors.white : Colors.grey.shade700);
    final checkBg = selected
        ? (isDark ? AppColor.secondaryColor : Colors.green.shade600)
        : (isDark ? const Color(0xFF1E3A4A) : Colors.white);
    final checkBorder = selected
        ? (isDark ? AppColor.secondaryColor : Colors.green.shade800)
        : (isDark ? Colors.white54 : Colors.grey.shade600);

    return SizedBox(
      height: h,
      child: Container(
        decoration: BoxDecoration(
          color: selected ? selectedFill : subtleSurface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? selectedBorder : unselectedBorder,
            width: 1,
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => onSelected(!selected),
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
                      child: selected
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
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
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

class InboxRefreshButton extends StatelessWidget {
  const InboxRefreshButton({
    super.key,
    required this.onPressed,
    this.isBusy = false,
  });

  final VoidCallback? onPressed;
  final bool isBusy;

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final h = InboxToolbarMetrics.heightFor(screenW);
    final font = InboxToolbarMetrics.fontSizeFor(screenW);
    final icon = InboxToolbarMetrics.iconSizeFor(screenW);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subtleSurface =
        isDark ? const Color(0xFF243B4D) : const Color(0xffECEFF5);
    final primaryText = isDark ? Colors.white : Colors.black;
    final iconColor = isDark ? Colors.white : AppColor.primaryColor;

    return SizedBox(
      height: h,
      child: Tooltip(
        message: 'تحديث المكاتبات',
        child: ElevatedButton(
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            minimumSize: Size(0, h),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            backgroundColor: subtleSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          onPressed: isBusy ? null : onPressed,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'تحديث',
                style: TextStyle(
                  color: primaryText,
                  fontSize: font,
                ),
              ),
              const SizedBox(width: 6),
              if (isBusy)
                SizedBox(
                  width: icon,
                  height: icon,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: iconColor,
                  ),
                )
              else
                Icon(
                  Icons.refresh,
                  color: iconColor,
                  size: icon,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class InboxTourButton extends StatelessWidget {
  const InboxTourButton({
    super.key,
    required this.onPressed,
    this.showLabel = true,
  });

  final VoidCallback? onPressed;
  final bool showLabel;

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final h = InboxToolbarMetrics.heightFor(screenW);
    final font = InboxToolbarMetrics.fontSizeFor(screenW);
    final icon = InboxToolbarMetrics.iconSizeFor(screenW);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final subtleSurface =
        isDark ? const Color(0xFF243B4D) : const Color(0xffECEFF5);
    final primaryText = isDark ? Colors.white : Colors.black;
    final iconColor = isDark ? Colors.white : AppColor.primaryColor;

    return SizedBox(
      height: h,
      child: Tooltip(
        message: 'الجولة التعليمية لدورة الوارد والصادر',
        child: ElevatedButton(
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            minimumSize: Size(0, h),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            backgroundColor: subtleSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          onPressed: onPressed,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showLabel) ...[
                Text(
                  'دليل',
                  style: TextStyle(
                    color: primaryText,
                    fontSize: font,
                  ),
                ),
                const SizedBox(width: 6),
              ],
              Icon(
                Icons.tour_outlined,
                color: iconColor,
                size: icon,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class InboxFilterItem<T> {
  final T value;
  final String label;
  final IconData icon;
  final Color? iconColor;

  const InboxFilterItem({
    required this.value,
    required this.label,
    required this.icon,
    this.iconColor,
  });
}

class InboxFilterDropdown<T> extends StatelessWidget {
  final T value;
  final List<InboxFilterItem<T>> items;
  final ValueChanged<T?> onChanged;
  final String? tooltip;

  const InboxFilterDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final h = InboxToolbarMetrics.heightFor(screenW);
    final font = InboxToolbarMetrics.fontSizeFor(screenW);
    final iconSize = InboxToolbarMetrics.iconSizeFor(screenW);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final subtleSurface =
        isDark ? const Color(0xFF243B4D) : const Color(0xffECEFF5);
    final borderColor = isDark ? Colors.white24 : Colors.grey.shade300;
    final textColor = isDark ? Colors.white : Colors.grey.shade800;
    final dropdownBg = isDark ? const Color(0xFF1E3A4A) : Colors.white;

    final selectedItem = items.firstWhere(
      (item) => item.value == value,
      orElse: () {
        if (value == 'all') {
          return items.firstWhere(
            (item) => item.value == 'الكل',
            orElse: () => items.first,
          );
        }
        return items.first;
      },
    );

    final widget = SizedBox(
      height: h,
      child: Container(
        decoration: BoxDecoration(
          color: subtleSurface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor, width: 1),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        alignment: Alignment.center,
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            value: selectedItem.value,
            dropdownColor: dropdownBg,
            borderRadius: BorderRadius.circular(12),
            elevation: 4,
            isDense: true,
            icon: Padding(
              padding: const EdgeInsetsDirectional.only(start: 4),
              child: Icon(
                Icons.keyboard_arrow_down_rounded,
                size: iconSize * 1.1,
                color: textColor,
              ),
            ),
            style: TextStyle(
              fontSize: font,
              fontWeight: FontWeight.w600,
              color: textColor,
              fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
            ),
            selectedItemBuilder: (BuildContext context) {
              return items.map<Widget>((item) {
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      item.icon,
                      size: iconSize,
                      color: item.iconColor ??
                          (isDark
                              ? AppColor.secondaryColor
                              : AppColor.primaryColor),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      item.label,
                      style: TextStyle(
                        fontSize: font,
                        fontWeight: FontWeight.w600,
                        color: textColor,
                      ),
                    ),
                  ],
                );
              }).toList();
            },
            items: items.map<DropdownMenuItem<T>>((item) {
              final isCurrent = item.value == selectedItem.value;
              return DropdownMenuItem<T>(
                value: item.value,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      item.icon,
                      size: iconSize,
                      color: item.iconColor ??
                          (isDark
                              ? AppColor.secondaryColor
                              : AppColor.primaryColor),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      item.label,
                      style: TextStyle(
                        fontSize: font,
                        fontWeight:
                            isCurrent ? FontWeight.bold : FontWeight.w500,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    if (isCurrent) ...[
                      const SizedBox(width: 8),
                      Icon(
                        Icons.check_rounded,
                        size: iconSize * 0.8,
                        color: isDark ? AppColor.secondaryColor : Colors.green,
                      ),
                    ],
                  ],
                ),
              );
            }).toList(),
            onChanged: onChanged,
          ),
        ),
      ),
    );

    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(
        message: tooltip!,
        child: widget,
      );
    }
    return widget;
  }
}

