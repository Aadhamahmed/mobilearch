import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/drawer_inbox_tree.dart';

class DrawerSaderTree extends StatelessWidget {
  final bool extended;
  final bool isDark;
  final String? badge;

  const DrawerSaderTree({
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
        title: 'الصادر',
        icon: Icons.file_upload,
        expanded: controller.isSaderMenuExpanded.value,
        selectedPageIndex: controller.selectedPage.value,
        onToggle: controller.toggleSaderMenu,
        onSelectPage: controller.changePage,
        items: [
          DrawerInboxTreeItem(
            label: 'الصادر حديثاً',
            pageIndex: MainPageController.saderRecentPage,
            badge: badge,
          ),
          const DrawerInboxTreeItem(
            label: 'أرشيف الصادر',
            pageIndex: MainPageController.saderArchivePage,
          ),
        ],
      );
    });
  }
}
