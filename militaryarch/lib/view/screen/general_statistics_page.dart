import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_date_pickers/flutter_date_pickers.dart' as dp;
import 'package:get/get.dart';
import 'package:shimmer/shimmer.dart';
import 'package:newmsdcarcheive/core/api/app_mode.dart';
import 'package:newmsdcarcheive/core/services/connection_service.dart';
import 'package:newmsdcarcheive/core/api/firmwork_api.dart';
import 'package:newmsdcarcheive/core/api/i_api_service.dart';
import 'package:newmsdcarcheive/core/api/real_api_mapper.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/constant/inbox_toolbar.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/core/services/workflow_tour_service.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_wared.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_sader.dart';
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/core/database/db_handler.dart';
import 'package:newmsdcarcheive/core/api/archive_stats_store.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/core/utils/document_datetime.dart';
import 'package:newmsdcarcheive/core/sync/wared_recent_period_counter.dart';
import 'package:newmsdcarcheive/core/commitments/commitments_store.dart';
import 'package:newmsdcarcheive/view/screen/unit_strength_page.dart';
import 'package:newmsdcarcheive/view/screen/commitments_page.dart';
import 'package:newmsdcarcheive/view/screen/my_notes_page.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/date_range_picker.dart';
import 'package:newmsdcarcheive/core/api/active_ads_store.dart';
import 'package:newmsdcarcheive/view/widgets/mainpage/statistics_ads_rail.dart';

const _branchChartColors = [
  Color(0xFF2563EB),
  Color(0xFF22C55E),
  Color(0xFF7C3AED),
  Color(0xFFF97316),
  Color(0xFF38BDF8),
  Color(0xFFEC4899),
  Color(0xFF14B8A6),
  Color(0xFFEAB308),
];

class _Slice {
  const _Slice(this.label, this.value, this.color);

  final String label;
  final int value;
  final Color color;
}

enum _QuickRange { month, week }

class _MiddleRowMetrics {
  _MiddleRowMetrics._();

  static double valueFontSize(double screenWidth) =>
      (screenWidth * 0.028).clamp(32.0, 46.0);

  static double titleFontSize(double screenWidth) =>
      (screenWidth * 0.0115).clamp(14.0, 18.5);

  static double iconBoxSize(double screenWidth) =>
      (screenWidth * 0.042).clamp(52.0, 66.0);

  static double iconGlyphSize(double screenWidth) =>
      iconBoxSize(screenWidth) * 0.46;

  static double statusRowHeight(double screenWidth) =>
      (screenWidth * 0.065).clamp(105.0, 130.0);

  static double performanceRowHeight(double screenWidth) =>
      (screenWidth * 0.09).clamp(118.0, 155.0);

  static double performanceTitleFont(double screenWidth) =>
      (screenWidth * 0.011).clamp(13.0, 16.5);

  static double legendLabelFont(double screenWidth) =>
      (screenWidth * 0.0095).clamp(11.0, 14.0);

  static double branchLegendLabelFont(double screenWidth) =>
      (screenWidth * 0.009).clamp(11.5, 13.5);

  static double branchCardTitleFont(double screenWidth) =>
      (screenWidth * 0.0102).clamp(15.0, 16.5);

  static double legendValueFont(double screenWidth) =>
      (screenWidth * 0.010).clamp(11.5, 15.0);

  static double donutSide(double screenWidth) =>
      (screenWidth * 0.075).clamp(95.0, 130.0);

  static double donutCenterFont(double screenWidth) =>
      (screenWidth * 0.018).clamp(18.0, 26.0);

  static double _heightScale(double screenWidth, double rowHeight) {
    final ref = performanceRowHeight(screenWidth);
    if (ref <= 0) return 1;
    return (rowHeight / ref).clamp(0.55, 1.0);
  }

  static double performanceTitleForRow(double screenWidth, double rowHeight) =>
      (performanceTitleFont(screenWidth) * _heightScale(screenWidth, rowHeight))
          .clamp(12.0, 16.5);

  static double donutCenterForRow(double screenWidth, double rowHeight) =>
      (donutCenterFont(screenWidth) * _heightScale(screenWidth, rowHeight))
          .clamp(15.0, 26.0);

  static double statusRowHeightForParent(
          double screenWidth, double maxHeight) =>
      math.min(statusRowHeight(screenWidth), maxHeight);

  static double performanceTitleTopOffset({
    required double screenWidth,
    required double rowHeight,
  }) {
    final titleSize = performanceTitleForRow(screenWidth, rowHeight);
    final labelSize = legendLabelFont(screenWidth);
    final valueSize = legendValueFont(screenWidth);
    final titleHeight = math.max(
      titleSize * 1.15,
      (titleSize * 1.1).clamp(14.0, 18.0),
    );
    final legendHeight = math.max(labelSize * 1.25, valueSize * 1.25);
    final gap = (titleSize * 0.25).clamp(2.0, 4.0);
    final contentHeight = titleHeight + (legendHeight * 2) + gap;
    final innerHeight = math.max(0.0, rowHeight - 16.0);
    final remaining = math.max(0.0, innerHeight - contentHeight);
    final spacerHeight = remaining / 3.0;
    return (8.0 + spacerHeight).clamp(10.0, 40.0);
  }
}

class _StatsShimmerPalette {
  static Color base(bool isDark) =>
      isDark ? const Color(0xFF1E3A4A) : const Color(0xFFDCE3EC);

  static Color highlight(bool isDark) =>
      isDark ? Colors.white24 : Colors.grey.shade100;
}

class _StatsShimmerLine extends StatelessWidget {
  const _StatsShimmerLine({
    required this.isDark,
    required this.width,
    required this.height,
    this.radius = 6,
  });

  final bool isDark;
  final double width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: _StatsShimmerPalette.base(isDark),
      highlightColor: _StatsShimmerPalette.highlight(isDark),
      direction: ShimmerDirection.rtl,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: _StatsShimmerPalette.base(isDark),
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
    );
  }
}

/// شاشة «لوحة المعلومات».
class GeneralStatisticsPage extends StatefulWidget {
  const GeneralStatisticsPage({super.key});

  /// إعادة تحميل بيانات لوحة المعلومات والإعلانات من الخارج
  static void reloadDashboard({bool forceAds = false}) {
    _onReloadDashboard?.call(forceAds: forceAds);
  }

  static void Function({bool forceAds})? _onReloadDashboard;

  @override
  State<GeneralStatisticsPage> createState() => _GeneralStatisticsPageState();
}

