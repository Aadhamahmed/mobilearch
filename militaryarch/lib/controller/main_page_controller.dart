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
import 'package:newmsdcarcheive/view/screen/inbox_page_wared_direction_branch.dart';
import 'package:newmsdcarcheive/view/screen/commander_settings_page.dart';
import 'package:newmsdcarcheive/view/screen/about_app_page.dart';
import 'package:newmsdcarcheive/view/screen/general_statistics_page.dart';
import 'package:newmsdcarcheive/view/screen/commitments_page.dart';
import 'package:newmsdcarcheive/view/screen/unit_strength_page.dart';
import 'package:newmsdcarcheive/view/screen/office/import_page_wared.dart';
import 'package:newmsdcarcheive/view/screen/admin/additional_definitions_page.dart';
import 'package:newmsdcarcheive/view/screen/admin/import_definition_page.dart';
import 'package:newmsdcarcheive/view/screen/admin/import_signatures_page.dart';
import 'package:newmsdcarcheive/core/api/real_api_mapper.dart';
import 'package:newmsdcarcheive/core/constant/app_version.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_sader.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_wared.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_wared_secondary.dart';
import 'package:newmsdcarcheive/core/api/active_ads_store.dart';
import 'package:newmsdcarcheive/core/api/dio_helper.dart';
import 'package:newmsdcarcheive/core/api/i_api_service.dart';
import 'package:newmsdcarcheive/core/api/app_mode.dart';
import 'package:newmsdcarcheive/core/services/connection_service.dart';
import 'package:newmsdcarcheive/core/services/workflow_tour_service.dart';
import 'package:dio/dio.dart';
import 'dart:convert';

class MainPageController extends GetxController {
  static const int waredRecentPage = 0;
  static const int waredNoBriefingPage = 1;
  static const int waredArchivePage = 2;
  static const int saderRecentPage = 3;
  static const int saderArchivePage = 4;
  static const int signaturesPage = 5;
  static const int settingsPage = 6;
  static const int aboutPage = 7;
  static const int statsPage = 8;
  static const int commitmentsPage = 9;
  static const int unitStrengthPage = 10;
  static const int waredDirectionBranchPage = 11;

  /// مفتاح حفظ رقم آخر إصدار اطلع المستخدم على تحديثاته في صفحة «حول التطبيق».
  static const String aboutUpdatesSeenVersionKey = 'about_app_seen_version';

  final MyServices services = Get.find<MyServices>();
  RxBool isDrawerExpanded = true.obs;
  RxBool isWaredMenuExpanded = true.obs;
  RxBool isSaderMenuExpanded = true.obs;
  RxInt selectedPage = 0.obs;
  int? _pendingPage;
  RxInt userRole = 0.obs;

  /// هل توجد تحديثات جديدة في «حول التطبيق» لم يطلع عليها المستخدم بعد؟
  final RxBool hasUnseenAboutUpdates = false.obs;

  int get aboutUpdatesCount =>
      AboutAppPage.updatesCountFor(isLeadership: isLeadership);

  bool get showAboutUpdateIndicator =>
      hasUnseenAboutUpdates.value && aboutUpdatesCount > 0;

  // Badge counts for different user roles
  RxInt waredDistributedCount = 0.obs;
  RxInt saderConfirmedCount = 0.obs;
  RxInt waredTotalCount = 0.obs;
  RxInt waredDirectionBranchCount = 0.obs;
  RxInt saderTotalCount = 0.obs;

  /// فترة التاريخ المحفوظة لصفحة الصادر
  final Rx<dp.DatePeriod?> sharedInboxDatePeriod = Rx<dp.DatePeriod?>(null);

  late final List<Widget> rolePages;
  bool _loadingBadges = false;
  final RxString _sqliteMgrLevel = ''.obs;

