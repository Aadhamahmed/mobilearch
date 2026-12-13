import 'package:flutter_date_pickers/flutter_date_pickers.dart' as dp;
import 'package:get/get.dart';
import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/database/db_handler.dart';
import 'package:newmsdcarcheive/view/screen/admin/admin_changepassword_page.dart';
import 'package:newmsdcarcheive/view/screen/admin/admin_configuration_page.dart';
import 'package:newmsdcarcheive/view/screen/office/export_page_sader.dart';
import 'package:newmsdcarcheive/view/screen/office/export_page_wared.dart';
import 'package:newmsdcarcheive/view/screen/office/import_page_sader.dart';
import 'package:newmsdcarcheive/view/screen/signature_page.dart';
import 'package:newmsdcarcheive/view/screen/inbox_page_sader.dart';
import 'package:newmsdcarcheive/view/screen/inbox_page_sader_archive.dart';
import 'package:newmsdcarcheive/view/screen/inbox_page_wared.dart';
import 'package:newmsdcarcheive/view/screen/inbox_page_wared_no_briefing.dart';
import 'package:newmsdcarcheive/view/screen/inbox_page_wared_archive.dart';
import 'package:newmsdcarcheive/view/screen/commander_settings_page.dart';
import 'package:newmsdcarcheive/view/screen/office/import_page_wared.dart';
import 'package:newmsdcarcheive/view/screen/admin/additional_definitions_page.dart';
import 'package:newmsdcarcheive/view/screen/admin/import_definition_page.dart';
import 'package:newmsdcarcheive/view/screen/admin/import_signatures_page.dart';
import 'package:newmsdcarcheive/core/api/real_api_mapper.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_sader.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_wared.dart';
import 'dart:convert';

import '../view/screen/about_app_page.dart';

class MainPageController extends GetxController {
  static const int waredRecentPage = 0;
  static const int waredNoBriefingPage = 1;
  static const int waredArchivePage = 2;
  static const int saderRecentPage = 3;
  static const int saderArchivePage = 4;
  static const int signaturesPage = 5;
  static const int settingsPage = 6;
  static const int aboutPage = 7;

  final MyServices services = Get.find<MyServices>();
  RxBool isDrawerExpanded = true.obs;
  RxBool isWaredMenuExpanded = true.obs;
  RxBool isSaderMenuExpanded = true.obs;
  RxInt selectedPage = 0.obs;
  RxInt userRole = 0.obs;

  // Badge counts for different user roles
  RxInt waredDistributedCount = 0.obs;
  RxInt saderConfirmedCount = 0.obs;
  RxInt waredTotalCount = 0.obs;
  RxInt saderTotalCount = 0.obs;

  /// فترة التاريخ المحفوظة لصفحة الصادر
  final Rx<dp.DatePeriod?> sharedInboxDatePeriod = Rx<dp.DatePeriod?>(null);

  late final List<Widget> rolePages;
  bool _loadingBadges = false;

  @override
  void onInit() {
    super.onInit();
    loadUserData();
    _initDefaultInboxDatePeriod();
    rolePages = _buildPagesForRole();
    loadBadgeCounts();
  }

  void _initDefaultInboxDatePeriod() {
    if (sharedInboxDatePeriod.value != null || userRole.value != 3) return;
    final range = RealApiMapper.defaultFilterDateRange();
    sharedInboxDatePeriod.value = dp.DatePeriod(range.from, range.to);
  }

  void loadUserData() {
    try {
      final userDataString = services.sharedPreferences.getString('user_data');
      if (userDataString != null) {
        final userData = json.decode(userDataString);
        userRole.value = userData['role'] as int;
        // Always start with first page
        selectedPage.value = 0;
      }
    } catch (e) {}
  }

  Future<void> loadBadgeCounts() async {
    if (_loadingBadges) return;
    _loadingBadges = true;
    try {
      if (userRole.value == 3) {
        await _ensureInboxListsLoadedForBadges();
        updateInboxBadgeCounts();
        return;
      }

      final badges = await getBadge();

      if (userRole.value == 2) {
        waredDistributedCount.value = badges['wared_distributed'] ?? 0;
        saderConfirmedCount.value = badges['sader_confirmed'] ?? 0;
      }
    } finally {
      _loadingBadges = false;
    }
  }