class _GeneralStatisticsPageState extends State<GeneralStatisticsPage>
    with SingleTickerProviderStateMixin {
  WorkflowTourService get _tour => Get.isRegistered<WorkflowTourService>()
      ? Get.find<WorkflowTourService>()
      : Get.put(WorkflowTourService());

  late final TabController _sectionTabs;
  int _visibleSection = 0;
  int _commitmentsRefreshNonce = 0;
  double _sectionAnchor = 0;
  late DateTime _start;
  late DateTime _end;
  _QuickRange? _range = _QuickRange.week;
  int _taklefCount = 0;
  int _taklefOpened = 0;
  int _taklefNotOpened = 0;
  int _unitSaderArchiveCount = 0;
  int _unitAllWaredCount = 0;
  int _personalWaredCount = 0;
  int _personalSaderCount = 0;
  int _waredRecentCount = 0;
  int _saderRecentCount = 0;
  List<_Slice> _workedByBranch = const [];
  List<_Slice> _pendingByBranch = const [];
  bool _loadingUnitWared = true;
  bool _loadingUnitSader = true;
  bool _loadingPersonalWared = true;
  bool _loadingPersonalSader = true;
  bool _loadingTaklefs = true;

  bool get _dashboardLoading =>
      _loadingUnitWared ||
      _loadingUnitSader ||
      _loadingPersonalWared ||
      _loadingPersonalSader ||
      _loadingTaklefs;

  void _setAllLoading(bool loading) {
    _loadingUnitWared = loading;
    _loadingUnitSader = loading;
    _loadingPersonalWared = loading;
    _loadingPersonalSader = loading;
    _loadingTaklefs = loading;
  }

  int _dashboardRequestId = 0;
  bool _hasLoadedCache = false;
  bool _hasServerData = false;

  bool get _isOnline =>
      Get.isRegistered<ConnectionService>() &&
      Get.find<ConnectionService>().currentMode.value != AppMode.offline;

  String _cacheOwnerKey() {
    if (!Get.isRegistered<MyServices>()) return 'default';
    final prefs = Get.find<MyServices>().sharedPreferences;
    final loginJson = prefs.getString('login_user');
    if (loginJson != null && loginJson.isNotEmpty) {
      try {
        final user = jsonDecode(loginJson);
        if (user is Map) {
          final id = user['users_id'] ?? user['user_id'] ?? user['id'];
          if (id != null) return id.toString();
          final unit = user['calc_tnz_unit_code'] ?? user['CALC_TNZ_UNIT_CODE'];
          if (unit != null) return unit.toString();
        }
      } catch (_) {}
    }
    final firm = FirmworkApi.loggedInFirmCode();
    if (firm != null && firm.isNotEmpty) return firm;
    return 'default';
  }

  Future<void> _loadCachedDashboard() async {
    final key = _cacheOwnerKey();
    final cached = await ArchiveStatsStore.load(key);
    if (!mounted || cached == null) return;
    if (_hasServerData) return;
    setState(() {
      _taklefCount = cached.taklefCount;
      _taklefOpened = cached.taklefOpened;
      _taklefNotOpened = cached.taklefNotOpened;
      _unitSaderArchiveCount = cached.unitSaderArchiveCount;
      _unitAllWaredCount = cached.unitAllWaredCount;
      _waredRecentCount = cached.waredRecentCount;
      _saderRecentCount = cached.saderRecentCount;
      _personalWaredCount = cached.personalWaredCount;
      _personalSaderCount = cached.personalSaderCount;
      _workedByBranch = [
        for (var i = 0; i < cached.workedByBranch.length; i++)
          _Slice(
            cached.workedByBranch[i].label,
            cached.workedByBranch[i].value,
            cached.workedByBranch[i].colorValue != null
                ? Color(cached.workedByBranch[i].colorValue!)
                : _branchChartColors[i % _branchChartColors.length],
          ),
      ];
      _pendingByBranch = [
        for (var i = 0; i < cached.pendingByBranch.length; i++)
          _Slice(
            cached.pendingByBranch[i].label,
            cached.pendingByBranch[i].value,
            cached.pendingByBranch[i].colorValue != null
                ? Color(cached.pendingByBranch[i].colorValue!)
                : _branchChartColors[i % _branchChartColors.length],
          ),
      ];
      _hasLoadedCache = true;
      _setAllLoading(false);
    });
  }

  Future<void> _persistCurrentStateToCache() async {
    try {
      final snapshot = ArchiveStatsSnapshot(
        taklefCount: _taklefCount,
        taklefOpened: _taklefOpened,
        taklefNotOpened: _taklefNotOpened,
        unitSaderArchiveCount: _unitSaderArchiveCount,
        unitAllWaredCount: _unitAllWaredCount,
        personalWaredCount: _personalWaredCount,
        personalSaderCount: _personalSaderCount,
        waredRecentCount: _waredRecentCount,
        saderRecentCount: _saderRecentCount,
        workedByBranch: [
          for (final s in _workedByBranch)
            ArchiveBranchSliceData(
              label: s.label,
              value: s.value,
              colorValue: s.color.toARGB32(),
            ),
        ],
        pendingByBranch: [
          for (final s in _pendingByBranch)
            ArchiveBranchSliceData(
              label: s.label,
              value: s.value,
              colorValue: s.color.toARGB32(),
            ),
        ],
        savedAt: DateTime.now(),
      );
      await ArchiveStatsStore.save(_cacheOwnerKey(), snapshot);
    } catch (_) {}
  }

  final List<Worker> _statWorkers = [];
  Timer? _dashboardDebounceTimer;

  bool _isCurrentDashboardRequest(int requestId) =>
      mounted && requestId == _dashboardRequestId;

  List<_Slice> _slicesFromApi(List<TaklefBranchSlice> rows) {
    return [
      for (var i = 0; i < rows.length; i++)
        _Slice(
          rows[i].branchName,
          rows[i].count,
          _branchChartColors[i % _branchChartColors.length],
        ),
    ];
  }

  void _syncCountersFromInboxes({bool refreshServer = false}) {
    if (!mounted) return;
    _syncRecentCounters();
    if (refreshServer) {
      _scheduleDashboardRefresh();
    }
  }

  void _scheduleDashboardRefresh() {
    _dashboardDebounceTimer?.cancel();
    _dashboardDebounceTimer = Timer(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      if (Get.isRegistered<ConnectionService>() &&
          Get.find<ConnectionService>().currentMode.value != AppMode.offline) {
        _fetchDashboard(keepVisibleData: true);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    GeneralStatisticsPage._onReloadDashboard = _reloadDashboardFromOutside;
    _sectionTabs = TabController(length: 4, vsync: this);
    _sectionTabs.animation?.addListener(_syncVisibleSection);
    FirmworkApi.instance.loginOnDashboardOpen().catchError((Object _) {});
    _applyRange(_QuickRange.week, rebuild: false);
    _loadCachedDashboard();
    unawaited(CommitmentsStore.refreshTodayCount());

    if (Get.isRegistered<MainPageController>()) {
      final mainCtrl = Get.find<MainPageController>();
      _statWorkers.add(
        ever<int>(mainCtrl.waredTotalCount,
            (_) => _syncCountersFromInboxes(refreshServer: false)),
      );
      _statWorkers.add(
        ever<int>(mainCtrl.saderTotalCount,
            (_) => _syncCountersFromInboxes(refreshServer: false)),
      );
    }
    if (Get.isRegistered<InboxControllerWared>()) {
      _statWorkers.add(
        ever(
          Get.find<InboxControllerWared>().documents,
          (_) => _syncCountersFromInboxes(refreshServer: false),
        ),
      );
    }
    if (Get.isRegistered<InboxControllerSader>()) {
      _statWorkers.add(
        ever(
          Get.find<InboxControllerSader>().documents,
          (_) => _syncCountersFromInboxes(refreshServer: false),
        ),
      );
    }
    if (Get.isRegistered<ConnectionService>()) {
      _statWorkers.add(
        ever(Get.find<ConnectionService>().currentMode, (mode) {
          if (!mounted) return;
          if (mode != AppMode.offline) {
            _fetchDashboard(keepVisibleData: true);
            if (Get.isRegistered<MainPageController>()) {
              Get.find<MainPageController>().fetchActiveAds(force: true);
            }
          }
        }),
      );
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fetchDashboard();
      if (_isOnline && Get.isRegistered<MainPageController>()) {
        Get.find<MainPageController>().fetchActiveAds(force: true);
      }
      _openDashboardGuide(force: false);
    });
  }

  Future<void> _openDashboardGuide({required bool force}) async {
    final prefs = Get.isRegistered<MyServices>()
        ? Get.find<MyServices>().sharedPreferences
        : null;
    if (!force && prefs != null && _tour.hasSeenDashboardTour(prefs)) return;
    // أول مرة: الدليل على احصائيات الأرشيف. بعد كده يشرح التاب المفتوحة.
    if (!force && _sectionTabs.index != 0) {
      _sectionTabs.animateTo(0);
      await Future.delayed(const Duration(milliseconds: 450));
    }
    if (!mounted) return;
    await Future.delayed(Duration(milliseconds: force ? 200 : 700));
    if (!mounted) return;
    _tour.showDashboardTour(
      context,
      force: force,
      section: _sectionTabs.index,
    );
  }

  void _reloadDashboardFromOutside({bool forceAds = false}) {
    if (!mounted) return;
    _syncRecentCounters();
    if (_isOnline) {
      _fetchDashboard(keepVisibleData: true);
      if (Get.isRegistered<MainPageController>()) {
        Get.find<MainPageController>().fetchActiveAds(force: forceAds);
      }
    } else {
      _loadCachedDashboard();
      ActiveAdsStore.initFromCache();
    }
  }

  void _onDashboardTabSelected(int index) {
    _sectionTabs.animateTo(index);
    if (index != 2) return;
    setState(() => _commitmentsRefreshNonce++);
  }

  void _syncVisibleSection() {
    if (!mounted) return;
    final value =
        _sectionTabs.animation?.value ?? _sectionTabs.index.toDouble();
    final count = _sectionTabs.length;
    final int next;
    if (_sectionTabs.indexIsChanging) {
      next = _sectionTabs.index.clamp(0, count - 1);
      _sectionAnchor = next.toDouble();
    } else {
      if ((value - value.roundToDouble()).abs() < 0.02) {
        _sectionAnchor = value.roundToDouble();
      }
      final delta = value - _sectionAnchor;
      var page = _sectionAnchor.round();
      if (delta > 0.05) page += 1;
      if (delta < -0.05) page -= 1;
      next = page.clamp(0, count - 1);
    }
    if (next == _visibleSection) return;
    setState(() => _visibleSection = next);
  }

  @override
  void dispose() {
    if (Get.isRegistered<WorkflowTourService>()) {
      try {
        Get.find<WorkflowTourService>().dismissTour();
      } catch (_) {}
    }
    if (GeneralStatisticsPage._onReloadDashboard ==
        _reloadDashboardFromOutside) {
      GeneralStatisticsPage._onReloadDashboard = null;
    }
    _dashboardDebounceTimer?.cancel();
    for (final worker in _statWorkers) {
      worker.dispose();
    }
    _statWorkers.clear();
    _sectionTabs.animation?.removeListener(_syncVisibleSection);
    _sectionTabs.dispose();
    super.dispose();
  }

  void _endDashboardLoading(int requestId) {
    if (!_isCurrentDashboardRequest(requestId) || !_dashboardLoading) return;
    setState(() => _setAllLoading(false));
  }

  /// نفس حالة أول فتح للصفحة: أصفار + شيمر الأفرع حتى وصول البيانات.
  void _beginDashboardReload() {
    if (!mounted) return;
    setState(() {
      _setAllLoading(true);
      if (!_hasLoadedCache && !_hasServerData) {
        _taklefCount = 0;
        _taklefOpened = 0;
        _taklefNotOpened = 0;
        _unitSaderArchiveCount = 0;
        _unitAllWaredCount = 0;
        _personalWaredCount = 0;
        _personalSaderCount = 0;
        _waredRecentCount = 0;
        _saderRecentCount = 0;
        _workedByBranch = const [];
        _pendingByBranch = const [];
      }
    });
  }

  Future<void> _syncRecentCounters() async {
    int recentWared = 0;
    int recentSader = 0;

    try {
      final rows = await SqlDb().readData(
        'SELECT document_date, is_changed FROM documents WHERE is_changed = 0 OR is_changed IS NULL',
      );
      for (final row in rows) {
        final parsed = DocumentDateTime.parse(row['document_date']?.toString());
        if (parsed != null &&
            WaredRecentPeriodCounter.containsDay(parsed, _start, _end)) {
          recentWared++;
        }
      }
    } catch (_) {
      recentWared = 0;
    }

    try {
      final rows = await SqlDb().readData(
        'SELECT document_date, is_confirmed, is_changed FROM documentsSader WHERE (is_confirmed = 0 OR is_confirmed IS NULL) AND (is_changed = 0 OR is_changed IS NULL)',
      );
      for (final row in rows) {
        final parsed = DocumentDateTime.parse(row['document_date']?.toString());
        if (parsed != null &&
            WaredRecentPeriodCounter.containsDay(parsed, _start, _end)) {
          recentSader++;
        }
      }
    } catch (_) {
      recentSader = 0;
    }

    if (mounted) {
      setState(() {
        _waredRecentCount = recentWared;
        _saderRecentCount = recentSader;
      });
    }
  }

  Future<void> _fetchDashboard({bool keepVisibleData = false}) async {
    final requestId = ++_dashboardRequestId;
    if (!keepVisibleData) {
      _beginDashboardReload();
    } else {
      if (mounted) setState(() => _setAllLoading(true));
    }

    if (!_hasLoadedCache && !_hasServerData) {
      await _loadCachedDashboard();
    }

    if (!_isOnline) {
      print('[STATS-DASHBOARD] وضع أوفلاين — يتم عرض آخر وضع محفوظ');
      _endDashboardLoading(requestId);
      return;
    }

    if (Get.isRegistered<MainPageController>()) {
      Get.find<MainPageController>().fetchActiveAds();
    }

    final services = Get.find<MyServices>();
    final loginJson = services.sharedPreferences.getString('login_user');
    if (loginJson == null || loginJson.isEmpty) {
      print('[STATS-DASHBOARD] SKIP — لا يوجد login_user');
      _endDashboardLoading(requestId);
      return;
    }

    final loginUser = Map<String, dynamic>.from(
      jsonDecode(loginJson) as Map,
    );
    final ctx = RealApiMapper.readTaklefDashboardContext(
      loginUser,
      mgrLevelFallback: services.sharedPreferences.getString('mgr_level'),
    );
    if (ctx == null) {
      print(
          '[STATS-DASHBOARD] SKIP — بيانات القائد ناقصة (فرع / جهة / mgr_level)');
      _endDashboardLoading(requestId);
      return;
    }

    final taklefFromDate = RealApiMapper.formatApiSlashDate(_start);
    final taklefToDate = RealApiMapper.formatApiSlashDate(_end);

    if (!Get.isRegistered<IApiService>()) {
      print('[STATS-DASHBOARD] SKIP — IApiService غير مسجّل');
      _endDashboardLoading(requestId);
      return;
    }

    final api = Get.find<IApiService>();
    final branchNo = ctx['branch_no']!;
    final calcTnzUnitCode = ctx['CALC_TNZ_UNIT_CODE']!;
    final mgrLevel = ctx['mgr_level']!;

    _syncRecentCounters();

    // 1. ALLWAREDCOUNT (وارد الوحدة)
    api
        .getAllWaredCount(
      branchNo: branchNo,
      fromDate: taklefFromDate,
      toDate: taklefToDate,
      calcTnzUnitCode: calcTnzUnitCode,
      mgrLevel: mgrLevel,
    )
        .then((res) {
      if (!_isCurrentDashboardRequest(requestId) || !mounted) return;
      if (res.isSuccess) {
        final count = RealApiMapper.parseTaklefDashboardTableCount(res.data);
        print('[STATS-DASHBOARD] ALLWAREDCOUNT = $count');
        setState(() {
          _unitAllWaredCount = count;
          _loadingUnitWared = false;
        });
        _hasServerData = true;
        _persistCurrentStateToCache();
      } else {
        setState(() => _loadingUnitWared = false);
      }
    }).catchError((_) {
      if (mounted) setState(() => _loadingUnitWared = false);
    });

    // 2. ALLSADERCOUNT (صادر الوحدة)
    api
        .getAllSaderCount(
      branchNo: branchNo,
      fromDate: taklefFromDate,
      toDate: taklefToDate,
      calcTnzUnitCode: calcTnzUnitCode,
      mgrLevel: mgrLevel,
    )
        .then((res) {
      if (!_isCurrentDashboardRequest(requestId) || !mounted) return;
      if (res.isSuccess) {
        final count = RealApiMapper.parseTaklefDashboardTableCount(res.data);
        print('[STATS-DASHBOARD] ALLSADERCOUNT = $count');
        setState(() {
          _unitSaderArchiveCount = count;
          _loadingUnitSader = false;
        });
        _hasServerData = true;
        _persistCurrentStateToCache();
      } else {
        setState(() => _loadingUnitSader = false);
      }
    }).catchError((_) {
      if (mounted) setState(() => _loadingUnitSader = false);
    });

    // 3. ALLWAREDPERSONCOUNT (الوارد الشخصي)
    api
        .getAllWaredPersonCount(
      branchNo: branchNo,
      fromDate: taklefFromDate,
      toDate: taklefToDate,
      calcTnzUnitCode: calcTnzUnitCode,
      mgrLevel: mgrLevel,
    )
        .then((res) {
      if (!_isCurrentDashboardRequest(requestId) || !mounted) return;
      if (res.isSuccess) {
        final count = RealApiMapper.parseTaklefDashboardTableCount(res.data);
        print('[STATS-DASHBOARD] ALLWAREDPERSONCOUNT = $count');
        setState(() {
          _personalWaredCount = count;
          _loadingPersonalWared = false;
        });
        _hasServerData = true;
        _persistCurrentStateToCache();
      } else {
        setState(() => _loadingPersonalWared = false);
      }
    }).catchError((_) {
      if (mounted) setState(() => _loadingPersonalWared = false);
    });

    // 4. SADERPERSONCOUNT (الصادر الشخصي)
    api
        .getSaderPersonCount(
      branchNo: branchNo,
      fromDate: taklefFromDate,
      toDate: taklefToDate,
      calcTnzUnitCode: calcTnzUnitCode,
      mgrLevel: mgrLevel,
    )
        .then((res) {
      if (!_isCurrentDashboardRequest(requestId) || !mounted) return;
      if (res.isSuccess) {
        final count = RealApiMapper.parseTaklefDashboardTableCount(res.data);
        print('[STATS-DASHBOARD] SADERPERSONCOUNT = $count');
        setState(() {
          _personalSaderCount = count;
          _loadingPersonalSader = false;
        });
        _hasServerData = true;
        _persistCurrentStateToCache();
      } else {
        setState(() => _loadingPersonalSader = false);
      }
    }).catchError((_) {
      if (mounted) setState(() => _loadingPersonalSader = false);
    });

    // 5. taklefsdashboard (التكليفات ومستوى الأداء والأفرع)
    api
        .getTaklefsDashboard(
      branchNo: branchNo,
      fromDate: taklefFromDate,
      toDate: taklefToDate,
      calcTnzUnitCode: calcTnzUnitCode,
      mgrLevel: mgrLevel,
    )
        .then((res) {
      if (!_isCurrentDashboardRequest(requestId) || !mounted) return;
      if (res.isSuccess) {
        final taklefPayload = res.data;
        final totals = RealApiMapper.parseTaklefDashboardTotals(taklefPayload);
        final workedBranches = _slicesFromApi(
          RealApiMapper.parseTaklefBranchSlices(taklefPayload, opened: true),
        );
        final pendingBranches = _slicesFromApi(
          RealApiMapper.parseTaklefBranchSlices(taklefPayload, opened: false),
        );
        print(
          '[STATS-DASHBOARD] taklefsdashboard: total=${totals.taklefCount}, '
          'opened=${totals.taklefOpened}, notOpened=${totals.taklefNotOpened}, '
          'branches=${workedBranches.length}',
        );
        setState(() {
          _taklefCount = totals.taklefCount;
          _taklefOpened = totals.taklefOpened;
          _taklefNotOpened = totals.taklefNotOpened;
          _workedByBranch = workedBranches;
          _pendingByBranch = pendingBranches;
          _loadingTaklefs = false;
        });
        _hasServerData = true;
        _persistCurrentStateToCache();
      } else {
        setState(() => _loadingTaklefs = false);
      }
    }).catchError((_) {
      if (mounted) setState(() => _loadingTaklefs = false);
    });
  }

  double get _performancePercent {
    if (_taklefCount <= 0) return 0;
    return (_taklefOpened / _taklefCount) * 100;
  }

  DateTime _dateOnly(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  void _applyRange(_QuickRange range, {bool rebuild = true}) {
    final today = _dateOnly(DateTime.now());
    final days = switch (range) {
      _QuickRange.week => 6,
      _QuickRange.month => 29,
    };
    void assign() {
      _range = range;
      _end = today;
      _start = today.subtract(Duration(days: days));
    }

    if (rebuild) {
      setState(() {
        assign();
        _setAllLoading(true);
      });
      _syncRecentCounters();
      _fetchDashboard(keepVisibleData: true);
    } else {
      assign();
    }
  }

  /// نفس الضغط مرة تانية على زر الفلتر الظاهر.
  Future<void> _refreshDashboard() async {
    final range = _range;
    if (range != null) {
      _applyRange(range, rebuild: false);
      if (mounted) setState(() {});
    }
    if (!_isOnline) {
      showStatusSnackbar('إحصائيات الأرشيف',
          'لا يوجد اتصال بالخادم - يتم عرض آخر بيانات محفوظة',
          isSuccess: false);
      return;
    }
    if (mounted) setState(() => _setAllLoading(true));
    await _fetchDashboard(keepVisibleData: true);
  }

  Future<void> _pickRange() async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dialogSurface = isDark ? const Color(0xFF1E3A4A) : Colors.white;
    final primaryText = isDark ? Colors.white : Colors.black;

    final dp.DatePeriod? picked = await Get.dialog<dp.DatePeriod>(
      Dialog(
        backgroundColor: dialogSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
        ),
        child: SizedBox(
          width: (Get.width * 0.45).clamp(360.0, 520.0),
          height: (Get.height * 0.65).clamp(440.0, 600.0),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 15),
                child: Text(
                  'تحديد فترة',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: primaryText,
                  ),
                ),
              ),
              const Expanded(child: DateRangePicker()),
            ],
          ),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _start = _dateOnly(picked.start);
      _end = _dateOnly(picked.end);
      _range = null;
      _setAllLoading(true);
    });
    _syncRecentCounters();
    _fetchDashboard(keepVisibleData: true);
  }

  String _formatDateOnly(DateTime date) {
    return '${date.day.toString().padLeft(2, '0')}/'
        '${date.month.toString().padLeft(2, '0')}/'
        '${date.year.toString().padLeft(4, '0')}';
  }

  String get _periodLabel =>
      '${_formatDateOnly(_start)} - ${_formatDateOnly(_end)}';

  ({String before, String word, String after}) get _archivePeriodCaption {
    final from = RealApiMapper.formatApiSlashDate(_start);
    final to = RealApiMapper.formatApiSlashDate(_end);
    final sameDay = _start.year == _end.year &&
        _start.month == _end.month &&
        _start.day == _end.day;
    const before = 'احصائيات الارشيف عن ';
    if (_range == _QuickRange.week) {
      return (before: before, word: 'اسبوع', after: ' من $from الى $to');
    }
    if (_range == _QuickRange.month) {
      return (before: before, word: 'شهر', after: ' من $from الى $to');
    }
    if (sameDay) {
      return (before: before, word: 'يوم', after: ' $from');
    }
    return (before: before, word: 'فترة', after: ' من $from الى $to');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final adsWidth = (constraints.maxWidth * 0.19).clamp(120.0, 255.0);
            final contentWidth = constraints.maxWidth - adsWidth - 12.0 - 16.0;
            // نفس ترتيب الشاشة الكبيرة على أي عرض: الكروت والأفرع جنب بعض.
            const wide = true;
            const sideBySide = true;
            return Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                textDirection: TextDirection.rtl,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _DashboardSectionTabs(
                            controller: _sectionTabs,
                            visibleIndex: _visibleSection,
                            isDark: isDark,
                            onTabSelected: _onDashboardTabSelected,
                            tabsKey: _tour.dashboardTabsKey,
                            helpButton: _PulsingFlagButton(
                              key: _tour.dashboardHelpKey,
                              isDark: isDark,
                              onPressed: () =>
                                  _openDashboardGuide(force: true),
                            ),
                            children: [
                              _archiveStatsTab(
                                isDark,
                                wide,
                                sideBySide,
                                contentWidth,
                              ),
                              UnitStrengthPage(
                                embedded: true,
                                active: _visibleSection == 1,
                                dateKey: _tour.dashboardStrengthDateKey,
                                cardsKey: _tour.dashboardStrengthCardsKey,
                                tableKey: _tour.dashboardStrengthTableKey,
                              ),
                              CommitmentsPage(
                                embedded: true,
                                active: _visibleSection == 2,
                                refreshNonce: _commitmentsRefreshNonce,
                                calendarKey: _tour.dashboardCommitmentsKey,
                                filtersKey:
                                    _tour.dashboardCommitmentsFiltersKey,
                              ),
                              MyNotesPage(
                                active: _visibleSection == 3,
                                tour: _tour.notesTour,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: adsWidth,
                    child: KeyedSubtree(
                      key: _tour.dashboardAdsKey,
                      child: const StatisticsAdsRail(),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _dateFilters(bool isDark) {
    final barH =
        InboxToolbarMetrics.heightFor(MediaQuery.sizeOf(context).width);
    final caption = _archivePeriodCaption;
    return SizedBox(
      height: barH,
      child: Row(
        textDirection: TextDirection.ltr,
        children: [
          _periodButton(isDark),
          const SizedBox(width: 8),
          _RangeChip(
            label: 'شهر',
            selected: _range == _QuickRange.month,
            isDark: isDark,
            onTap: () => _applyRange(_QuickRange.month),
          ),
          const SizedBox(width: 8),
          _RangeChip(
            label: 'أسبوع',
            selected: _range == _QuickRange.week,
            isDark: isDark,
            onTap: () => _applyRange(_QuickRange.week),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                textDirection: TextDirection.rtl,
                children: [
                  Icon(
                    Icons.pie_chart_rounded,
                    size: 18,
                    color: isDark ? Colors.white : const Color(0xFF0F2744),
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: caption.before),
                          TextSpan(
                            text: caption.word,
                            style: const TextStyle(color: Color(0xFFDC2626)),
                          ),
                          TextSpan(text: caption.after),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      textDirection: TextDirection.rtl,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        height: 1.1,
                        color: isDark ? Colors.white : const Color(0xFF0F2744),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _archiveStatsTab(
    bool isDark,
    bool wide,
    bool sideBySide,
    double contentWidth,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KeyedSubtree(
          key: _tour.dashboardFiltersKey,
          child: _dateFilters(isDark),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: LayoutBuilder(
            builder: (context, dashboardConstraints) {
              final height = dashboardConstraints.maxHeight;
              const kpiFlex = 30;
              const middleFlex = 24;
              const branchFlex = 40;
              return RefreshIndicator(
                color: AppColor.primaryColor,
                backgroundColor:
                    isDark ? const Color(0xFF1E3A4A) : Colors.white,
                triggerMode: RefreshIndicatorTriggerMode.anywhere,
                notificationPredicate: (notification) =>
                    notification.metrics.axis == Axis.vertical,
                onRefresh: _refreshDashboard,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: SizedBox(
                    height: height.isFinite && height > 0 ? height : 0,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: kpiFlex,
                          child: LayoutBuilder(
                            builder: (context, rowConstraints) {
                              return _kpiSection(
                                isDark,
                                wide,
                                contentWidth: contentWidth,
                                maxHeight: rowConstraints.maxHeight,
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          flex: middleFlex,
                          child: LayoutBuilder(
                            builder: (context, rowConstraints) {
                              return _performanceSection(
                                isDark,
                                wide,
                                contentWidth: contentWidth,
                                maxHeight: rowConstraints.maxHeight,
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 8),
                        Expanded(
                          flex: branchFlex,
                          child: _branchSection(isDark, sideBySide),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _emptySection({
    required bool isDark,
    required IconData icon,
    required String title,
  }) {
    final muted = isDark ? Colors.white70 : const Color(0xFF64748B);
    final titleColor = isDark ? Colors.white : const Color(0xFF0F2744);
    final disc = isDark ? const Color(0xFF0A3348) : const Color(0xFFEFF4F8);
    final border = isDark ? const Color(0xFF1E4660) : const Color(0xFFD7E3EE);

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              color: disc,
              shape: BoxShape.circle,
              border: Border.all(color: border),
            ),
            child: Icon(icon, size: 38, color: AppColor.primaryColor),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: titleColor,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'سيظهر المحتوى هنا',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: muted,
            ),
          ),
        ],
      ),
    );
  }

  Widget _periodButton(bool isDark) {
    final screenW = MediaQuery.sizeOf(context).width;
    final barH = InboxToolbarMetrics.heightFor(screenW);
    final barFont = InboxToolbarMetrics.fontSizeFor(screenW);
    final barIcon = InboxToolbarMetrics.iconSizeFor(screenW);
    final subtleSurface =
        isDark ? const Color(0xFF243B4D) : const Color(0xffECEFF5);
    final primaryText = isDark ? Colors.white : Colors.black;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: ElevatedButton(
        style: ElevatedButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          minimumSize: Size(0, barH),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          backgroundColor: subtleSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
          ),
        ),
        onPressed: _pickRange,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _periodLabel,
              style: TextStyle(
                color: primaryText,
                fontSize: barFont,
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              Icons.calendar_month,
              size: barIcon,
              color: isDark ? Colors.white : AppColor.primaryColor,
            ),
          ],
        ),
      ),
    );
  }

  Widget _kpiSection(
    bool isDark,
    bool wide, {
    required double contentWidth,
    required double maxHeight,
  }) {
    final columns = wide ? 4 : (contentWidth < 520 ? 1 : 2);
    final gridGap = contentWidth < 940 ? 8.0 : 14.0;
    final rowCount = (4 / columns).ceil();
    final rowHeight = rowCount <= 1
        ? maxHeight
        : math.max(
            0.0,
            (maxHeight - gridGap * (rowCount - 1)) / rowCount,
          );

    final personalWared = _PersonalWaredKpiCard(
      total: _personalWaredCount,
      newCount: _waredRecentCount,
      startDate: _start,
      endDate: _end,
      isDark: isDark,
      layoutRowHeight: rowHeight,
      isLoading: _loadingPersonalWared,
    );
    final personalSader = _PersonalSaderKpiCard(
      total: _personalSaderCount,
      newCount: _saderRecentCount,
      startDate: _start,
      endDate: _end,
      isDark: isDark,
      layoutRowHeight: rowHeight,
      isLoading: _loadingPersonalSader,
    );
    final unitWared = _KpiCard(
      value: '$_unitAllWaredCount',
      label: 'وارد الوحدة',
      icon: Icons.archive_rounded,
      valueColor: const Color(0xFF1D4F7A),
      cardBackground: const Color(0xFFEFF6FC),
      isDark: isDark,
      layoutRowHeight: rowHeight,
      isLoading: _loadingUnitWared,
    );
    final unitSader = _KpiCard(
      value: '$_unitSaderArchiveCount',
      label: 'صادر الوحدة',
      icon: Icons.unarchive_rounded,
      valueColor: const Color(0xFF9333EA),
      cardBackground: const Color(0xFFF7EFFA),
      isDark: isDark,
      layoutRowHeight: rowHeight,
      isLoading: _loadingUnitSader,
    );

    if (wide) {
      return SizedBox(
        height: rowHeight,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 10,
              child: KeyedSubtree(
                key: _tour.dashboardPersonalKpiKey,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: personalWared),
                    SizedBox(width: gridGap),
                    Expanded(child: personalSader),
                  ],
                ),
              ),
            ),
            SizedBox(width: gridGap),
            Expanded(
              flex: 6,
              child: KeyedSubtree(
                key: _tour.dashboardUnitKpiKey,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(flex: 3, child: unitWared),
                    SizedBox(width: gridGap),
                    Expanded(flex: 3, child: unitSader),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    final cards = [personalWared, personalSader, unitWared, unitSader];
    return KeyedSubtree(
      key: _tour.dashboardKpiKey,
      child: _cardGrid(cards, columns: columns, rowHeight: rowHeight),
    );
  }

  Widget _performanceSection(
    bool isDark,
    bool wide, {
    required double contentWidth,
    required double maxHeight,
  }) {
    final screenW = MediaQuery.sizeOf(context).width;
    final performanceRowH = maxHeight;
    final performanceTitleSize =
        _MiddleRowMetrics.performanceTitleForRow(screenW, performanceRowH);
    final donutCenterSize =
        _MiddleRowMetrics.donutCenterForRow(screenW, performanceRowH);
    final titleRowHeight =
        wide ? performanceRowH : math.max((maxHeight - 10.0) * 0.48, 110.0);
    final titleTopPadding = _MiddleRowMetrics.performanceTitleTopOffset(
      screenWidth: screenW,
      rowHeight: titleRowHeight,
    );

    final total = _taklefCount;
    final worked = _taklefOpened;
    final pending = _taklefNotOpened;
    final percent = _performancePercent;

    final performance = _Panel(
      padding: EdgeInsets.fromLTRB(12, titleTopPadding, 12, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Directionality(
                  textDirection: TextDirection.rtl,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.speed_rounded,
                        size: (performanceTitleSize * 1.1).clamp(14.0, 18.0),
                        color: isDark
                            ? const Color(0xFF38BDF8)
                            : const Color(0xFF0284C7),
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            'مستوى الأداء اليومي',
                            textAlign: TextAlign.start,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: performanceTitleSize,
                              fontWeight: FontWeight.w800,
                              height: 1.15,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F2744),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                _LegendRow(
                  color: const Color(0xFFF97316),
                  icon: Icons.description_outlined,
                  label: 'إجمالي التوزيعات',
                  value: '$total',
                  isDark: isDark,
                  inlineValue: true,
                  valueColor: const Color(0xFFF97316),
                  isLoading: _loadingTaklefs,
                ),
                SizedBox(height: (performanceTitleSize * 0.25).clamp(2.0, 4.0)),
                _LegendRow(
                  color: const Color(0xFF16A34A),
                  icon: Icons.task_alt_rounded,
                  label: 'تم الإطلاع',
                  value: '$worked',
                  isDark: isDark,
                  inlineValue: true,
                  valueColor: const Color(0xFF16A34A),
                  isLoading: _loadingTaklefs,
                ),
                const Spacer(),
              ],
            ),
          ),
          const SizedBox(width: 4),
          Expanded(
            flex: 2,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final side = math.min(
                  constraints.maxWidth,
                  constraints.maxHeight,
                );
                return Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: SizedBox(
                    width: side,
                    height: side,
                    child: _DailyPerformanceDonut(
                      percent: percent,
                      worked: worked,
                      total: total,
                      centerFontSize: donutCenterSize,
                      isDark: isDark,
                      isLoading: _loadingTaklefs,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );

    final statuses = [
      _StatusCard(
        value: '$total',
        title: 'إجمالي التوزيع للأفرع',
        icon: Icons.description_outlined,
        accent: const Color(0xFFF97316),
        surface: Colors.white,
        isDark: isDark,
        iconLeft: 2.0,
        isLoading: _loadingTaklefs,
        topPadding: titleTopPadding,
        titleFontSize: performanceTitleSize,
      ),
      _StatusCard(
        value: '$worked',
        title: 'تم الإطلاع',
        icon: Icons.task_alt_rounded,
        accent: const Color(0xFF16A34A),
        surface: Colors.white,
        isDark: isDark,
        iconLeft: 4.0,
        isLoading: _loadingTaklefs,
        topPadding: titleTopPadding,
        titleFontSize: performanceTitleSize,
      ),
      _StatusCard(
        value: '$pending',
        title: 'لم يتم الإطلاع',
        icon: Icons.assignment_late_outlined,
        accent: const Color(0xFFEF4444),
        surface: Colors.white,
        isDark: isDark,
        iconLeft: 4.0,
        isLoading: _loadingTaklefs,
        topPadding: titleTopPadding,
        titleFontSize: performanceTitleSize,
      ),
    ];

    if (!wide) {
      const stackGap = 10.0;
      final perfH = math.max((maxHeight - stackGap) * 0.48, 110.0);
      return KeyedSubtree(
        key: _tour.dashboardMiddleKey,
        child: Column(
          children: [
            SizedBox(height: perfH, child: performance),
            const SizedBox(height: stackGap),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _spaced(statuses, gap: 10),
              ),
            ),
          ],
        ),
      );
    }

    return SizedBox(
      height: performanceRowH,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 4,
            child: KeyedSubtree(
              key: _tour.dashboardTaklefKey,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: _spaced(statuses, gap: 10),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: KeyedSubtree(
              key: _tour.dashboardPerformanceKey,
              child: performance,
            ),
          ),
        ],
      ),
    );
  }

  Widget _branchSection(bool isDark, bool sideBySide) {
    final loading = _loadingTaklefs;
    final worked = _BranchCard(
      key: const ValueKey('worked_branch_card'),
      title: 'توزيعات تم الإطلاع عليها حسب الفرع',
      titleColor: isDark ? Colors.white : const Color(0xFF0F2744),
      titleBackground: isDark
          ? const Color(0xFF16A34A).withValues(alpha: 0.18)
          : const Color(0xFFE9F8EF),
      badge: Icons.task_alt_rounded,
      badgeColor: const Color(0xFF16A34A),
      slices: _workedByBranch,
      centerValue: '$_taklefOpened',
      isDark: isDark,
      isLoading: loading,
    );
    final pending = _BranchCard(
      key: const ValueKey('pending_branch_card'),
      title: 'توزيعات لم يتم الإطلاع عليها حسب الفرع',
      titleColor: isDark ? const Color(0xFFFCA5A5) : const Color(0xFFDC2626),
      titleBackground: isDark
          ? const Color(0xFFEF4444).withValues(alpha: 0.18)
          : const Color(0xFFFDECEC),
      badge: Icons.assignment_late_outlined,
      badgeColor: const Color(0xFFEF4444),
      slices: _pendingByBranch,
      centerValue: '$_taklefNotOpened',
      isDark: isDark,
      isLoading: loading,
    );

    final cards = !sideBySide
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: worked),
              const SizedBox(height: 14),
              Expanded(child: pending),
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _spaced([worked, pending]),
          );
    return KeyedSubtree(key: _tour.dashboardBranchKey, child: cards);
  }

  Widget _cardGrid(
    List<Widget> cards, {
    required int columns,
    required double rowHeight,
  }) {
    final rows = <Widget>[];
    for (var i = 0; i < cards.length; i += columns) {
      final end = math.min(i + columns, cards.length);
      rows.add(
        SizedBox(
          height: rowHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _spaced(cards.sublist(i, end)),
          ),
        ),
      );
      if (end < cards.length) rows.add(const SizedBox(height: 14));
    }
    return Column(children: rows);
  }

  List<Widget> _spaced(List<Widget> children, {double gap = 14}) {
    return [
      for (var i = 0; i < children.length; i++) ...[
        if (i > 0) SizedBox(width: gap),
        Expanded(child: children[i]),
      ],
    ];
  }
}

class _DashboardSectionTab {
  const _DashboardSectionTab(this.icon, this.label, {this.pulse = false});

  final IconData icon;
  final String label;

  /// التاب بتنبض وفيها شارة «جديد» طول ما هي مش مفتوحة.
  final bool pulse;
}

/// تابات على شكل ملفات: التاب المفتوحة بيضاء ومتصلة بالحاوية اللي تحتها.
class _DashboardSectionTabs extends StatelessWidget {
  const _DashboardSectionTabs({
    required this.controller,
    required this.visibleIndex,
    required this.isDark,
    required this.onTabSelected,
    required this.children,
    this.tabsKey,
    this.helpButton,
  });

  final TabController controller;
  final int visibleIndex;
  final bool isDark;
  final ValueChanged<int> onTabSelected;
  final List<Widget> children;
  final Key? tabsKey;
  final Widget? helpButton;

  static const _items = <_DashboardSectionTab>[
    _DashboardSectionTab(Icons.pie_chart_rounded, 'احصائيات الأرشيف'),
    _DashboardSectionTab(Icons.groups_rounded, 'التمام اليومي'),
    _DashboardSectionTab(Icons.calendar_month_rounded, 'الالتزامات'),
    _DashboardSectionTab(Icons.edit_note_rounded, 'ملاحظاتي', pulse: true),
  ];

  static const _tabHeight = 50.0;
  static const _borderWidth = 1.0;
  static const _strokeWidth = 1.15;
  static const _tabsInset = 32.0;
  static const _tabGap = 12.0;
  static const _containerRadius = 18.0;
  static const _tabRadius = 14.0;
  static const _junctionRadius = 8.0;
  static const _accent = Color(0xFF3B82F6);

  @override
  Widget build(BuildContext context) {
    final surface = isDark ? const Color(0xFF0A3348) : Colors.white;
    final idleSurface =
        isDark ? const Color(0xFF123B52) : const Color(0xFFECEFF5);
    final shadow = isDark ? const Color(0xFF000000) : const Color(0xFF1E293B);
    final outline = isDark ? const Color(0xFF3D5A6E) : const Color(0xFFC5D0DC);

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final selected = visibleIndex.clamp(0, _items.length - 1);
        return LayoutBuilder(
          builder: (context, constraints) {
            final inset = constraints.maxWidth < 720 ? 14.0 : _tabsInset;
            final maxTabW = constraints.maxWidth < 800 ? 175.0 : 230.0;
            final helpSlot = helpButton == null ? 0.0 : 52.0;
            final availableForTabs = constraints.maxWidth -
                (inset * 2) -
                helpSlot -
                (_tabGap * (_items.length - 1));
            final tabWidth =
                (availableForTabs / _items.length).clamp(115.0, maxTabW);
            final rightEdge = constraints.maxWidth - inset;
            final tabRight = rightEdge - selected * (tabWidth + _tabGap);
            final tabLeft = tabRight - tabWidth;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _ConnectedTabShadowPainter(
                        tabLeft: tabLeft,
                        tabRight: tabRight,
                        seam: _tabHeight,
                        color: shadow,
                        containerRadius: _containerRadius,
                        tabRadius: _tabRadius,
                        junctionRadius: _junctionRadius,
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: _tabHeight,
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: surface,
                      borderRadius: BorderRadius.circular(_containerRadius),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(_containerRadius),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                        child: TabBarView(
                          controller: controller,
                          children: children,
                        ),
                      ),
                    ),
                  ),
                ),
                if (helpButton != null)
                  Positioned(
                    left: 0,
                    top: 0,
                    height: _tabHeight,
                    child: Center(child: helpButton),
                  ),
                Positioned(
                  top: 0,
                  right: inset,
                  height: _tabHeight + _borderWidth,
                  child: KeyedSubtree(
                    key: tabsKey,
                    child: ValueListenableBuilder<int>(
                      valueListenable: CommitmentsStore.todayCount,
                      builder: (context, todayCount, _) {
                        return Row(
                          textDirection: TextDirection.rtl,
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var i = 0; i < _items.length; i++) ...[
                              if (i > 0) const SizedBox(width: _tabGap),
                              SizedBox(
                                width: tabWidth,
                                child: _DashboardFolderTab(
                                  item: _items[i],
                                  count: i == 2 ? todayCount : 0,
                                  selected: selected == i,
                                  isDark: isDark,
                                  surface: surface,
                                  idleSurface: idleSurface,
                                  accent: _accent,
                                  onTap: () => onTabSelected(i),
                                ),
                              ),
                            ],
                          ],
                        );
                      },
                    ),
                  ),
                ),
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _ConnectedTabShadowPainter(
                        tabLeft: tabLeft,
                        tabRight: tabRight,
                        seam: _tabHeight,
                        color: outline,
                        containerRadius: _containerRadius,
                        tabRadius: _tabRadius,
                        junctionRadius: _junctionRadius,
                        drawStroke: true,
                      ),
                    ),
                  ),
                ),
                // نجمة «جديد» آخر طبقة عشان تظهر فوق خط حدود التاب.
                for (var i = 0; i < _items.length; i++)
                  if (_items[i].pulse)
                    Positioned(
                      top: -6,
                      left: rightEdge - i * (tabWidth + _tabGap) - tabWidth - 6,
                      child: const IgnorePointer(child: _NewTabBadge()),
                    ),
              ],
            );
          },
        );
      },
    );
  }
}