  String get mgrLevel {
    try {
      final directPref = services.sharedPreferences.getString('mgr_level');
      final normalizedPref = RealApiMapper.normalizeNumericId(directPref);
      if (normalizedPref.isNotEmpty) {
        return normalizedPref;
      }
    } catch (_) {}

    try {
      final loginUserJson = services.sharedPreferences.getString('login_user');
      if (loginUserJson != null && loginUserJson.isNotEmpty) {
        final loginUser = json.decode(loginUserJson);
        if (loginUser is Map) {
          final level = RealApiMapper.normalizeNumericId(
            loginUser['mgr_level'] ?? loginUser['MGR_LEVEL'],
          );
          if (level.isNotEmpty) return level;
        }
      }
    } catch (_) {}

    try {
      final userDataJson = services.sharedPreferences.getString('user_data');
      if (userDataJson != null && userDataJson.isNotEmpty) {
        final userData = json.decode(userDataJson);
        if (userData is Map) {
          final level = RealApiMapper.normalizeNumericId(
            userData['mgr_level'] ?? userData['MGR_LEVEL'],
          );
          if (level.isNotEmpty) return level;
        }
      }
    } catch (_) {}

    final sqliteLevel = _sqliteMgrLevel.value;
    if (sqliteLevel.isNotEmpty) {
      return sqliteLevel;
    }

    return '';
  }

  bool get isLeadership => mgrLevel == '1' || mgrLevel == '2';
  bool get isRegularOfficer => userRole.value == 3 && !isLeadership;

  @override
  void onInit() {
    super.onInit();
    ActiveAdsStore.initFromCache();
    loadUserData();
    loadAboutUpdateSeenState();
    _checkSqliteMgrLevelIfNeeded();
    _initDefaultInboxDatePeriod();
    rolePages = _buildPagesForRole();
    loadBadgeCounts();
  }

  /// تحميل حالة الاطلاع على تحديثات الإصدار الحالي في صفحة «حول التطبيق».
  void loadAboutUpdateSeenState() {
    if (aboutUpdatesCount <= 0) {
      hasUnseenAboutUpdates.value = false;
      return;
    }
    try {
      final seenVersion =
          services.sharedPreferences.getString(aboutUpdatesSeenVersionKey);
      hasUnseenAboutUpdates.value = seenVersion != AppVersion.display;
    } catch (_) {
      hasUnseenAboutUpdates.value = true;
    }
  }

  /// تمييز تحديثات الإصدار الحالي كمقروءة عند دخول المستخدم صفحة «حول التطبيق».
  Future<void> markAboutUpdatesAsSeen() async {
    if (!hasUnseenAboutUpdates.value) return;
    hasUnseenAboutUpdates.value = false;
    try {
      await services.sharedPreferences.setString(
        aboutUpdatesSeenVersionKey,
        AppVersion.display,
      );
    } catch (_) {}
  }

  Future<void> _checkSqliteMgrLevelIfNeeded() async {
    if (mgrLevel.isNotEmpty) return;
    try {
      final db = SqlDb();
      final rows = await db.readData(
        'SELECT mgr_level FROM users WHERE role = 3 LIMIT 1',
      );
      if (rows.isNotEmpty) {
        final lvl = RealApiMapper.normalizeNumericId(rows.first['mgr_level']);
        if (lvl.isNotEmpty) {
          _sqliteMgrLevel.value = lvl;
          if (userRole.value == 3 &&
              isLeadership &&
              selectedPage.value == waredRecentPage) {
            selectedPage.value = statsPage;
          }
        }
      }
    } catch (_) {}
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
        // القائد (دور 3): المدير والنائب يبدآن من لوحة المعلومات، بينما باقي الضباط يبدأون من الوارد حديثاً (0)
        if (userRole.value == 3) {
          selectedPage.value = isLeadership ? statsPage : waredRecentPage;
        } else {
          selectedPage.value = 0;
        }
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
    waredDirectionBranchCount.value = _waredDirectionBranchBadgeCount();
    saderTotalCount.value = _saderInboxBadgeCount();
  }

  int _waredInboxBadgeCount() {
    if (!Get.isRegistered<InboxControllerWared>()) return 0;
    final docs = Get.find<InboxControllerWared>().documents;
    return docs.where((d) => !isLocallyChanged(d.isChanged)).length;
  }

  int _waredDirectionBranchBadgeCount() {
    if (!canSeeWaredDirectionBranch) return 0;
    if (!Get.isRegistered<InboxControllerWaredDirectionBranch>()) return 0;
    return Get.find<InboxControllerWaredDirectionBranch>().newWaredCount.value;
  }

  int _saderInboxBadgeCount() {
    if (!Get.isRegistered<InboxControllerSader>()) return 0;
    final docs = Get.find<InboxControllerSader>().documents;
    return docs
        .where((d) => !isLocallyChanged(d.isChanged) && d.isConfirmed == 0)
        .length;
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
    if (canSeeWaredDirectionBranch &&
        Get.isRegistered<InboxControllerWaredDirectionBranch>()) {
      final dirBranch = Get.find<InboxControllerWaredDirectionBranch>();
      dirBranch.ensureDefaultDatePeriod();
      await dirBranch.loadDocuments();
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

      // إدارة النظم + هيئة تدريب — مديري المستوى 1 فقط
      const allowedUnits = {'8880000015', '1050000000'};
      return allowedUnits.contains(hiaUnitCode) && mgrLevel == '1';
    } catch (_) {
      return false;
    }
  }

