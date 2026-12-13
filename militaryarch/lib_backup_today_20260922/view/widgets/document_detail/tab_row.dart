// ignore_for_file: public_member_api_docs, sort_constructors_first
import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

class TabRow extends StatelessWidget {
  final IconData icon;
  final IconData? selectedIcon;
  final String label;
  /// إن وُجد وأكبر من 0 يظهر شارة دائرية باللون الأساسي بجوار الاسم.
  final int? badgeCount;

  const TabRow({
    super.key,
    required this.icon,
    this.selectedIcon,
    required this.label,
    this.badgeCount,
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

              return AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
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
                        size: 22,
                        key: ValueKey(isSelected),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (badgeCount != null && badgeCount! > 0) ...[
                      const SizedBox(width: 6),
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
          tab.badgeCount == badgeCount) {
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
      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
      padding: EdgeInsets.symmetric(
        horizontal: text.length > 1 ? 5 : 0,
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
          fontSize: 11,
          fontWeight: FontWeight.bold,
          height: 1,
        ),
      ),
    );
  }
}
