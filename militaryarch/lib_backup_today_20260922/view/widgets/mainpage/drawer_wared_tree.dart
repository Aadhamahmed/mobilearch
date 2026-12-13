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

  @override
  Widget build(BuildContext context) {
    final controller = Get.find<MainPageController>();

    return Obx(() {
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
          const DrawerInboxTreeItem(
            label: 'أرشيف الوارد',
            pageIndex: MainPageController.waredArchivePage,
          ),
        ],
      );
    });
  }
}