/// ظل هادي يلف التاب المفتوحة والحاوية كشكل واحد.
class _ConnectedTabShadowPainter extends CustomPainter {
  const _ConnectedTabShadowPainter({
    required this.tabLeft,
    required this.tabRight,
    required this.seam,
    required this.color,
    required this.containerRadius,
    required this.tabRadius,
    required this.junctionRadius,
    this.drawStroke = false,
  });

  final double tabLeft;
  final double tabRight;
  final double seam;
  final Color color;
  final double containerRadius;
  final double tabRadius;
  final double junctionRadius;
  final bool drawStroke;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = _DashboardSectionTabs._strokeWidth;
    final inset = drawStroke ? stroke / 2 : 0.0;
    final left = inset;
    final right = size.width - inset;
    final bottom = size.height - inset;
    final top = inset;
    final cornerStart = left + containerRadius;
    final cornerEnd = right - containerRadius;
    final leftJoin = _joinRadius(tabLeft - cornerStart);
    final rightJoin = _joinRadius(cornerEnd - tabRight);
    final path = Path()
      ..moveTo(left, seam + containerRadius)
      ..arcToPoint(
        Offset(cornerStart, seam),
        radius: Radius.circular(containerRadius),
      );

    if (tabLeft - leftJoin > cornerStart) {
      path.lineTo(tabLeft - leftJoin, seam);
    }

