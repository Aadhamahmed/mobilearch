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
import 'package:newmsdcarcheive/view/screen/general_statistics_page.dart';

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
        resizeToAvoidBottomInset: false,
        body: Row(
          children: [
            Obx(() {
              final bool drawerOpen = controller.isDrawerExpanded.value;
              final int selected = controller.selectedPage.value;
              final borderColor = isDark
                  ? Colors.white.withValues(alpha: 0.14)
                  : AppColor.primaryColor.withValues(alpha: 0.16);

              final borderRadius = drawerOpen
                  ? const BorderRadius.only(
                      topLeft: Radius.circular(24),
                      bottomLeft: Radius.circular(24),
                    )
                  : BorderRadius.circular(20);

              final margin = drawerOpen
                  ? EdgeInsets.zero
                  : const EdgeInsetsDirectional.fromSTEB(6, 6, 4, 6);

              final border = drawerOpen
                  ? Border(
                      left: BorderSide(color: borderColor, width: 1.2),
                      top: BorderSide.none,
                      bottom: BorderSide.none,
                      right: BorderSide.none,
                    )
                  : Border.all(color: borderColor, width: 1.2);

              return AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeInOut,
                width: drawerOpen ? 250 : 70,
                margin: margin,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF002B46) : AppColor.thirdColor,
                  borderRadius: borderRadius,
                  border: border,
                  boxShadow: [
                    BoxShadow(
                      color: isDark
                          ? Colors.black.withValues(alpha: 0.35)
                          : Colors.black.withValues(alpha: 0.06),
                      blurRadius: 10,
                      offset: drawerOpen
                          ? const Offset(-2, 0)
                          : const Offset(0, 2),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: borderRadius,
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
                              if (controller.isLeadership)
                                DrawerItem(
                                  exit: false,
                                  icon: Icons.grid_view_rounded,
                                  label: 'لوحة المعلومات',
                                  extended: extended,
                                  selected: selected ==
                                      MainPageController.statsPage,
                                  onTap: () {
                                    controller.fetchActiveAds(force: true);
                                    if (controller.selectedPage.value ==
                                        MainPageController.statsPage) {
                                      GeneralStatisticsPage.reloadDashboard(
                                          forceAds: true);
                                    } else {
                                      controller.changePage(
                                          MainPageController.statsPage);
                                    }
                                  },
                                ),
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
                            ...controller.menuItems.map((item) {
                              final pageIndex = item['pageIndex'] as int;
                              final isSelected = selected == pageIndex;
                              final highlightPulse =
                                  item['highlightPulse'] == true;
                              final badge = item['badge'] as String?;
                              return DrawerItem(
                                exit: false,
                                icon: item['icon'] as IconData,
                                label: item['label'] as String,
                                extended: extended,
                                selected: isSelected,
                                highlightPulse: highlightPulse,
                                trailing: extended && badge != null
                                    ? _buildBadge(
                                        badge,
                                        isDark,
                                        isSelected,
                                        highlightPulse: highlightPulse,
                                      )
                                    : null,
                                collapsedBadge: badge,
                                onTap: () {
                                  controller.changePage(pageIndex);
                                },
                              );
                            }),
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
                          if (Get.isRegistered<MainPageController>()) {
                            Get.delete<MainPageController>(force: true);
                          }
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
              ),
            );
            }),
            Expanded(
              child: Obx(
                () {
                  final index = controller.selectedPage.value;
                  return KeyedSubtree(
                    key: ValueKey('main_role_page_$index'),
                    child: controller.rolePages[index],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBadge(
    String value,
    bool isDark,
    bool selected, {
    bool highlightPulse = false,
  }) {
    final badgeColor = highlightPulse && !selected
        ? (isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706))
        : AppColor.secondaryColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: badgeColor,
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
