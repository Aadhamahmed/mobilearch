import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/core/auth/remember_me_session.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/constant/routes.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:awesome_dialog/awesome_dialog.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/drawer_item.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/drawer_profile_header.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/drawer_sader_tree.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/drawer_wared_tree.dart';
import 'package:newmsdcarcheive/core/services/workflow_tour_service.dart';

class Mainpage extends GetView<MainPageController> {
  const Mainpage({super.key});

  @override
  Widget build(BuildContext context) {
    final tourService = Get.isRegistered<WorkflowTourService>()
        ? Get.find<WorkflowTourService>()
        : Get.put(WorkflowTourService());
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final double width = Get.width;

    return SafeArea(
      child: Scaffold(
        body: Row(
          children: [
            Obx(() {
              final bool drawerOpen = controller.isDrawerExpanded.value;
              final int selected = controller.selectedPage.value;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                width: drawerOpen ? 250 : 70,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF002B46) : AppColor.thirdColor,
                  border: Border(
                    left: BorderSide(
                      width: 4,
                      color: Colors.black.withValues(alpha: 0.1),
                    ),
                  ),
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final bool extended = constraints.maxWidth >= 180;
                    return Column(
                      children: [
                        DrawerProfileHeader(
                          extended: extended,
                          isDark: isDark,
                        ),
                    Expanded(
                      child: SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (controller.userRole.value == 3) ...[
                              Obx(
                                () => KeyedSubtree(
                                  key: tourService.waredTreeKey,
                                  child: DrawerWaredTree(
                                    extended: extended,
                                    isDark: isDark,
                                    badge: controller.waredTotalCount.value > 0
                                        ? controller.waredTotalCount.value
                                            .toString()
                                        : null,
                                  ),
                                ),
                              ),
                              Obx(
                                () => KeyedSubtree(
                                  key: tourService.saderTreeKey,
                                  child: DrawerSaderTree(
                                    extended: extended,
                                    isDark: isDark,
                                    badge: controller.saderTotalCount.value > 0
                                        ? controller.saderTotalCount.value
                                            .toString()
                                        : null,
                                  ),
                                ),
                              ),
                            ],
                            ...controller.menuItems
                                .map((item) => DrawerItem(
                                      exit: false,
                                      icon: item['icon'] as IconData,
                                      label: item['label'] as String,
                                      extended: extended,
                                      selected:
                                          selected == item['pageIndex'] as int,
                                      trailing: extended
                                          ? item['badge'] != null
                                              ? _buildBadge(
                                                  item['badge'] as String,
                                                  isDark,
                                                  selected ==
                                                      item['pageIndex'] as int)
                                              : null
                                          : null,
                                      onTap: () {
                                        controller.changePage(
                                            item['pageIndex'] as int);
                                      },
                                    ))
                                ,
                          ],
                        ),
                      ),
                    ),

                    DrawerItem(
                      exit: true,
                      icon: Icons.logout,
                      label: 'خروج',
                      extended: extended,
                      selected: false,
                      onTap: () {
                        Future<void> logout() async {
                          await RememberMeSession.clearOnLogout(
                            Get.find<MyServices>().sharedPreferences,
                          );
                          Get.offAllNamed(AppRoute.login);
                        }

                        AwesomeDialog(
                                context: context,
                                width: width > 500 ? 380 : width * 0.85,
                                dialogType: DialogType.warning,
                                animType: AnimType.bottomSlide,
                                title: 'تأكيد الخروج',
                                desc: 'هل تريد تسجيل الخروج؟',
                                btnCancel: ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFFDC2626),
                                    padding: const EdgeInsets.symmetric(vertical: 10),
                                    shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8)),
                                  ),
                                  onPressed: () {
                                    Navigator.of(context).pop();
                                    logout();
                                  },
                                  child: const Text('خروج',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      )),
                                ),
                                btnOk: ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.grey.shade600,
                                    padding: const EdgeInsets.symmetric(vertical: 10),
                                    shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8)),
                                  ),
                                  onPressed: () => Navigator.of(context).pop(),
                                  child: const Text('إلغاء',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      )),
                                ),
                                btnCancelOnPress: () {
                                  logout();
                                },
                                btnOkOnPress: () {})
                            .show();
                      },
                    ),
                    IconButton(
                      icon: Icon(
                          drawerOpen
                              ? Icons.arrow_back_ios
                              : Icons.arrow_forward_ios,
                          color: isDark ? Colors.white : AppColor.primaryColor),
                      onPressed: controller.toggleDrawer,
                    ),
                      ],
                    );
                  },
                ),
              );
            }),
            Expanded(
              child: Obx(
                () => controller.rolePages[controller.selectedPage.value],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBadge(String value, bool isDark, bool selected) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: const Color(0xFFE53935),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        value,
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
}
