// ignore_for_file: public_member_api_docs, sort_constructors_first
import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

class TabRow extends StatelessWidget {
  final IconData icon;
  final IconData? selectedIcon;
  final String label;
  /// إن وُجد وأكبر من 0 يظهر شارة دائرية باللون الأساسي بجوار الاسم.
  final int? badgeCount;
  /// علامة صح بعد الاسم — تُستخدم لتنبيه وجود قرار قائد أو رأي نائب.
  final bool showCheckIcon;

  const TabRow({
    super.key,
    required this.icon,
    this.selectedIcon,
    required this.label,
    this.badgeCount,
    this.showCheckIcon = false,
  });

  @override
  Widget build(BuildContext context) {
    return Tab(
      child: Builder(
        builder: (context) {
          final TabController tabController = DefaultTabController.of(context);

          return AnimatedBuilder(
            animation: tabController,
            builder: (context, child) {
              final isSelected = _isCurrentTab(context, tabController);

              return FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.center,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      transitionBuilder: (child, animation) {
                        return ScaleTransition(
                          scale: animation,
                          child: child,
                        );
                      },
                      child: Icon(
                        isSelected && selectedIcon != null
                            ? selectedIcon!
                            : icon,
                        size: 20,
                        key: ValueKey(isSelected),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      label,
                      maxLines: 1,
                      softWrap: false,
                    ),
                    if (showCheckIcon) ...[
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.check_circle,
                        size: 18,
                        color: AppColor.primaryColor,
                      ),
                    ],
                    if (badgeCount != null && badgeCount! > 0) ...[
                      const SizedBox(width: 4),
                      _CountBadge(count: badgeCount!),
                    ],
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  bool _isCurrentTab(BuildContext context, TabController tabController) {
    final TabBar? tabBar = context.findAncestorWidgetOfExactType<TabBar>();
    if (tabBar == null) return false;

    final tabs = tabBar.tabs;
    for (int i = 0; i < tabs.length; i++) {
      final tab = tabs[i];
      if (tab is TabRow &&
          tab.icon == icon &&
          tab.selectedIcon == selectedIcon &&
          tab.label == label &&
          tab.badgeCount == badgeCount &&
          tab.showCheckIcon == showCheckIcon) {
        return i == tabController.index;
      }
    }

    return false;
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final text = count > 99 ? '99+' : '$count';
    return Container(
      constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
      padding: EdgeInsets.symmetric(
        horizontal: text.length > 1 ? 4 : 0,
      ),
      decoration: const BoxDecoration(
        color: AppColor.primaryColor,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.bold,
          height: 1,
        ),
      ),
    );
  }
}
