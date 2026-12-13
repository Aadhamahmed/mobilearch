import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

class DrawerInboxTreeItem {
  const DrawerInboxTreeItem({
    required this.label,
    required this.pageIndex,
    this.badge,
  });

  final String label;
  final int pageIndex;
  final String? badge;
}

/// قسم قابل للطي في القائمة الجانبية (الوارد / الصادر) مع صفحاته الفرعية.
/// الأب: فرد/قفل فقط (السهم يتغير) — من غير تمييز selected.
/// الابن: هو اللي بيتعلم عند الاختيار.
class DrawerInboxTree extends StatelessWidget {
  const DrawerInboxTree({
    super.key,
    required this.extended,
    required this.isDark,
    required this.title,
    required this.icon,
    required this.expanded,
    required this.selectedPageIndex,
    required this.items,
    required this.onToggle,
    required this.onSelectPage,
    this.badge,
  });

  final bool extended;
  final bool isDark;
  final String title;
  final IconData icon;
  final bool expanded;
  final int selectedPageIndex;
  final List<DrawerInboxTreeItem> items;
  final VoidCallback onToggle;
  final ValueChanged<int> onSelectPage;
  final String? badge;

  Color get _iconColor => isDark ? Colors.white : AppColor.primaryColor;

  @override
  Widget build(BuildContext context) {
    if (!extended) return _buildCollapsedParent();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildParentTile(),
        if (expanded)
          for (final item in items)
            _buildSubItem(
              label: item.label,
              pageIndex: item.pageIndex,
              selected: selectedPageIndex == item.pageIndex,
              badge: item.badge,
            ),
      ],
    );
  }

  Widget _buildCollapsedParent() {
    final bgColor = isDark ? const Color(0xFF002B46) : AppColor.thirdColor;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            if (items.isNotEmpty) onSelectPage(items.first.pageIndex);
          },
          child: SizedBox(
            height: 48,
            child: Center(
              child: SizedBox(
                width: 28,
                height: 28,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Center(child: Icon(icon, color: _iconColor, size: 24)),
                    if (badge != null)
                      PositionedDirectional(
                        top: -5,
                        end: -7,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 1),
                          constraints: const BoxConstraints(
                            minWidth: 17,
                            minHeight: 17,
                          ),
                          decoration: BoxDecoration(
                            color: AppColor.secondaryColor,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: bgColor,
                              width: 1.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.2),
                                blurRadius: 3,
                                offset: const Offset(0, 1),
                              ),
                            ],
                          ),
                          child: Text(
                            badge!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              height: 1.1,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildParentTile() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onToggle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Row(
              children: [
                Icon(icon, color: _iconColor, size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      color: isDark ? Colors.white : AppColor.primaryColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (!expanded && badge != null) ...[
                  const SizedBox(width: 8),
                  _buildBadgeWidget(badge!),
                ],
                Icon(
                  expanded
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  color: _iconColor,
                  size: 20,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBadgeWidget(String text) {
    return Container(
      margin: const EdgeInsets.only(left: 4),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColor.secondaryColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.bold,
          fontSize: 11,
          height: 1.1,
        ),
      ),
    );
  }

  Widget _buildSubItem({
    required String label,
    required int pageIndex,
    required bool selected,
    String? badge,
  }) {
    final unselectedColor = isDark ? Colors.white70 : AppColor.primaryColor;
    final selectedTextColor =
        isDark ? AppColor.secondaryColor : AppColor.primaryColor;
    final selectedDotColor =
        isDark ? AppColor.secondaryColor : AppColor.primaryColor;

    return Padding(
      padding: const EdgeInsets.only(right: 16, left: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => onSelectPage(pageIndex),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: selected
                ? BoxDecoration(
                    color: isDark
                        ? AppColor.secondaryColor.withValues(alpha: 0.18)
                        : AppColor.primaryColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isDark
                          ? AppColor.secondaryColor.withValues(alpha: 0.55)
                          : AppColor.primaryColor.withValues(alpha: 0.35),
                    ),
                  )
                : null,
            child: Row(
              children: [
                Container(
                  width: 6,
                  height: 6,
                  margin: const EdgeInsets.only(left: 8),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? selectedDotColor : Colors.grey.shade400,
                  ),
                ),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? selectedTextColor : unselectedColor,
                    ),
                  ),
                ),
                if (badge != null) ...[
                  const SizedBox(width: 6),
                  _buildBadgeWidget(badge),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