  /// صفوف جدول الوارد/الصادر (بعد الفلاتر) ما عدا المعدّلة محلياً.
  static bool isLocallyChanged(dynamic isChanged) {
    if (isChanged is num) return isChanged.toInt() == 1;
    return int.tryParse(isChanged?.toString() ?? '') == 1;
  }

  void updateInboxBadgeCounts() {
    if (userRole.value != 3) return;
    waredTotalCount.value = _waredInboxBadgeCount();
    saderTotalCount.value = _saderInboxBadgeCount();
  }

  int _waredInboxBadgeCount() {
    if (!Get.isRegistered<InboxControllerWared>()) return 0;
    final docs = Get.find<InboxControllerWared>().documents;
    return docs.where((d) => !isLocallyChanged(d.isChanged)).length;
  }

  int _saderInboxBadgeCount() {
    if (!Get.isRegistered<InboxControllerSader>()) return 0;
    final docs = Get.find<InboxControllerSader>().documents;
    return docs.where((d) => !isLocallyChanged(d.isChanged)).length;
  }

  Future<void> _ensureInboxListsLoadedForBadges() async {
    if (Get.isRegistered<InboxControllerWared>()) {
      final wared = Get.find<InboxControllerWared>();
      wared.ensureDefaultDatePeriod();
      if (wared.documents.isEmpty) {
        await wared.loadDocuments();
      } else {
        await wared.applyAllFilters();
      }
    }
    if (Get.isRegistered<InboxControllerSader>()) {
      final sader = Get.find<InboxControllerSader>();
      sader.ensureDefaultDatePeriod();
      if (sader.documents.isEmpty) {
        await sader.loadDocuments();
      } else {
        await sader.applyAllFilters();
      }
    }
  }

  // Method to refresh badge counts (can be called after data changes)
  Future<void> refreshBadgeCounts() async {
    await loadBadgeCounts();
  }

  Future<Map<String, int>> getBadge() async {
    final SqlDb db = SqlDb();
    Map<String, int> badges = {};

    try {
      if (userRole.value == 2) {
        // For office role: count distributed but NOT exported documents
        var distributedWared = await db.readData(
            "SELECT COUNT(*) as count FROM documents WHERE is_distributed = 1 AND (exported_date IS NULL OR exported_date = '')");
        var confirmedSader = await db.readData(
            "SELECT COUNT(*) as count FROM documentsSader WHERE (is_confirmed = 2 OR is_confirmed = 1) AND (exported_date IS NULL OR exported_date = '')");

        badges['wared_distributed'] = distributedWared.first['count'] ?? 0;
        badges['sader_confirmed'] = confirmedSader.first['count'] ?? 0;
      } else if (userRole.value == 3) {
        await _ensureInboxListsLoadedForBadges();
        badges['wared_total'] = _waredInboxBadgeCount();
        badges['sader_total'] = _saderInboxBadgeCount();
      }
    } catch (e) {}

    return badges;
  }

  void toggleDrawer() {
    isDrawerExpanded.value = !isDrawerExpanded.value;
  }

  void toggleWaredMenu() {
    isWaredMenuExpanded.value = !isWaredMenuExpanded.value;
  }

  void toggleSaderMenu() {
    isSaderMenuExpanded.value = !isSaderMenuExpanded.value;
  }

  bool get canSeeWaredNoBriefing {
    try {
      final loginUserJson = services.sharedPreferences.getString('login_user');
      if (loginUserJson == null || loginUserJson.isEmpty) return false;

      final loginUser = Map<String, dynamic>.from(
        json.decode(loginUserJson) as Map,
      );
      final hiaUnitCode =
          RealApiMapper.normalizeNumericId(loginUser['hia_unit_code']);
      final mgrLevel = RealApiMapper.normalizeNumericId(loginUser['mgr_level']);

      // إدارة النظم + الجهة الإضافية — مديري المستوى 1 فقط
      const allowedUnits = {'8880000015', '1050000000'};
      return allowedUnits.contains(hiaUnitCode) && mgrLevel == '1';
    } catch (_) {
      return false;
    }
  }