    if (leftJoin > 0) {
      path.quadraticBezierTo(tabLeft, seam, tabLeft, seam - leftJoin);
    } else {
      path.lineTo(tabLeft, seam);
    }

    path
      ..lineTo(tabLeft, top + tabRadius)
      ..arcToPoint(
        Offset(tabLeft + tabRadius, top),
        radius: Radius.circular(tabRadius),
      )
      ..lineTo(tabRight - tabRadius, top)
      ..arcToPoint(
        Offset(tabRight, top + tabRadius),
        radius: Radius.circular(tabRadius),
      )
      ..lineTo(tabRight, seam - rightJoin);

    if (rightJoin > 0) {
      path.quadraticBezierTo(tabRight, seam, tabRight + rightJoin, seam);
    } else {
      path.lineTo(tabRight, seam);
    }

    if (tabRight + rightJoin < cornerEnd) {
      path.lineTo(cornerEnd, seam);
    }

    path
      ..arcToPoint(
        Offset(right, seam + containerRadius),
        radius: Radius.circular(containerRadius),
      )
      ..lineTo(right, bottom - containerRadius)
      ..arcToPoint(
        Offset(right - containerRadius, bottom),
        radius: Radius.circular(containerRadius),
      )
      ..lineTo(left + containerRadius, bottom)
      ..arcToPoint(
        Offset(left, bottom - containerRadius),
        radius: Radius.circular(containerRadius),
      )
      ..close();

    if (!drawStroke) {
      canvas.save();
      canvas.translate(0, 6);
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: 0.10)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
      );
      canvas.restore();
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: 0.06)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
      return;
    }

    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = _DashboardSectionTabs._strokeWidth
        ..color = color
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true,
    );
  }

  double _joinRadius(double room) {
    if (room < 6) return math.max(0.0, room);
    return math.min(junctionRadius, room);
  }

  @override
  bool shouldRepaint(_ConnectedTabShadowPainter oldDelegate) {
    return tabLeft != oldDelegate.tabLeft ||
        tabRight != oldDelegate.tabRight ||
        seam != oldDelegate.seam ||
        color != oldDelegate.color ||
        containerRadius != oldDelegate.containerRadius ||
        tabRadius != oldDelegate.tabRadius ||
        junctionRadius != oldDelegate.junctionRadius ||
        drawStroke != oldDelegate.drawStroke;
  }
}

class _DashboardFolderTab extends StatelessWidget {
  const _DashboardFolderTab({
    required this.item,
    required this.selected,
    required this.isDark,
    required this.surface,
    required this.idleSurface,
    required this.accent,
    required this.onTap,
    this.count = 0,
  });