  /// فلتر «أمانة بدون إحاطة» — مدير إدارة النظم فقط.
  bool get canSeeWaredNoBriefingAmana {
    try {
      final loginUserJson = services.sharedPreferences.getString('login_user');
      if (loginUserJson == null || loginUserJson.isEmpty) return false;

      final loginUser = Map<String, dynamic>.from(
        json.decode(loginUserJson) as Map,
      );
      final hiaUnitCode =
          RealApiMapper.normalizeNumericId(loginUser['hia_unit_code']);
      final mgrLevel = RealApiMapper.normalizeNumericId(loginUser['mgr_level']);

      return hiaUnitCode == '8880000015' && mgrLevel == '1';
    } catch (_) {
      return false;
    }
  }

  /// «وارد اتجاه/الفرع» — يظهر لجميع مستخدمي دور القائد/الضباط عدا المدير (1) والنائب (2).
  bool get canSeeWaredDirectionBranch => userRole.value == 3 && !isLeadership;

  void changePage(int index) {
    // الضباط العاديين (ليسوا مديرين أو نواب): حجب لوحة المعلومات وإعادة التوجيه للوارد حديثاً
    if (userRole.value == 3 && !isLeadership && index == statsPage) {
      index = waredRecentPage;
    }

    // شرط «وارد بدون إحاطة» خاص بدور القائد فقط — عند الأدمن index 1 = تهيئة البيانات.
    if (userRole.value == 3 &&
        index == waredNoBriefingPage &&
        !canSeeWaredNoBriefing) {
      index = waredRecentPage;
    }

    // «وارد اتجاه/الفرع» محجوب عن المدير والنائب
    if (userRole.value == 3 &&
        index == waredDirectionBranchPage &&
        !canSeeWaredDirectionBranch) {
      index = waredRecentPage;
    }
    if (index < 0 || index >= pages.length) return;

    if (userRole.value == 3 && index == aboutPage) {
      markAboutUpdatesAsSeen();
    }

    // الدليل بيتقفل والصفحة لسه موجودة، وتبديل المحتوى يحصل في الفريم التالي
    // عشان طبقة الدليل وفيديو الإعلان ما يقطعوش الاستبدال في نسخة الـ release.
    _dismissOpenTour();
    final alreadyScheduled = _pendingPage != null;
    _pendingPage = index;
    if (alreadyScheduled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (isClosed) {
        _pendingPage = null;
        return;
      }
      final next = _pendingPage;
      _pendingPage = null;
      if (next == null || next < 0 || next >= pages.length) return;
      _showPage(next);
    });
  }

  void _dismissOpenTour() {
    if (!Get.isRegistered<WorkflowTourService>()) return;
    try {
      Get.find<WorkflowTourService>().dismissTour();
    } catch (_) {}
  }

  void _showPage(int index) {
    selectedPage.value = index;
    if (index == unitStrengthPage) {
      UnitStrengthPage.showUnitTotal();
    }
    if (index == statsPage) {
      if (isLeadership) {
        refreshBadgeCounts();
        fetchActiveAds(force: true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          GeneralStatisticsPage.reloadDashboard(forceAds: true);
        });
      }
    }
    if (userRole.value != 3) return;
    if (index == aboutPage) {
      markAboutUpdatesAsSeen();
    }
    if ((index >= waredRecentPage && index <= waredArchivePage) ||
        index == waredDirectionBranchPage) {
      isWaredMenuExpanded.value = true;
    } else if (index >= saderRecentPage && index <= saderArchivePage) {
      isSaderMenuExpanded.value = true;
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
        isLeadership ? const GeneralStatisticsPage() : const SizedBox(),
        const CommitmentsPage(),
        const UnitStrengthPage(),
        const InboxPageWaredDirectionBranch(),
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
          'badge': showAboutUpdateIndicator
              ? aboutUpdatesCount.toString()
              : null,
          'highlightPulse': showAboutUpdateIndicator,
          'pageIndex': aboutPage,
        },
      ];
    }
    return [];
  }

  bool _isFetchingAds = false;
  DateTime? _lastAdsFetchTime;

  /// جلب الإعلانات النشطة وتحديثها فور الضغط على لوحة المعلومات في الوضع المتصل (Online)
  Future<void> fetchActiveAds({bool force = false}) async {
    final isOnline = Get.isRegistered<ConnectionService>() &&
        Get.find<ConnectionService>().currentMode.value != AppMode.offline;

    if (!isOnline) {
      debugPrint('[ADS] skip fetchActiveAds — وضع أوفلاين');
      if (ActiveAdsStore.activeAds.isEmpty) {
        await ActiveAdsStore.initFromCache();
      }
      ActiveAdsStore.isLoading.value = false;
      ActiveAdsStore.hasLoadedOnce.value = true;
      return;
    }

    final now = DateTime.now();
    if (_isFetchingAds) {
      debugPrint('[ADS] skip fetchActiveAds — طلب سابق ما زال قيد التنفيذ');
      return;
    }
    if (!force &&
        _lastAdsFetchTime != null &&
        now.difference(_lastAdsFetchTime!) < const Duration(milliseconds: 1500)) {
      debugPrint('[ADS] skip fetchActiveAds — تم الجلب منذ أقل من 1.5 ثانية');
      return;
    }
    _isFetchingAds = true;
    _lastAdsFetchTime = now;
    ActiveAdsStore.isLoading.value = true;
    try {
      String depCode = '';
      String mgrLevel = '';

      final loginJson = services.sharedPreferences.getString('login_user');
      if (loginJson != null && loginJson.isNotEmpty) {
        try {
          final user = jsonDecode(loginJson);
          if (user is Map) {
            depCode = RealApiMapper.normalizeNumericId(
              user['calc_tnz_unit_code'] ?? user['CALC_TNZ_UNIT_CODE'],
            );
            if (depCode.isEmpty) {
              depCode = RealApiMapper.normalizeNumericId(
                user['hia_unit_code'] ?? user['HIA_UNIT_CODE'],
              );
            }
            mgrLevel = RealApiMapper.normalizeNumericId(
              user['mgr_level'] ?? user['MGR_LEVEL'],
            );
          }
        } catch (e) {
          debugPrint('[ADS] فشل قراءة login_user: $e');
        }
      }

      if (mgrLevel.isEmpty) {
        mgrLevel = RealApiMapper.normalizeNumericId(
          services.sharedPreferences.getString('mgr_level'),
        );
      }

      if (mgrLevel.isEmpty) {
        try {
          final db = SqlDb();
          final rows = await db.readData(
            'SELECT mgr_level FROM users WHERE role = 3 LIMIT 1',
          );
          if (rows.isNotEmpty) {
            mgrLevel =
                RealApiMapper.normalizeNumericId(rows.first['mgr_level']);
          }
        } catch (e) {
          debugPrint('[ADS] فشل قراءة mgr_level من SQLite: $e');
        }
      }

      debugPrint(
        '[ADS] fetchActiveAds(force=$force) depCode="$depCode" mgrLevel="$mgrLevel" '
        'hasApi=${Get.isRegistered<IApiService>()}',
      );

      if (Get.isRegistered<IApiService>()) {
        final res = await Get.find<IApiService>().getWaredActiveAds(
          depCode: depCode,
          mgrLevel: mgrLevel,
        );
        if (res.isSuccess && res.data != null) {
          await ActiveAdsStore.saveAndApplyAds(res.data);
        } else {
          debugPrint(
            '[ADS] getWaredActiveAds فشل: isSuccess=${res.isSuccess} '
            'msg=${res.error} hasData=${res.data != null}',
          );
        }
      } else {
        final body = {'depCode': depCode, 'mgrLevel': mgrLevel};
        final res = await DioHelper.post(
          'GetWaredActiveAds',
          data: body,
          options: Options(
            validateStatus: (status) => true,
            receiveTimeout: const Duration(seconds: 60),
          ),
        );
        debugPrint('[ADS] fallback DioHelper status=${res.statusCode}');
        if (res.statusCode == 200 && res.data != null) {
          await ActiveAdsStore.saveAndApplyAds(res.data);
        }
      }
    } catch (e) {
      debugPrint('[ADS] ❌ خطأ في fetchActiveAds: $e');
    } finally {
      _isFetchingAds = false;
      ActiveAdsStore.isLoading.value = false;
      ActiveAdsStore.hasLoadedOnce.value = true;
    }
  }

}

