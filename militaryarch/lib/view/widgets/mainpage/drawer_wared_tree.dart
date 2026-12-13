import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/drawer_inbox_tree.dart';

class DrawerWaredTree extends StatelessWidget {
  final bool extended;
  final bool isDark;
  final String? badge;

  const DrawerWaredTree({
    super.key,
    required this.extended,
    required this.isDark,
    this.badge,
  });

  static String waredArchiveLabel({required bool isLeadership}) =>
      isLeadership ? 'أرشيف الوارد' : 'وارد تم توزيعه';

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<MainPageController>();

    return Obx(() {
      final dirBranchCount = controller.waredDirectionBranchCount.value;
      final dirBranchBadge =
          dirBranchCount > 0 ? dirBranchCount.toString() : null;
      return DrawerInboxTree(
        extended: extended,
        isDark: isDark,
        badge: badge,
        title: 'الوارد',
        icon: Icons.file_download,
        expanded: controller.isWaredMenuExpanded.value,
        selectedPageIndex: controller.selectedPage.value,
        onToggle: controller.toggleWaredMenu,
        onSelectPage: controller.changePage,
        items: [
          DrawerInboxTreeItem(
            label: 'الوارد حديثاً',
            pageIndex: MainPageController.waredRecentPage,
            badge: badge,
          ),
          if (controller.canSeeWaredNoBriefing)
            const DrawerInboxTreeItem(
              label: 'وارد بدون إحاطة',
              pageIndex: MainPageController.waredNoBriefingPage,
            ),
          DrawerInboxTreeItem(
            label: waredArchiveLabel(isLeadership: controller.isLeadership),
            pageIndex: MainPageController.waredArchivePage,
          ),
          if (!controller.isLeadership)
            DrawerInboxTreeItem(
              label: 'وارد اتجاه/الفرع',
              pageIndex: MainPageController.waredDirectionBranchPage,
              badge: dirBranchBadge,
            ),
        ],
      );
    });
  }
}