  final _DashboardSectionTab item;
  final int count;
  final bool selected;
  final bool isDark;
  final Color surface;
  final Color idleSurface;
  final Color accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.vertical(top: Radius.circular(14));
    final activeText = isDark ? Colors.white : const Color(0xFF0F2744);
    final idleText = isDark ? Colors.white60 : const Color(0xFF64748B);
    final iconColor =
        selected ? accent : (isDark ? Colors.white54 : const Color(0xFF475569));
    return Padding(
      // التاب المقفولة تنزل لحد خط الحاوية، والمفتوحة تغطيه.
      padding: EdgeInsets.only(
        bottom: selected
            ? 0
            : _DashboardSectionTabs._borderWidth +
                _DashboardSectionTabs._strokeWidth / 2,
      ),
      child: Material(
        color: Colors.transparent,
        child: Ink(
          decoration: BoxDecoration(
            color: selected ? surface : idleSurface,
            borderRadius: radius,
          ),
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(item.icon, size: 20, color: iconColor),
                  const SizedBox(width: 6),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        item.label,
                        maxLines: 1,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 14.5,
                          fontWeight:
                              selected ? FontWeight.w800 : FontWeight.w600,
                          color: selected ? activeText : idleText,
                        ),
                      ),
                    ),
                  ),
                  if (count > 0) ...[
                    const SizedBox(width: 6),
                    _TodayCountBadge(count: count),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// علم دليل لوحة المعلومات: خلفية دائرية بتنبض زي تمييز تاب «حول التطبيق».
class _PulsingFlagButton extends StatefulWidget {
  const _PulsingFlagButton({
    super.key,
    required this.isDark,
    required this.onPressed,
  });

  final bool isDark;
  final VoidCallback onPressed;

  @override
  State<_PulsingFlagButton> createState() => _PulsingFlagButtonState();
}

class _PulsingFlagButtonState extends State<_PulsingFlagButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _pulse;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1350),
    );
    _pulse = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOutSine,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (disableAnimations) {
      if (_controller.isAnimating) _controller.stop();
      _controller.value = 0.6;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final iconColor = widget.isDark
        ? const Color(0xFFFBBF24)
        : const Color(0xFFD97706);
    return Tooltip(
      message: 'دليل لوحة المعلومات',
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, _) {
          final t = _pulse.value;
          final fill = widget.isDark
              ? Color.lerp(
                  const Color(0xFF3A280A),
                  const Color(0xFF5D3E0D),
                  t,
                )!
              : Color.lerp(
                  const Color(0xFFFFF8E1),
                  const Color(0xFFFFE599),
                  t,
                )!;
          final border = const Color(0xFFF59E0B).withValues(
            alpha: (widget.isDark ? 0.45 : 0.50) + (0.45 * t),
          );
          final glow = const Color(0xFFF59E0B).withValues(
            alpha: (widget.isDark ? 0.22 : 0.28) + (0.35 * t),
          );
          return CustomPaint(
            painter: _CirclePulsePainter(
              fill: fill,
              border: border,
              glow: glow,
              spread: 1 + (3.5 * t),
            ),
            child: Material(
              type: MaterialType.transparency,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: widget.onPressed,
                child: SizedBox(
                  width: _CirclePulsePainter.box,
                  height: _CirclePulsePainter.box,
                  child: Icon(
                    Icons.tour_outlined,
                    color: iconColor,
                    size: 22,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// وميض دائري حوالين زر العلم. الظل المربع بيتقص على حدود الويدجت،
/// فالرسم هنا دايماً دواير حتى لما الوهج يخرج برّه الزر.
class _CirclePulsePainter extends CustomPainter {
  const _CirclePulsePainter({
    required this.fill,
    required this.border,
    required this.glow,
    required this.spread,
  });

  /// مساحة الرسم كلها، عشان حلقة الوميض تفضل جواها ومتتقصّش مربع.
  static const double box = 50;

  /// نصف قطر زر العلم نفسه (القطر ٤٠، والحلقة تكبر جوا الصندوق).
  static const double radius = 20;

  final Color fill;
  final Color border;
  final Color glow;
  final double spread;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final outer = (radius + spread).clamp(radius, box / 2 - 1);

    final glowPaint = Paint()
      ..color = glow
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    canvas.drawCircle(center, outer, glowPaint);

    canvas.drawCircle(
      center,
      outer,
      Paint()
        ..color = glow
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    canvas.drawCircle(center, radius, Paint()..color = fill);
    canvas.drawCircle(
      center,
      radius - 0.7,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = border,
    );
  }

  @override
  bool shouldRepaint(covariant _CirclePulsePainter oldDelegate) {
    return oldDelegate.fill != fill ||
        oldDelegate.border != border ||
        oldDelegate.glow != glow ||
        oldDelegate.spread != spread;
  }
}

/// نجمة حمرا (starburst) مكتوب جواها «جديد»، مايلة ميلة خفيفة.
class _NewTabBadge extends StatelessWidget {
  const _NewTabBadge();

  static const double _size = 30;

  /// ميلة خفيفة عكس عقارب الساعة (حوالي 14 درجة).
  static const double _tilt = -0.25;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: _tilt,
      child: SizedBox(
        width: _size,
        height: _size,
        child: CustomPaint(
          painter: const _StarBurstPainter(Color(0xFFDC2626)),
          child: const Center(
            child: Text(
              'جديد',
              maxLines: 1,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 8,
                height: 1,
                fontWeight: FontWeight.w900,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _StarBurstPainter extends CustomPainter {
  const _StarBurstPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const points = 12;
    final center = size.center(Offset.zero);
    final outer = size.shortestSide / 2;
    final inner = outer * 0.8;
    final path = Path();
    for (var i = 0; i < points * 2; i++) {
      final radius = i.isEven ? outer : inner;
      final angle = -math.pi / 2 + i * math.pi / points;
      final p = center + Offset(math.cos(angle), math.sin(angle)) * radius;
      if (i == 0) {
        path.moveTo(p.dx, p.dy);
      } else {
        path.lineTo(p.dx, p.dy);
      }
    }
    path.close();
    // ظل خفيف يطلّع النجمة من فوق التاب.
    canvas.drawShadow(path, Colors.black54, 2.5, true);
    canvas.drawPath(path, Paint()..color = color);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 1.4
        ..color = Colors.white.withValues(alpha: 0.9),
    );
  }

  @override
  bool shouldRepaint(covariant _StarBurstPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _TodayCountBadge extends StatelessWidget {
  const _TodayCountBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final text = count > 99 ? '99+' : '$count';
    final size = text.length > 2
        ? 28.0
        : text.length > 1
            ? 24.0
            : 22.0;
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColor.secondaryColor,
          shape: BoxShape.circle,
        ),
        child: Center(
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: text.length > 2 ? 9 : 11,
              height: 1,
            ),
          ),
        ),
      ),
    );
  }
}

class _RangeChip extends StatelessWidget {
  const _RangeChip({
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final background = selected
        ? AppColor.primaryColor
        : isDark
            ? const Color(0xFF0A3348)
            : Colors.white;
    final foreground = selected
        ? Colors.white
        : isDark
            ? Colors.white
            : const Color(0xFF334155);
    return Material(
      color: background,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected
                  ? AppColor.primaryColor
                  : isDark
                      ? Colors.white24
                      : const Color(0xFFDCE3EC),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: foreground,
            ),
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.child,
    this.color,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget child;
  final Color? color;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? (isDark ? const Color(0xFF0A3348) : Colors.white),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? Colors.white10 : const Color(0xFFE6EDF5),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.045),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.value,
    required this.label,
    required this.icon,
    required this.valueColor,
    required this.cardBackground,
    required this.isDark,
    this.layoutRowHeight,
    this.isLoading = false,
  });

  final String value;
  final String label;
  final IconData icon;
  final Color valueColor;
  final Color cardBackground;
  final bool isDark;
  final double? layoutRowHeight;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final bg = isDark
        ? Color.alphaBlend(
            valueColor.withValues(alpha: 0.12),
            const Color(0xFF0A3348),
          )
        : cardBackground;

    final borderColor = isDark
        ? valueColor.withValues(alpha: 0.35)
        : valueColor.withValues(alpha: 0.22);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1.2),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: valueColor.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final h = constraints.maxHeight.isFinite
                ? constraints.maxHeight
                : (layoutRowHeight ?? 140.0);
            final iconSize = (h * 0.68).clamp(36.0, 104.0);
            final valFont = (h * 0.21).clamp(16.0, 35.0);
            final labelFont = (h * 0.105).clamp(10.0, 16.5);
            final sidePad = (constraints.maxWidth * 0.07).clamp(6.0, 16.0);

            return Stack(
              fit: StackFit.expand,
              children: [
                // Background icon at bottom-left
                Positioned(
                  left: 6.0,
                  bottom: 4.0,
                  child: Icon(
                    icon,
                    size: iconSize,
                    color: valueColor.withValues(
                      alpha: isDark ? 0.22 : 0.14,
                    ),
                  ),
                ),
                // Foreground content
                Padding(
                  padding: EdgeInsets.fromLTRB(sidePad, 18, sidePad, 12),
                  child: Directionality(
                    textDirection: TextDirection.rtl,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Number
                        Padding(
                          padding: const EdgeInsets.only(right: 2),
                          child: isLoading
                              ? Padding(
                                  padding:
                                      const EdgeInsets.symmetric(vertical: 4),
                                  child: _StatsShimmerLine(
                                    isDark: isDark,
                                    width: (valFont * 1.9).clamp(50.0, 75.0),
                                    height: valFont * 0.95,
                                    radius: 7,
                                  ),
                                )
                              : FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Text(
                                    value,
                                    textDirection: TextDirection.ltr,
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: valFont,
                                      fontWeight: FontWeight.w900,
                                      color: valueColor,
                                      height: 1.05,
                                    ),
                                  ),
                                ),
                        ),
                        const SizedBox(height: 3),
                        // Label
                        Padding(
                          padding: const EdgeInsets.only(right: 2),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              label,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: labelFont,
                                fontWeight: FontWeight.w800,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF1E293B),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PersonalWaredKpiCard extends StatelessWidget {
  const _PersonalWaredKpiCard({
    required this.total,
    this.distributed,
    this.newCount,
    this.startDate,
    this.endDate,
    required this.isDark,
    this.layoutRowHeight,
    this.isLoading = false,
  });

  final int total;
  final int? distributed;
  final int? newCount;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool isDark;
  final double? layoutRowHeight;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final rawNew = newCount ?? 0;
    final totalVal = total;
    final newVal = totalVal > 0 ? math.min(rawNew, totalVal) : 0;
    final distributedVal = distributed ?? math.max(0, totalVal - newVal);
    final distributedPct = totalVal > 0
        ? ((distributedVal / totalVal) * 100).round().clamp(0, 100)
        : 0;
    final newPct = totalVal > 0 ? (100 - distributedPct).clamp(0, 100) : 0;

    final bg = isDark
        ? Color.alphaBlend(
            const Color(0xFFEA580C).withValues(alpha: 0.12),
            const Color(0xFF0A3348),
          )
        : const Color(0xFFFFF9F5);

    final borderColor = isDark
        ? const Color(0xFFEA580C).withValues(alpha: 0.35)
        : const Color(0xFFFFD4B8);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1.2),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFFEA580C).withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final h = constraints.maxHeight.isFinite
                ? constraints.maxHeight
                : (layoutRowHeight ?? 140.0);
            final iconSize = (h * 0.52).clamp(50.0, 90.0);
            final valFont = (h * 0.21).clamp(16.0, 35.0);
            final labelFont = (h * 0.105).clamp(10.0, 16.5);
            final subCardMinH = (h * 0.35).clamp(52.0, 68.0);
            final subCardVertPad = (h * 0.05).clamp(7.0, 11.0);

            return Stack(
              fit: StackFit.expand,
              children: [
                Positioned(
                  left: 14.0,
                  top: 2,
                  child: Icon(
                    Icons.mail_rounded,
                    size: iconSize,
                    color: const Color(0xFFEA580C).withValues(
                      alpha: isDark ? 0.22 : 0.14,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 18, 14, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Top section: Total value + Label
                      Directionality(
                        textDirection: TextDirection.rtl,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 2),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              isLoading
                                  ? Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 4),
                                      child: _StatsShimmerLine(
                                        isDark: isDark,
                                        width:
                                            (valFont * 1.9).clamp(50.0, 75.0),
                                        height: valFont * 0.95,
                                        radius: 7,
                                      ),
                                    )
                                  : FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment:
                                          AlignmentDirectional.centerStart,
                                      child: Text(
                                        '$totalVal',
                                        textDirection: TextDirection.ltr,
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: valFont,
                                          fontWeight: FontWeight.w900,
                                          color: const Color(0xFFEA580C),
                                          height: 1.05,
                                        ),
                                      ),
                                    ),
                              const SizedBox(height: 3),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(
                                  'الوارد',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: labelFont,
                                    fontWeight: FontWeight.w800,
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF1E293B),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const Spacer(),
                      // Middle section: The two mini-cards (الوارد حديثاً on the right, تم التوزيع on the left)
                      Directionality(
                        textDirection: TextDirection.rtl,
                        child: Row(
                          children: [
                            // Sub-card 1 (Right): الوارد حديثاً
                            Expanded(
                              child: _WaredRecentClickableCard(
                                key: const ValueKey(
                                    'wared_recent_clickable_action'),
                                count: newVal,
                                startDate: startDate,
                                endDate: endDate,
                                isDark: isDark,
                                isLoading: isLoading,
                                minHeight: subCardMinH,
                                verticalPadding: subCardVertPad,
                              ),
                            ),
                            const SizedBox(width: 8),
                            // Sub-card 2 (Left): تم التوزيع
                            Expanded(
                              child: Container(
                                constraints:
                                    BoxConstraints(minHeight: subCardMinH),
                                padding: EdgeInsets.symmetric(
                                    horizontal: 8, vertical: subCardVertPad),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF16A34A)
                                          .withValues(alpha: 0.16)
                                      : const Color(0xFFF0FDF4),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isDark
                                        ? const Color(0xFF22C55E)
                                            .withValues(alpha: 0.4)
                                        : const Color(0xFF86EFAC)
                                            .withValues(alpha: 0.8),
                                    width: 1.0,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.check_circle_outline_rounded,
                                      size: 20,
                                      color: Color(0xFF16A34A),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          isLoading
                                              ? Padding(
                                                  padding: const EdgeInsets
                                                      .symmetric(vertical: 2),
                                                  child: _StatsShimmerLine(
                                                    isDark: isDark,
                                                    width: 38,
                                                    height: 19,
                                                    radius: 5,
                                                  ),
                                                )
                                              : FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  alignment:
                                                      AlignmentDirectional
                                                          .centerStart,
                                                  child: Text(
                                                    '$distributedVal',
                                                    textDirection:
                                                        TextDirection.ltr,
                                                    style: const TextStyle(
                                                      fontFamily: 'Cairo',
                                                      fontSize: 20,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      color: Color(0xFF16A34A),
                                                      height: 1.05,
                                                    ),
                                                  ),
                                                ),
                                          const SizedBox(height: 2),
                                          const FittedBox(
                                            fit: BoxFit.scaleDown,
                                            alignment: AlignmentDirectional
                                                .centerStart,
                                            child: Text(
                                              'تم التوزيع',
                                              maxLines: 1,
                                              style: TextStyle(
                                                fontFamily: 'Cairo',
                                                fontSize: 13,
                                                fontWeight: FontWeight.w800,
                                                color: Color(0xFF15803D),
                                                height: 1.15,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 7),
                      // Bottom section: Dual Progress Bar + Percentages (RTL aligned with the cards above)
                      Directionality(
                        textDirection: TextDirection.rtl,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: SizedBox(
                                height: 5.5,
                                child: isLoading
                                    ? _StatsShimmerLine(
                                        isDark: isDark,
                                        width: double.infinity,
                                        height: 5.5,
                                        radius: 6,
                                      )
                                    : (totalVal > 0
                                        ? Row(
                                            children: [
                                              Expanded(
                                                flex: math.max(newPct, 1),
                                                child: Container(
                                                    color: const Color(
                                                        0xFF0284C7)),
                                              ),
                                              const SizedBox(width: 2),
                                              Expanded(
                                                flex:
                                                    math.max(distributedPct, 1),
                                                child: Container(
                                                    color: const Color(
                                                        0xFF16A34A)),
                                              ),
                                            ],
                                          )
                                        : Container(
                                            color: isDark
                                                ? Colors.white12
                                                : const Color(0xFFE2E8F0),
                                          )),
                              ),
                            ),
                            const SizedBox(height: 3),
                            isLoading
                                ? Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      _StatsShimmerLine(
                                        isDark: isDark,
                                        width: 28,
                                        height: 11,
                                        radius: 3,
                                      ),
                                      _StatsShimmerLine(
                                        isDark: isDark,
                                        width: 28,
                                        height: 11,
                                        radius: 3,
                                      ),
                                    ],
                                  )
                                : Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        '$newPct%',
                                        style: const TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF0284C7),
                                        ),
                                      ),
                                      Text(
                                        '$distributedPct%',
                                        style: const TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF16A34A),
                                        ),
                                      ),
                                    ],
                                  ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _WaredRecentClickableCard extends StatefulWidget {
  const _WaredRecentClickableCard({
    super.key,
    required this.count,
    this.startDate,
    this.endDate,
    required this.isDark,
    this.isLoading = false,
    this.minHeight,
    this.verticalPadding,
  });

  final int count;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool isDark;
  final bool isLoading;
  final double? minHeight;
  final double? verticalPadding;

  @override
  State<_WaredRecentClickableCard> createState() =>
      _WaredRecentClickableCardState();
}

class _WaredRecentClickableCardState extends State<_WaredRecentClickableCard>
    with SingleTickerProviderStateMixin {
  bool _isHovered = false;
  late final AnimationController _animController;
  late final Animation<double> _slide;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    )..repeat(reverse: true);

    _slide = Tween<double>(begin: 1.5, end: -5.5).animate(
      CurvedAnimation(
        parent: _animController,
        curve: Curves.easeInOutSine,
      ),
    );
  }

  @override
  void reassemble() {
    super.reassemble();
    _animController.duration = const Duration(milliseconds: 400);
    _slide = Tween<double>(begin: 1.5, end: -5.5).animate(
      CurvedAnimation(
        parent: _animController,
        curve: Curves.easeInOutSine,
      ),
    );
    if (!_animController.isAnimating) {
      _animController.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final newVal = widget.count;

    return _RecentButtonTapHint(
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onHover: (hovering) {
              if (_isHovered != hovering) {
                setState(() => _isHovered = hovering);
              }
            },
            onTap: () {
              if (widget.startDate != null &&
                  widget.endDate != null &&
                  Get.isRegistered<InboxControllerWared>()) {
                Get.find<InboxControllerWared>().filterDocumentsByDate(
                  dp.DatePeriod(widget.startDate!, widget.endDate!),
                );
              }
              if (Get.isRegistered<MainPageController>()) {
                Get.find<MainPageController>().changePage(
                  MainPageController.waredRecentPage,
                );
              }
            },
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: widget.minHeight ?? 54.0,
              ),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                padding: EdgeInsets.fromLTRB(
                  8,
                  1,
                  8,
                  widget.verticalPadding ?? 6.0,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? (_isHovered
                          ? const Color(0xFF0284C7).withValues(alpha: 0.22)
                          : const Color(0xFF0284C7).withValues(alpha: 0.16))
                      : (_isHovered
                          ? const Color(0xFFE0F2FE)
                          : const Color(0xFFF0F9FF)),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isDark
                        ? (_isHovered
                            ? const Color(0xFF38BDF8).withValues(alpha: 0.65)
                            : const Color(0xFF0284C7).withValues(alpha: 0.40))
                        : (_isHovered
                            ? const Color(0xFF0284C7).withValues(alpha: 0.95)
                            : const Color(0xFFBAE6FD).withValues(alpha: 0.80)),
                    width: _isHovered ? 1.3 : 1.0,
                  ),
                  boxShadow: _isHovered && !isDark
                      ? [
                          BoxShadow(
                            color:
                                const Color(0xFF0284C7).withValues(alpha: 0.08),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Tooltip(
                        message: 'عرض مكاتبات الوارد حديثاً',
                        waitDuration: const Duration(milliseconds: 400),
                        child: AnimatedBuilder(
                          animation: _animController,
                          builder: (context, _) {
                            final slide = _slide.value;
                            return SizedBox(
                              width: 22,
                              height: 16,
                              child: Center(
                                child: Transform.translate(
                                  offset: Offset(
                                    slide + (_isHovered ? -1.5 : 0.0),
                                    16,
                                  ),
                                  child: Icon(
                                    Icons.chevron_left_rounded,
                                    textDirection: TextDirection.ltr,
                                    size: 22,
                                    color: isDark
                                        ? (_isHovered
                                            ? const Color(0xFF7DD3FC)
                                            : const Color(0xFF38BDF8))
                                        : (_isHovered
                                            ? const Color(0xFF0369A1)
                                            : const Color(0xFF0284C7)),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        const Icon(
                          Icons.description_outlined,
                          size: 20,
                          color: Color(0xFF0284C7),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              widget.isLoading
                                  ? Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 2,
                                      ),
                                      child: _StatsShimmerLine(
                                        isDark: isDark,
                                        width: 38,
                                        height: 19,
                                        radius: 5,
                                      ),
                                    )
                                  : FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment:
                                          AlignmentDirectional.centerStart,
                                      child: Text(
                                        '$newVal',
                                        textDirection: TextDirection.ltr,
                                        style: const TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 20,
                                          fontWeight: FontWeight.w900,
                                          color: Color(0xFF0284C7),
                                          height: 1.05,
                                        ),
                                      ),
                                    ),
                              const SizedBox(height: 2),
                              const FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(
                                  'الوارد حديثاً',
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF0369A1),
                                    height: 1.15,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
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
}

class _PersonalSaderKpiCard extends StatelessWidget {
  const _PersonalSaderKpiCard({
    required this.total,
    this.confirmed,
    this.newCount,
    this.startDate,
    this.endDate,
    required this.isDark,
    this.layoutRowHeight,
    this.isLoading = false,
  });

  final int total;
  final int? confirmed;
  final int? newCount;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool isDark;
  final double? layoutRowHeight;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final rawNew = newCount ?? 0;
    final totalVal = total;
    final newVal = totalVal > 0 ? math.min(rawNew, totalVal) : 0;
    final confirmedVal = confirmed ?? math.max(0, totalVal - newVal);
    final confirmedPct = totalVal > 0
        ? ((confirmedVal / totalVal) * 100).round().clamp(0, 100)
        : 0;
    final newPct = totalVal > 0 ? (100 - confirmedPct).clamp(0, 100) : 0;

    final bg = isDark
        ? Color.alphaBlend(
            const Color(0xFF0D9488).withValues(alpha: 0.12),
            const Color(0xFF0A3348),
          )
        : const Color(0xFFF0FDFA);

    final borderColor = isDark
        ? const Color(0xFF0D9488).withValues(alpha: 0.35)
        : const Color(0xFF99F6E4);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1.2),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF0D9488).withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final h = constraints.maxHeight.isFinite
                ? constraints.maxHeight
                : (layoutRowHeight ?? 140.0);
            final iconSize = (h * 0.52).clamp(50.0, 90.0);
            final valFont = (h * 0.21).clamp(16.0, 35.0);
            final labelFont = (h * 0.105).clamp(10.0, 16.5);
            final subCardMinH = (h * 0.35).clamp(52.0, 68.0);
            final subCardVertPad = (h * 0.05).clamp(7.0, 11.0);

            return Stack(
              fit: StackFit.expand,
              children: [
                Positioned(
                  left: 14.0,
                  top: 2,
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Icon(
                      Icons.send_rounded,
                      size: iconSize,
                      color: const Color(0xFF0D9488).withValues(
                        alpha: isDark ? 0.22 : 0.14,
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 18, 14, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Top section: Total value + Label
                      Directionality(
                        textDirection: TextDirection.rtl,
                        child: Padding(
                          padding: const EdgeInsets.only(right: 2),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              isLoading
                                  ? Padding(
                                      padding: const EdgeInsets.symmetric(
                                          vertical: 4),
                                      child: _StatsShimmerLine(
                                        isDark: isDark,
                                        width:
                                            (valFont * 1.9).clamp(50.0, 75.0),
                                        height: valFont * 0.95,
                                        radius: 7,
                                      ),
                                    )
                                  : FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment:
                                          AlignmentDirectional.centerStart,
                                      child: Text(
                                        '$totalVal',
                                        textDirection: TextDirection.ltr,
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: valFont,
                                          fontWeight: FontWeight.w900,
                                          color: const Color(0xFF0D9488),
                                          height: 1.05,
                                        ),
                                      ),
                                    ),
                              const SizedBox(height: 3),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(
                                  'الصادر',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: labelFont,
                                    fontWeight: FontWeight.w800,
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF1E293B),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const Spacer(),
                      // Middle section: The two mini-cards (صادر حديثاً on the right, تم التصديق on the left)
                      Directionality(
                        textDirection: TextDirection.rtl,
                        child: Row(
                          children: [
                            // Sub-card 1 (Right): صادر حديثاً
                            Expanded(
                              child: _SaderRecentClickableCard(
                                key: const ValueKey(
                                    'sader_recent_clickable_action'),
                                count: newVal,
                                startDate: startDate,
                                endDate: endDate,
                                isDark: isDark,
                                isLoading: isLoading,
                                minHeight: subCardMinH,
                                verticalPadding: subCardVertPad,
                              ),
                            ),
                            const SizedBox(width: 8),
                            // Sub-card 2 (Left): تم التصديق
                            Expanded(
                              child: Container(
                                constraints:
                                    BoxConstraints(minHeight: subCardMinH),
                                padding: EdgeInsets.symmetric(
                                    horizontal: 8, vertical: subCardVertPad),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF16A34A)
                                          .withValues(alpha: 0.16)
                                      : const Color(0xFFF0FDF4),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isDark
                                        ? const Color(0xFF22C55E)
                                            .withValues(alpha: 0.4)
                                        : const Color(0xFF86EFAC)
                                            .withValues(alpha: 0.8),
                                    width: 1.0,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(
                                      Icons.verified_outlined,
                                      size: 20,
                                      color: Color(0xFF16A34A),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          isLoading
                                              ? Padding(
                                                  padding: const EdgeInsets
                                                      .symmetric(vertical: 2),
                                                  child: _StatsShimmerLine(
                                                    isDark: isDark,
                                                    width: 38,
                                                    height: 19,
                                                    radius: 5,
                                                  ),
                                                )
                                              : FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  alignment:
                                                      AlignmentDirectional
                                                          .centerStart,
                                                  child: Text(
                                                    '$confirmedVal',
                                                    textDirection:
                                                        TextDirection.ltr,
                                                    style: const TextStyle(
                                                      fontFamily: 'Cairo',
                                                      fontSize: 20,
                                                      fontWeight:
                                                          FontWeight.w900,
                                                      color: Color(0xFF16A34A),
                                                      height: 1.05,
                                                    ),
                                                  ),
                                                ),
                                          const SizedBox(height: 2),
                                          const FittedBox(
                                            fit: BoxFit.scaleDown,
                                            alignment: AlignmentDirectional
                                                .centerStart,
                                            child: Text(
                                              'تم التصديق',
                                              maxLines: 1,
                                              style: TextStyle(
                                                fontFamily: 'Cairo',
                                                fontSize: 13,
                                                fontWeight: FontWeight.w800,
                                                color: Color(0xFF15803D),
                                                height: 1.15,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 7),
                      // Bottom section: Dual Progress Bar + Percentages
                      Directionality(
                        textDirection: TextDirection.rtl,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: SizedBox(
                                height: 5.5,
                                child: isLoading
                                    ? _StatsShimmerLine(
                                        isDark: isDark,
                                        width: double.infinity,
                                        height: 5.5,
                                        radius: 6,
                                      )
                                    : (totalVal > 0
                                        ? Row(
                                            children: [
                                              Expanded(
                                                flex: newPct > 0 ? newPct : 1,
                                                child: Container(
                                                  color: newPct > 0
                                                      ? const Color(0xFF0284C7)
                                                      : Colors.transparent,
                                                ),
                                              ),
                                              Expanded(
                                                flex: confirmedPct > 0
                                                    ? confirmedPct
                                                    : 1,
                                                child: Container(
                                                  color: confirmedPct > 0
                                                      ? const Color(0xFF16A34A)
                                                      : Colors.transparent,
                                                ),
                                              ),
                                            ],
                                          )
                                        : Container(
                                            color: isDark
                                                ? Colors.white12
                                                : const Color(0xFFE2E8F0),
                                          )),
                              ),
                            ),
                            const SizedBox(height: 3),
                            isLoading
                                ? Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      _StatsShimmerLine(
                                        isDark: isDark,
                                        width: 28,
                                        height: 11,
                                        radius: 3,
                                      ),
                                      _StatsShimmerLine(
                                        isDark: isDark,
                                        width: 28,
                                        height: 11,
                                        radius: 3,
                                      ),
                                    ],
                                  )
                                : Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        '$newPct%',
                                        style: const TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF0284C7),
                                        ),
                                      ),
                                      Text(
                                        '$confirmedPct%',
                                        style: const TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF16A34A),
                                        ),
                                      ),
                                    ],
                                  ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SaderRecentClickableCard extends StatefulWidget {
  const _SaderRecentClickableCard({
    super.key,
    required this.count,
    this.startDate,
    this.endDate,
    required this.isDark,
    this.isLoading = false,
    this.minHeight,
    this.verticalPadding,
  });

  final int count;
  final DateTime? startDate;
  final DateTime? endDate;
  final bool isDark;
  final bool isLoading;
  final double? minHeight;
  final double? verticalPadding;

  @override
  State<_SaderRecentClickableCard> createState() =>
      _SaderRecentClickableCardState();
}

class _SaderRecentClickableCardState extends State<_SaderRecentClickableCard>
    with SingleTickerProviderStateMixin {
  bool _isHovered = false;
  late final AnimationController _animController;
  late final Animation<double> _slide;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    )..repeat(reverse: true);

    _slide = Tween<double>(begin: 1.5, end: -5.5).animate(
      CurvedAnimation(
        parent: _animController,
        curve: Curves.easeInOutSine,
      ),
    );
  }

  @override
  void reassemble() {
    super.reassemble();
    _animController.duration = const Duration(milliseconds: 400);
    _slide = Tween<double>(begin: 1.5, end: -5.5).animate(
      CurvedAnimation(
        parent: _animController,
        curve: Curves.easeInOutSine,
      ),
    );
    if (!_animController.isAnimating) {
      _animController.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final newVal = widget.count;

    return _RecentButtonTapHint(
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onHover: (hovering) {
              if (_isHovered != hovering) {
                setState(() => _isHovered = hovering);
              }
            },
            onTap: () {
              if (widget.startDate != null &&
                  widget.endDate != null &&
                  Get.isRegistered<InboxControllerSader>()) {
                Get.find<InboxControllerSader>().filterDocumentsByDate(
                  dp.DatePeriod(widget.startDate!, widget.endDate!),
                );
              }
              if (Get.isRegistered<MainPageController>()) {
                Get.find<MainPageController>().changePage(
                  MainPageController.saderRecentPage,
                );
              }
            },
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: widget.minHeight ?? 54.0,
              ),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                curve: Curves.easeOut,
                padding: EdgeInsets.fromLTRB(
                  8,
                  1,
                  8,
                  widget.verticalPadding ?? 6.0,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? (_isHovered
                          ? const Color(0xFF0284C7).withValues(alpha: 0.22)
                          : const Color(0xFF0284C7).withValues(alpha: 0.16))
                      : (_isHovered
                          ? const Color(0xFFE0F2FE)
                          : const Color(0xFFF0F9FF)),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isDark
                        ? (_isHovered
                            ? const Color(0xFF38BDF8).withValues(alpha: 0.65)
                            : const Color(0xFF0284C7).withValues(alpha: 0.40))
                        : (_isHovered
                            ? const Color(0xFF0284C7).withValues(alpha: 0.95)
                            : const Color(0xFFBAE6FD).withValues(alpha: 0.80)),
                    width: _isHovered ? 1.3 : 1.0,
                  ),
                  boxShadow: _isHovered && !isDark
                      ? [
                          BoxShadow(
                            color:
                                const Color(0xFF0284C7).withValues(alpha: 0.08),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Tooltip(
                        message: 'عرض مكاتبات الصادر حديثاً',
                        waitDuration: const Duration(milliseconds: 400),
                        child: AnimatedBuilder(
                          animation: _animController,
                          builder: (context, _) {
                            final slide = _slide.value;
                            return SizedBox(
                              width: 22,
                              height: 16,
                              child: Center(
                                child: Transform.translate(
                                  offset: Offset(
                                    slide + (_isHovered ? -1.5 : 0.0),
                                    16,
                                  ),
                                  child: Icon(
                                    Icons.chevron_left_rounded,
                                    textDirection: TextDirection.ltr,
                                    size: 22,
                                    color: isDark
                                        ? (_isHovered
                                            ? const Color(0xFF7DD3FC)
                                            : const Color(0xFF38BDF8))
                                        : (_isHovered
                                            ? const Color(0xFF0369A1)
                                            : const Color(0xFF0284C7)),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        Transform.rotate(
                          angle: -math.pi / 4,
                          child: const Icon(
                            Icons.send_rounded,
                            size: 20,
                            color: Color(0xFF0284C7),
                            textDirection: TextDirection.ltr,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              widget.isLoading
                                  ? Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 2,
                                      ),
                                      child: _StatsShimmerLine(
                                        isDark: isDark,
                                        width: 38,
                                        height: 19,
                                        radius: 5,
                                      ),
                                    )
                                  : FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment:
                                          AlignmentDirectional.centerStart,
                                      child: Text(
                                        '$newVal',
                                        textDirection: TextDirection.ltr,
                                        style: const TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 20,
                                          fontWeight: FontWeight.w900,
                                          color: Color(0xFF0284C7),
                                          height: 1.05,
                                        ),
                                      ),
                                    ),
                              const SizedBox(height: 2),
                              const FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(
                                  'الصادر حديثاً',
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF0369A1),
                                    height: 1.15,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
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
}

/// إيد ضاغطة تظهر فوق زر الوارد/الصادر حديثاً أثناء خطوة الدليل.
class _RecentButtonTapHint extends StatelessWidget {
  const _RecentButtonTapHint({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<WorkflowTourService>()) return child;
    return ValueListenableBuilder<bool>(
      valueListenable: Get.find<WorkflowTourService>().recentButtonsTapHint,
      builder: (context, show, _) {
        return Stack(
          clipBehavior: Clip.none,
          children: [
            child,
            if (show)
              const Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: Center(child: _PressingHand()),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _PressingHand extends StatefulWidget {
  const _PressingHand();

  @override
  State<_PressingHand> createState() => _PressingHandState();
}

class _PressingHandState extends State<_PressingHand>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = Curves.easeInOut.transform(_controller.value);
        return Transform.translate(
          offset: Offset(0, 5 - (9 * t)),
          child: Transform.scale(
            scale: 1 - (0.1 * t),
            child: Transform.rotate(
              angle: -0.55,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFF03416A),
                    width: 1.4,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF03416A).withValues(alpha: 0.35),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.touch_app_rounded,
                  color: Color(0xFF03416A),
                  size: 22,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.value,
    required this.title,
    required this.icon,
    required this.accent,
    required this.surface,
    required this.isDark,
    this.iconLeft = 8.0,
    this.isLoading = false,
    this.topPadding,
    this.titleFontSize,
  });

  final String value;
  final String title;
  final IconData icon;
  final Color accent;
  final Color surface;
  final bool isDark;
  final double iconLeft;
  final bool isLoading;
  final double? topPadding;
  final double? titleFontSize;

  @override
  Widget build(BuildContext context) {
    final cardColor = isDark
        ? Color.alphaBlend(
            accent.withValues(alpha: 0.16), const Color(0xFF0A3348))
        : surface;

    return _Panel(
      padding: EdgeInsets.zero,
      color: cardColor,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final height = constraints.maxHeight;
            final widthScale = (constraints.maxWidth / 200).clamp(0.72, 1.0);
            final titleSize =
                (titleFontSize ?? (height * 0.115).clamp(9.0, 14.5)) *
                    widthScale;
            final valueSize = (height * 0.24).clamp(14.0, 28.0) * widthScale;
            final iconSize = (height * 0.72).clamp(36.0, 100.0);
            final defaultVertPadding = (height * 0.065).clamp(6.0, 10.0);
            final resolvedTopPadding =
                topPadding ?? (height * 0.18).clamp(14.0, 32.0);
            final bottomPadding = resolvedTopPadding;
            final horizPadding =
                (constraints.maxWidth * 0.08).clamp(10.0, 14.0);
            final iconBottom = (defaultVertPadding * 0.5).clamp(2.0, 6.0);
            return Stack(
              fit: StackFit.expand,
              children: [
                Positioned(
                  left: iconLeft,
                  bottom: iconBottom,
                  child: Icon(
                    icon,
                    size: iconSize,
                    color: accent.withValues(alpha: isDark ? 0.22 : 0.14),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    horizPadding,
                    resolvedTopPadding,
                    horizPadding,
                    bottomPadding,
                  ),
                  child: Directionality(
                    textDirection: TextDirection.rtl,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.start,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: titleSize,
                            fontWeight: FontWeight.w800,
                            height: 1.15,
                            color:
                                isDark ? Colors.white : const Color(0xFF0F2744),
                          ),
                        ),
                        const Spacer(),
                        isLoading
                            ? Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 2),
                                child: _StatsShimmerLine(
                                  isDark: isDark,
                                  width: (valueSize * 1.8).clamp(36.0, 65.0),
                                  height: valueSize * 0.85,
                                  radius: 5,
                                ),
                              )
                            : FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: AlignmentDirectional.centerStart,
                                child: Text(
                                  value,
                                  textDirection: TextDirection.ltr,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: valueSize,
                                    fontWeight: FontWeight.w800,
                                    height: 1,
                                    color: accent,
                                  ),
                                ),
                              ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _BranchCard extends StatefulWidget {
  const _BranchCard({
    super.key,
    required this.title,
    required this.titleColor,
    required this.titleBackground,
    required this.badge,
    required this.badgeColor,
    required this.slices,
    required this.centerValue,
    required this.isDark,
    this.isLoading = false,
  });

  final String title;
  final Color titleColor;
  final Color titleBackground;
  final IconData badge;
  final Color badgeColor;
  final List<_Slice> slices;
  final String centerValue;
  final bool isDark;
  final bool isLoading;

  @override
  State<_BranchCard> createState() => _BranchCardState();
}

class _BranchCardState extends State<_BranchCard> {
  int? _selectedIndex;

  @override
  void didUpdateWidget(covariant _BranchCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_selectedIndex != null &&
        (_selectedIndex! >= widget.slices.length || widget.slices.isEmpty)) {
      _selectedIndex = null;
    }
  }

  void _onToggleSegment(int index) {
    setState(() {
      if (_selectedIndex == index) {
        _selectedIndex = null;
      } else {
        _selectedIndex = index;
      }
    });
  }

  void _onDeselect() {
    if (_selectedIndex != null) {
      setState(() {
        _selectedIndex = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final titleFontSize = _MiddleRowMetrics.branchCardTitleFont(screenW);
    final cardColor = widget.isDark ? const Color(0xFF0A3348) : Colors.white;
    final borderColor =
        widget.isDark ? Colors.white10 : const Color(0xFFE6EDF5);

    return TapRegion(
      groupId: widget.title,
      onTapOutside: (_) => _onDeselect(),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: _onDeselect,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: borderColor),
            boxShadow: [
              BoxShadow(
                color: Colors.black
                    .withValues(alpha: widget.isDark ? 0.18 : 0.045),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: widget.titleBackground,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(17),
                  ),
                ),
                child: Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                  child: Directionality(
                    textDirection: TextDirection.rtl,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Icon(widget.badge,
                            color: widget.badgeColor,
                            size: (titleFontSize * 1.15).clamp(16.0, 20.0)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            widget.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.start,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: titleFontSize,
                              fontWeight: FontWeight.w800,
                              color: widget.titleColor,
                              height: 1.2,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        flex: 3,
                        child: _BranchLegendList(
                          slices: widget.slices,
                          isDark: widget.isDark,
                          isLoading: widget.isLoading,
                          selectedIndex: _selectedIndex,
                          onSelectIndex: _onToggleSegment,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: _BranchDonutChart(
                          slices: widget.slices,
                          centerValue: widget.centerValue,
                          accentColor: widget.badgeColor,
                          isDark: widget.isDark,
                          selectedIndex: _selectedIndex,
                          onSelectSegment: _onToggleSegment,
                          onDeselect: _onDeselect,
                          isLoading: widget.isLoading,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BranchLegendList extends StatelessWidget {
  const _BranchLegendList({
    required this.slices,
    required this.isDark,
    this.isLoading = false,
    this.selectedIndex,
    this.onSelectIndex,
  });

  final List<_Slice> slices;
  final bool isDark;
  final bool isLoading;
  final int? selectedIndex;
  final ValueChanged<int>? onSelectIndex;

  static const _placeholderCount = 6;

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final labelSize = _MiddleRowMetrics.branchLegendLabelFont(screenW);

    final gap = (labelSize * 0.35).clamp(3.5, 5.0);
    final showPlaceholders = isLoading;
    final itemCount = showPlaceholders ? _placeholderCount : slices.length;

    return ListView.separated(
      padding: EdgeInsets.symmetric(vertical: labelSize * 0.1),
      primary: false,
      physics: const ClampingScrollPhysics(),
      itemCount: itemCount,
      separatorBuilder: (_, __) => SizedBox(height: gap),
      itemBuilder: (context, index) {
        if (showPlaceholders) {
          return _BranchLegendRow(
            isDark: isDark,
            labelSize: labelSize,
            shimmerSeed: index,
          );
        }
        final slice = slices[index];
        final isSelected = selectedIndex == index;
        return _BranchLegendRow(
          slice: slice,
          isDark: isDark,
          labelSize: labelSize,
          shimmerSeed: index,
          isSelected: isSelected,
          onTap: onSelectIndex != null ? () => onSelectIndex!(index) : null,
        );
      },
    );
  }
}

class _BranchLegendRow extends StatelessWidget {
  const _BranchLegendRow({
    this.slice,
    required this.isDark,
    required this.labelSize,
    this.shimmerSeed = 0,
    this.isSelected = false,
    this.onTap,
  });

  final _Slice? slice;
  final bool isDark;
  final double labelSize;
  final int shimmerSeed;
  final bool isSelected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final barHeight = (labelSize * 1.3).clamp(15.0, 18.0);
    final valueSize = (labelSize * 1.05).clamp(11.5, 14.0);
    final accent = slice?.color ??
        _branchChartColors[shimmerSeed % _branchChartColors.length];
    final isPlaceholder = slice == null;

    final bgColor = isPlaceholder
        ? (isDark
            ? Colors.white.withValues(alpha: 0.04)
            : const Color(0xFFF8FAFC))
        : isSelected
            ? accent.withValues(alpha: isDark ? 0.22 : 0.14)
            : (isDark
                ? Colors.white.withValues(alpha: 0.04)
                : const Color(0xFFF8FAFC));

    final borderColor = isPlaceholder
        ? (isDark ? Colors.white10 : const Color(0xFFE8EEF4))
        : isSelected
            ? accent
            : (isDark ? Colors.white10 : const Color(0xFFE8EEF4));

    return MouseRegion(
      cursor:
          isPlaceholder ? SystemMouseCursors.basic : SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: isPlaceholder ? null : onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: borderColor,
              width: isSelected ? 1.6 : 1.0,
            ),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: labelSize * 0.55,
              vertical: labelSize * 0.38,
            ),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: Row(
                children: [
                  Container(
                    width: isSelected ? 6 : 4,
                    height: barHeight,
                    decoration: BoxDecoration(
                      color: isPlaceholder
                          ? _StatsShimmerPalette.base(isDark)
                          : accent,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  SizedBox(width: labelSize * 0.5),
                  Expanded(
                    child: isPlaceholder
                        ? _StatsShimmerLine(
                            isDark: isDark,
                            width: labelSize * (5.2 + shimmerSeed * 0.35),
                            height: labelSize * 1.05,
                          )
                        : Text(
                            slice!.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.start,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: labelSize,
                              fontWeight: isSelected
                                  ? FontWeight.w800
                                  : FontWeight.w700,
                              height: 1.2,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF1E293B),
                            ),
                          ),
                  ),
                  SizedBox(width: labelSize * 0.35),
                  Container(
                    padding: EdgeInsets.symmetric(
                      horizontal: labelSize * 0.45,
                      vertical: labelSize * 0.2,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: isDark ? 0.22 : 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: isPlaceholder
                        ? _StatsShimmerLine(
                            isDark: isDark,
                            width: valueSize * 1.8,
                            height: valueSize * 0.95,
                            radius: 6,
                          )
                        : Text(
                            '${slice!.value}',
                            textDirection: TextDirection.ltr,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: valueSize,
                              fontWeight: FontWeight.w800,
                              color: accent,
                            ),
                          ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BranchDonutChart extends StatelessWidget {
  const _BranchDonutChart({
    required this.slices,
    required this.centerValue,
    required this.accentColor,
    required this.isDark,
    this.selectedIndex,
    this.onSelectSegment,
    this.onDeselect,
    this.isLoading = false,
  });

  final List<_Slice> slices;
  final String centerValue;
  final Color accentColor;
  final bool isDark;
  final int? selectedIndex;
  final ValueChanged<int>? onSelectSegment;
  final VoidCallback? onDeselect;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = math.min(constraints.maxWidth, constraints.maxHeight);
        final centerSize = (side * 0.165).clamp(16.0, 24.0);

        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: onDeselect,
          child: Center(
            child: SizedBox(
              width: side,
              height: side,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isDark
                      ? const Color(0xFF0C2836)
                      : const Color(0xFFF8FAFC),
                  border: Border.all(
                    color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color:
                          accentColor.withValues(alpha: isDark ? 0.12 : 0.08),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Padding(
                  padding: EdgeInsets.all(side * 0.06),
                  child: _InteractiveSegmentedDonut(
                    slices: slices,
                    center: centerValue,
                    caption: 'تكليف',
                    isDark: isDark,
                    centerFontSize: centerSize,
                    selectedIndex: selectedIndex,
                    onSelectSegment: onSelectSegment,
                    onDeselect: onDeselect,
                    isLoading: isLoading,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _InteractiveSegmentedDonut extends StatefulWidget {
  const _InteractiveSegmentedDonut({
    required this.slices,
    required this.center,
    required this.caption,
    required this.isDark,
    required this.centerFontSize,
    this.selectedIndex,
    this.onSelectSegment,
    this.onDeselect,
    this.isLoading = false,
  });

  final List<_Slice> slices;
  final String center;
  final String caption;
  final bool isDark;
  final double centerFontSize;
  final int? selectedIndex;
  final ValueChanged<int>? onSelectSegment;
  final VoidCallback? onDeselect;
  final bool isLoading;

  @override
  State<_InteractiveSegmentedDonut> createState() =>
      _InteractiveSegmentedDonutState();
}

class _InteractiveSegmentedDonutState extends State<_InteractiveSegmentedDonut>
    with TickerProviderStateMixin {
  static const _revealDuration = Duration(milliseconds: 1600);
  static const _hoverPopDuration = Duration(milliseconds: 180);

  late final AnimationController _revealController;
  late final Animation<double> _revealCurve;
  late final AnimationController _hoverPopController;
  late final Animation<double> _hoverPopCurve;
  int? _hoveredSegmentIndex;

  @override
  void initState() {
    super.initState();
    _revealController =
        AnimationController(vsync: this, duration: _revealDuration);
    _revealCurve = CurvedAnimation(
      parent: _revealController,
      curve: Curves.easeOutCubic,
    );
    _revealController.forward();
    _hoverPopController =
        AnimationController(vsync: this, duration: _hoverPopDuration);
    _hoverPopCurve = CurvedAnimation(
      parent: _hoverPopController,
      curve: Curves.easeOutCubic,
    );
    if (widget.selectedIndex != null) {
      _hoverPopController.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant _InteractiveSegmentedDonut oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_slicesEqual(oldWidget.slices, widget.slices)) {
      _revealController
        ..reset()
        ..forward();
    }
    if (widget.selectedIndex != oldWidget.selectedIndex) {
      if (widget.selectedIndex != null) {
        if (_hoveredSegmentIndex == null) {
          _hoverPopController.forward(from: 0);
        }
      } else if (_hoveredSegmentIndex == null) {
        _hoverPopController.reverse();
      }
    }
  }

  bool _slicesEqual(List<_Slice> a, List<_Slice> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].label != b[i].label ||
          a[i].value != b[i].value ||
          a[i].color != b[i].color) {
        return false;
      }
    }
    return true;
  }

  @override
  void dispose() {
    _revealController.dispose();
    _hoverPopController.dispose();
    super.dispose();
  }

  void _setHoveredIndex(int? index) {
    if (index == _hoveredSegmentIndex) return;
    setState(() => _hoveredSegmentIndex = index);
    final hasActive = index != null || widget.selectedIndex != null;
    if (hasActive) {
      if (_hoverPopController.value < 1.0) {
        _hoverPopController.forward(from: _hoverPopController.value);
      }
    } else {
      _hoverPopController.reverse();
    }
  }

  void _updateHover(Offset localPosition, Size size) {
    final values = widget.slices.map((s) => s.value.toDouble()).toList();
    final index = _DonutSegmentGeometry.hitTestIndex(
      localPosition,
      size,
      values,
      segmentedStyle: true,
    );
    _setHoveredIndex(index);
  }

  void _handleTap(Offset localPosition, Size size) {
    final values = widget.slices.map((s) => s.value.toDouble()).toList();
    final index = _DonutSegmentGeometry.hitTestIndex(
      localPosition,
      size,
      values,
      segmentedStyle: true,
    );
    if (index != null && widget.onSelectSegment != null) {
      widget.onSelectSegment!(index);
    } else if (index == null && widget.onDeselect != null) {
      widget.onDeselect!();
    }
  }

  static String _splitLabelLines(String label) {
    final trimmed = label.trim();
    if (!trimmed.contains(' ')) return trimmed;
    if (trimmed.contains('\n')) return trimmed;

    final words = trimmed.split(RegExp(r'\s+'));
    if (words.length == 2) {
      if (trimmed.length >= 8) {
        return '${words[0]}\n${words[1]}';
      }
      return trimmed;
    }
    if (words.length >= 3) {
      var bestIndex = 1;
      var minDiff = 999;
      for (var i = 1; i < words.length; i++) {
        final line1 = words.sublist(0, i).join(' ');
        final line2 = words.sublist(i).join(' ');
        final diff = (line1.length - line2.length).abs();
        if (diff < minDiff) {
          minDiff = diff;
          bestIndex = i;
        }
      }
      return '${words.sublist(0, bestIndex).join(' ')}\n${words.sublist(bestIndex).join(' ')}';
    }
    return trimmed;
  }

  @override
  Widget build(BuildContext context) {
    final values = widget.slices.map((s) => s.value.toDouble()).toList();
    final colors = widget.slices.map((s) => s.color).toList();
    final activeIndex = _hoveredSegmentIndex ?? widget.selectedIndex;
    final hoverSlice = activeIndex != null &&
            activeIndex >= 0 &&
            activeIndex < widget.slices.length
        ? widget.slices[activeIndex]
        : null;

    final centerSize = widget.centerFontSize;
    final branchRawLabel = hoverSlice?.label;
    final isLongLabel = branchRawLabel != null && branchRawLabel.length >= 10;
    final captionSize = isLongLabel
        ? (centerSize * 0.40).clamp(9.5, 12.0)
        : (centerSize * 0.45).clamp(10.0, 13.5);

    final total = values.fold<double>(0, (sum, value) => sum + value);
    final parsedCenter = double.tryParse(widget.center) ?? total;
    final totalDenominator =
        total > 0 ? total : (parsedCenter > 0 ? parsedCenter : 1.0);

    final String centerDisplayValue;
    if (hoverSlice != null) {
      if (totalDenominator > 0) {
        final pct = ((hoverSlice.value / totalDenominator) * 100).round();
        centerDisplayValue = '$pct%';
      } else {
        centerDisplayValue = '0%';
      }
    } else {
      centerDisplayValue = widget.center;
    }

    final centerLabel = AnimatedSwitcher(
      duration: const Duration(milliseconds: 160),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      child: Column(
        key: ValueKey<String>(
          hoverSlice != null
              ? 'h-${hoverSlice.label}-$centerDisplayValue'
              : 'd-${widget.center}',
        ),
        mainAxisSize: MainAxisSize.min,
        children: [
          widget.isLoading
              ? _StatsShimmerLine(
                  isDark: widget.isDark,
                  width: (centerSize * 1.8).clamp(36.0, 60.0),
                  height: centerSize * 0.85,
                  radius: 6,
                )
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    centerDisplayValue,
                    textDirection: TextDirection.ltr,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: centerSize,
                      fontWeight: FontWeight.w800,
                      height: 1,
                      color: hoverSlice != null
                          ? hoverSlice.color
                          : widget.isDark
                              ? Colors.white
                              : const Color(0xFF0F2744),
                    ),
                  ),
                ),
          SizedBox(height: centerSize * 0.08),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              hoverSlice != null
                  ? _splitLabelLines(hoverSlice.label)
                  : widget.caption,
              maxLines: 2,
              softWrap: true,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: captionSize,
                fontWeight: FontWeight.w700,
                height: 1.15,
                letterSpacing: 0.1,
                color: widget.isDark ? Colors.white60 : const Color(0xFF64748B),
              ),
            ),
          ),
        ],
      ),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxHeight = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : constraints.maxWidth;
        final side = math.min(constraints.maxWidth, maxHeight);
        final holeDiameter = math.max(
          50.0,
          side - (_DonutSegmentGeometry.branchSegmentStroke * 2.3),
        );

        return MouseRegion(
          onExit: (_) => _setHoveredIndex(null),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) =>
                _handleTap(details.localPosition, Size(side, side)),
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerHover: (event) =>
                  _updateHover(event.localPosition, Size(side, side)),
              onPointerMove: (event) =>
                  _updateHover(event.localPosition, Size(side, side)),
              child: SizedBox(
                width: side,
                height: side,
                child: AnimatedBuilder(
                  animation: Listenable.merge([_revealCurve, _hoverPopCurve]),
                  builder: (context, child) {
                    return CustomPaint(
                      painter: _DonutPainter(
                        values: values,
                        colors: colors,
                        progress: false,
                        segmentedStyle: true,
                        segmentRevealProgress: _revealCurve.value,
                        highlightedSegmentIndex: activeIndex,
                        highlightEmphasis: _hoverPopCurve.value,
                        trackColor: widget.isDark
                            ? const Color(0xFF1E3A4A)
                            : const Color(0xFFE5E7EB),
                      ),
                      child: child,
                    );
                  },
                  child: Center(
                    child: SizedBox(
                      width: holeDiameter,
                      child: centerLabel,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DonutSegmentGeometry {
  static const double branchSegmentStroke = 18.0;
  static const double branchSegmentGap = 0.034;

  static int? hitTestIndex(
    Offset local,
    Size size,
    List<double> values, {
    required bool segmentedStyle,
  }) {
    final stroke = segmentedStyle ? branchSegmentStroke : 18.0;
    final center = Offset(size.width / 2, size.height / 2);
    final dx = local.dx - center.dx;
    final dy = local.dy - center.dy;
    final distance = math.sqrt(dx * dx + dy * dy);
    final outerRadius = (math.min(size.width, size.height) - stroke) / 2;
    final innerRadius = outerRadius - stroke;

    if (distance < innerRadius * 0.9 ||
        distance > outerRadius + stroke * 0.25) {
      return null;
    }

    final angle = math.atan2(dy, dx);
    for (final arc in _segmentArcs(values, segmentedStyle: segmentedStyle)) {
      if (_angleInSweep(angle, arc.start, arc.sweep)) {
        return arc.index;
      }
    }
    return null;
  }

  static List<_SegmentArc> _segmentArcs(
    List<double> values, {
    required bool segmentedStyle,
  }) {
    final total = values.fold<double>(0, (sum, value) => sum + value);
    if (total <= 0) return const [];

    final gap = segmentedStyle ? branchSegmentGap : 0.045;
    final positive = values.where((value) => value > 0).length;
    final usable = (math.pi * 2) - gap * positive;
    var start = -math.pi / 2;

    final arcs = <_SegmentArc>[];
    for (var i = 0; i < values.length; i++) {
      if (values[i] <= 0) continue;
      final sweep = usable * (values[i] / total);
      arcs.add(_SegmentArc(index: i, start: start, sweep: sweep));
      start += sweep + gap;
    }
    return arcs;
  }

  static bool _angleInSweep(double angle, double start, double sweep) {
    final twoPi = math.pi * 2;
    var normalized = angle % twoPi;
    if (normalized < 0) normalized += twoPi;

    var startNorm = start % twoPi;
    if (startNorm < 0) startNorm += twoPi;
    final endNorm = (startNorm + sweep) % twoPi;

    if (startNorm <= endNorm) {
      return normalized >= startNorm && normalized <= endNorm;
    }
    return normalized >= startNorm || normalized <= endNorm;
  }
}

class _SegmentArc {
  const _SegmentArc({
    required this.index,
    required this.start,
    required this.sweep,
  });

  final int index;
  final double start;
  final double sweep;
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({
    required this.color,
    required this.label,
    required this.value,
    required this.isDark,
    this.valueColor,
    this.inlineValue = false,
    this.icon,
    this.isLoading = false,
  });

  final Color color;
  final String label;
  final String value;
  final bool isDark;
  final Color? valueColor;
  final bool inlineValue;
  final IconData? icon;
  final bool isLoading;

  Widget _leadingIndicator(double labelSize) {
    if (icon != null) {
      final iconSize = labelSize * 1.15;
      return Icon(icon, color: color, size: iconSize);
    }
    final dotSize = labelSize * 0.65;
    return Container(
      width: dotSize,
      height: dotSize,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final labelSize = _MiddleRowMetrics.legendLabelFont(screenW);
    final valueSize = _MiddleRowMetrics.legendValueFont(screenW);
    final resolvedValueColor =
        valueColor ?? (isDark ? Colors.white : const Color(0xFF0F2744));

    if (inlineValue) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _leadingIndicator(labelSize),
          SizedBox(width: labelSize * 0.55),
          Expanded(
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: labelSize,
                        fontWeight: FontWeight.w600,
                        height: 1.2,
                        color:
                            isDark ? Colors.white70 : const Color(0xFF334155),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  isLoading
                      ? _StatsShimmerLine(
                          isDark: isDark,
                          width: (valueSize * 1.8).clamp(32.0, 56.0),
                          height: valueSize * 0.9,
                          radius: 4,
                        )
                      : Text(
                          value,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: valueSize,
                            fontWeight: FontWeight.w800,
                            color: resolvedValueColor,
                          ),
                        ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return Row(
      children: [
        _leadingIndicator(labelSize),
        SizedBox(width: labelSize * 0.55),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: labelSize,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white70 : const Color(0xFF334155),
            ),
          ),
        ),
        SizedBox(width: labelSize * 0.55),
        isLoading
            ? _StatsShimmerLine(
                isDark: isDark,
                width: (valueSize * 1.8).clamp(32.0, 56.0),
                height: valueSize * 0.9,
                radius: 4,
              )
            : Text(
                value,
                textDirection: TextDirection.ltr,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: valueSize,
                  fontWeight: FontWeight.w800,
                  color: resolvedValueColor,
                ),
              ),
      ],
    );
  }
}

/// دائرة الأداء اليومي — تملأ وتعرض النسبة بتدرج عند تغيّر البيانات.
class _DailyPerformanceDonut extends StatefulWidget {
  const _DailyPerformanceDonut({
    required this.percent,
    required this.worked,
    required this.total,
    required this.centerFontSize,
    required this.isDark,
    this.isLoading = false,
  });

  final double percent;
  final int worked;
  final int total;
  final double centerFontSize;
  final bool isDark;
  final bool isLoading;

  /// نسبة مئوية للعرض — عدد صحيح فقط (قص للأسفل، بدون تقريب).
  static String formatPercentLabel(double percent) {
    if (percent <= 0) return '0%';
    return '${percent.floor().clamp(0, 100)}%';
  }

  @override
  State<_DailyPerformanceDonut> createState() => _DailyPerformanceDonutState();
}

class _DailyPerformanceDonutState extends State<_DailyPerformanceDonut>
    with SingleTickerProviderStateMixin {
  static const _duration = Duration(milliseconds: 4500);

  late final AnimationController _controller;
  late Animation<double> _curve;
  double _from = 0;
  double _to = 0;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _duration);
    _curve = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOutExpo,
    );
    _to = widget.percent;
    _controller.forward();
  }

  @override
  void didUpdateWidget(covariant _DailyPerformanceDonut oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.percent == widget.percent &&
        oldWidget.worked == widget.worked &&
        oldWidget.total == widget.total &&
        oldWidget.isLoading == widget.isLoading) {
      return;
    }
    _from = _lerp(_from, _to, _curve.value);
    _to = widget.percent;
    _controller
      ..reset()
      ..forward();
  }

  double _lerp(double a, double b, double t) => a + (b - a) * t;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _curve,
      builder: (context, child) {
        final t = _curve.value;
        final animatedPercent = _lerp(_from, _to, t).clamp(0.0, 100.0);
        final progressFactor = _to <= 0 ? 0.0 : animatedPercent / _to;

        return _Donut(
          slices: [
            _Slice('', widget.worked, const Color(0xFF22C55E)),
            _Slice('', widget.total - widget.worked, const Color(0xFFE5E7EB)),
          ],
          center: _DailyPerformanceDonut.formatPercentLabel(animatedPercent),
          centerFontSize: widget.centerFontSize,
          isDark: widget.isDark,
          progress: true,
          progressAnimation: progressFactor.clamp(0.0, 1.0),
          isLoading: widget.isLoading,
        );
      },
    );
  }
}

class _Donut extends StatelessWidget {
  const _Donut({
    required this.slices,
    required this.center,
    required this.isDark,
    this.caption,
    this.progress = false,
    this.centerFontSize,
    this.progressAnimation = 1.0,
    this.segmentedStyle = false,
    this.isLoading = false,
  });

  final List<_Slice> slices;
  final String center;
  final String? caption;
  final bool isDark;
  final bool progress;
  final double? centerFontSize;
  final double progressAnimation;
  final bool segmentedStyle;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final screenW = MediaQuery.sizeOf(context).width;
    final centerSize = centerFontSize ??
        (progress
            ? _MiddleRowMetrics.donutCenterFont(screenW)
            : (screenW * 0.02).clamp(22.0, 28.0));
    final captionSize = centerSize * 0.45;

    final label = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (isLoading)
          _StatsShimmerLine(
            isDark: isDark,
            width: (centerSize * 1.8).clamp(36.0, 64.0),
            height: centerSize * 0.85,
            radius: 6,
          )
        else
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              center,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: centerSize,
                fontWeight: FontWeight.w800,
                height: 1,
                color: isDark ? Colors.white : const Color(0xFF0F2744),
              ),
            ),
          ),
        if (caption != null) ...[
          SizedBox(height: centerSize * 0.1),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              caption!,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: captionSize,
                fontWeight: segmentedStyle ? FontWeight.w700 : FontWeight.w400,
                letterSpacing: segmentedStyle ? 0.2 : 0,
                color: isDark ? Colors.white60 : const Color(0xFF64748B),
              ),
            ),
          ),
        ],
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxHeight = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : constraints.maxWidth;
        final side = math.min(constraints.maxWidth, maxHeight);
        return Center(
          child: SizedBox(
            width: side,
            height: side,
            child: CustomPaint(
              painter: _DonutPainter(
                values: slices.map((slice) => slice.value.toDouble()).toList(),
                colors: slices.map((slice) => slice.color).toList(),
                progress: progress,
                progressAnimation: progressAnimation,
                segmentedStyle: segmentedStyle,
                trackColor:
                    isDark ? const Color(0xFF1E3A4A) : const Color(0xFFE5E7EB),
              ),
              child: Center(child: label),
            ),
          ),
        );
      },
    );
  }
}

void _drawDonutSegmentArrowHead(
  Canvas canvas,
  Offset center,
  double radius,
  double angle,
  Color color,
  double strokeWidth,
) {
  final tangent = angle + math.pi / 2;
  final tip = Offset(
    center.dx + radius * math.cos(angle),
    center.dy + radius * math.sin(angle),
  );
  final back = strokeWidth * 0.62;
  final halfWidth = strokeWidth * 0.46;
  final base = Offset(
    tip.dx - back * math.cos(tangent),
    tip.dy - back * math.sin(tangent),
  );
  final left = Offset(
    base.dx + halfWidth * math.cos(tangent + math.pi / 2),
    base.dy + halfWidth * math.sin(tangent + math.pi / 2),
  );
  final right = Offset(
    base.dx + halfWidth * math.cos(tangent - math.pi / 2),
    base.dy + halfWidth * math.sin(tangent - math.pi / 2),
  );

  final path = Path()
    ..moveTo(tip.dx, tip.dy)
    ..lineTo(left.dx, left.dy)
    ..lineTo(right.dx, right.dy)
    ..close();
  canvas.drawPath(
    path,
    Paint()
      ..color = color
      ..style = PaintingStyle.fill,
  );
}

class _DonutSegmentDraw {
  const _DonutSegmentDraw({
    required this.index,
    required this.start,
    required this.sweep,
    required this.color,
  });

  final int index;
  final double start;
  final double sweep;
  final Color color;
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({
    required this.values,
    required this.colors,
    required this.progress,
    required this.trackColor,
    this.progressAnimation = 1.0,
    this.segmentedStyle = false,
    this.highlightedSegmentIndex,
    this.highlightEmphasis = 0.0,
    this.segmentRevealProgress = 1.0,
  });

  final List<double> values;
  final List<Color> colors;
  final bool progress;
  final Color trackColor;
  final double progressAnimation;
  final bool segmentedStyle;
  final int? highlightedSegmentIndex;
  final double highlightEmphasis;
  final double segmentRevealProgress;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = progress
        ? (size.shortestSide * 0.12).clamp(10.0, 13.0)
        : segmentedStyle
            ? _DonutSegmentGeometry.branchSegmentStroke
            : 18.0;
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = progress
          ? StrokeCap.round
          : segmentedStyle
              ? StrokeCap.butt
              : StrokeCap.butt;

    final total = values.fold<double>(0, (sum, value) => sum + value);
    if (progress) {
      paint.color = trackColor;
      canvas.drawArc(rect, 0, math.pi * 2, false, paint);
      if (total <= 0 || values.isEmpty) return;
      paint.color = colors.first;
      final sweep = (math.pi * 2) *
          (values.first / total) *
          progressAnimation.clamp(0.0, 1.0);
      canvas.drawArc(
          rect, -math.pi / 2, sweep.clamp(0, math.pi * 2), false, paint);
      return;
    }

    if (total <= 0) {
      paint.color = trackColor;
      canvas.drawArc(rect, 0, math.pi * 2, false, paint);
      return;
    }

    paint.color = trackColor.withValues(alpha: segmentedStyle ? 0.55 : 1.0);
    canvas.drawArc(rect, 0, math.pi * 2, false, paint);

    final gap = segmentedStyle ? _DonutSegmentGeometry.branchSegmentGap : 0.045;
    final positive = values.where((value) => value > 0).length;
    final usable = (math.pi * 2) - gap * positive;
    final reveal = segmentRevealProgress.clamp(0.0, 1.0);
    final fullCircle = math.pi * 2;
    var revealBudget = fullCircle * reveal;
    var start = -math.pi / 2;
    final segments = <_DonutSegmentDraw>[];

    for (var i = 0; i < values.length; i++) {
      if (values[i] <= 0) continue;
      final fullSweep = usable * (values[i] / total);
      if (revealBudget <= 0) break;

      final sweep = math.min(fullSweep, revealBudget);
      if (sweep <= 0) break;

      segments.add(
        _DonutSegmentDraw(
          index: i,
          start: start,
          sweep: sweep,
          color: colors[i],
        ),
      );

      revealBudget -= sweep;
      start += fullSweep + gap;
      if (sweep >= fullSweep - 0.0001) {
        revealBudget -= gap;
      }
    }

    final emphasis = highlightEmphasis.clamp(0.0, 1.0);
    final highlighted = highlightedSegmentIndex;

    void drawSegment(
      _DonutSegmentDraw segment, {
      required bool isHighlightPass,
    }) {
      final sweepScale = (segment.sweep / 0.32).clamp(0.4, 1.0);
      final grow =
          isHighlightPass ? stroke * 0.22 * emphasis * sweepScale : 0.0;
      final segmentStroke = stroke + grow;
      final inset = stroke / 2 - grow / 2;
      final segmentRect = Rect.fromLTWH(
        inset,
        inset,
        size.width - inset * 2,
        size.height - inset * 2,
      );
      final ringCenter = segmentRect.center;
      final ringRadius = segmentRect.width / 2;
      final arcLength = segment.sweep * ringRadius;

      final segmentColor = isHighlightPass
          ? Color.lerp(segment.color, Colors.white, 0.14 * emphasis) ??
              segment.color
          : segment.color;

      paint
        ..color = segmentColor
        ..strokeWidth = segmentStroke;
      canvas.drawArc(segmentRect, segment.start, segment.sweep, false, paint);

      final minArcForArrow = segmentStroke * 2.4;
      if (segmentedStyle &&
          !isHighlightPass &&
          arcLength >= minArcForArrow &&
          segment.sweep >= 0.22) {
        final endAngle = segment.start + segment.sweep;
        _drawDonutSegmentArrowHead(
          canvas,
          ringCenter,
          ringRadius,
          endAngle,
          segmentColor,
          segmentStroke,
        );
      }
    }

    for (final segment in segments) {
      if (segment.index == highlighted) continue;
      drawSegment(segment, isHighlightPass: false);
    }
    if (highlighted != null && emphasis > 0) {
      for (final segment in segments) {
        if (segment.index == highlighted) {
          drawSegment(segment, isHighlightPass: true);
          break;
        }
      }
    }
    paint.strokeWidth = stroke;
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) {
    return oldDelegate.values != values ||
        oldDelegate.colors != colors ||
        oldDelegate.progress != progress ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.progressAnimation != progressAnimation ||
        oldDelegate.segmentedStyle != segmentedStyle ||
        oldDelegate.highlightedSegmentIndex != highlightedSegmentIndex ||
        oldDelegate.highlightEmphasis != highlightEmphasis ||
        oldDelegate.segmentRevealProgress != segmentRevealProgress;
  }
}