  void changePage(int index) {
    // شرط «وارد بدون إحاطة» خاص بدور القائد فقط — عند الأدمن index 1 = تهيئة البيانات.
    if (userRole.value == 3 &&
        index == waredNoBriefingPage &&
        !canSeeWaredNoBriefing) {
      selectedPage.value = waredRecentPage;
      isWaredMenuExpanded.value = true;
      return;
    }
    if (index >= 0 && index < pages.length) {
      selectedPage.value = index;
      if (userRole.value != 3) return;
      if (index >= waredRecentPage && index <= waredArchivePage) {
        isWaredMenuExpanded.value = true;
      } else if (index >= saderRecentPage && index <= saderArchivePage) {
        isSaderMenuExpanded.value = true;
      }
    }
  }

  List<Widget> get pages => rolePages;

  List<Widget> _buildPagesForRole() {
    if (userRole.value == 1) {
      return [
        const ImportDefinitionPage(),
        AdminConfigurationPage(),
        const AdditionalDefinitionsPage(),
        ImportSignaturesPage(),
        const ChangeAdminPasswordPage(),
      ];
    } else if (userRole.value == 2) {
      return [
        const ImportLogsPageWared(),
        const ExportLogsPageWared(),
        const ImportLogsPageSader(),
        const ExportLogsPageSader()
      ];
    } else if (userRole.value == 3) {
      return [
        const InboxPageWared(),
        const InboxPageWaredNoBriefing(),
        const InboxPageWaredArchive(),
        const InboxPageSader(),
        const InboxPageSaderArchive(),
        const SettingPage(),
        const CommanderSettingsPage(),
        const AboutAppPage(),
      ];
    }
    return [const SizedBox()];
  }

  List<Map<String, dynamic>> get menuItems {
    if (userRole.value == 1) {
      return [
        {
          'icon': Icons.input_outlined,
          'label': 'استيراد ملف التعريف',
          'pageIndex': 0,
        },
        {
          'icon': Icons.settings,
          'label': 'تهيئة البيانات',
          'pageIndex': 1,
        },
        {
          'icon': Icons.tune,
          'label': 'تعريفات إضافية',
          'pageIndex': 2,
        },
        {
          'icon': Icons.draw,
          'label': ' توقيعات القائد',
          'pageIndex': 3,
        },
        {
          'icon': Icons.lock,
          'label': 'تغيير كلمة المرور',
          'pageIndex': 4,
        },
      ];
    } else if (userRole.value == 2) {
      return [
        {
          'icon': Icons.file_download,
          'label': 'إستيراد الوارد',
          'pageIndex': 0,
        },
        {
          'icon': Icons.file_upload,
          'label': 'تصدير الوارد',
          'badge': waredDistributedCount.value > 0
              ? waredDistributedCount.value.toString()
              : null,
          'pageIndex': 1,
        },
        {
          'icon': Icons.file_download,
          'label': 'إستيراد الصادر',
          'pageIndex': 2,
        },
        {
          'icon': Icons.file_upload,
          'label': 'تصدير الصادر',
          'badge': saderConfirmedCount.value > 0
              ? saderConfirmedCount.value.toString()
              : null,
          'pageIndex': 3,
        },
      ];
    } else if (userRole.value == 3) {
      return [
        {
          'icon': Icons.draw,
          'label': 'التوقيعات',
          'pageIndex': signaturesPage,
        },
        {
          'icon': Icons.settings_outlined,
          'label': 'الإعدادات',
          'pageIndex': settingsPage,
        },
        {
          'icon': Icons.info_outline_rounded,
          'label': 'حول التطبيق',
          'pageIndex': aboutPage,
        },
      ];
    }
    return [];
  }
}
