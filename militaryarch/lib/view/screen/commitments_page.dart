import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/api/app_mode.dart';
import 'package:newmsdcarcheive/core/api/i_api_service.dart';
import 'package:newmsdcarcheive/core/api/real_api_mapper.dart';
import 'package:newmsdcarcheive/core/commitments/commitment.dart';
import 'package:newmsdcarcheive/core/commitments/commitments_store.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/core/services/connection_service.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/view/widgets/common/page_heading.dart';

/// شاشة «الالتزامات» — تقويم شهري مع آخر نسخة محفوظة للعمل أوفلاين.
class CommitmentsPage extends StatefulWidget {
  const CommitmentsPage({
    super.key,
    this.embedded = false,
    this.active = true,
    this.refreshNonce = 0,
    this.calendarKey,
    this.filtersKey,
  });

  /// مفاتيح دليل لوحة المعلومات (التقويم، وفلاتر الأسفل).
  final Key? calendarKey;
  final Key? filtersKey;

  /// داخل تاب لوحة المعلومات
  final bool embedded;

  /// التاب نشطة وظاهرة
  final bool active;

  /// يزيد مع كل ضغطة على تاب الالتزامات، حتى لو كانت مفتوحة.
  final int refreshNonce;

  @override
  State<CommitmentsPage> createState() => _CommitmentsPageState();
}

class _CommitmentsPageState extends State<CommitmentsPage> {
  late DateTime _month;
  List<Commitment> _items = const [];
  bool _loading = false;
  int _uiToken = 0;
  late int _roleFilter;

  bool get _tabVisible => !widget.embedded || widget.active;

  static int _kindOrder(CommitmentKind kind) {
    switch (kind) {
      case CommitmentKind.highLevel:
        return 0;
      case CommitmentKind.personal:
        return 1;
      case CommitmentKind.otherBranch:
        return 2;
    }
  }

  static const _weekdays = [
    'السبت',
    'الأحد',
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
  ];

  static const _months = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
    _roleFilter = _viewerLevel ?? 1;
    CommitmentsStore.addListener(_onStored);
    if (_tabVisible) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_tabVisible) return;
        unawaited(_showStored(allowInitialFetch: true));
      });
    }
  }

  @override
  void didUpdateWidget(covariant CommitmentsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final wasVisible = !oldWidget.embedded || oldWidget.active;
    final isVisible = _tabVisible;
    if (wasVisible && !isVisible) {
      _uiToken++;
      return;
    }
    final opened = !wasVisible && isVisible;
    final tappedAgain =
        widget.refreshNonce != oldWidget.refreshNonce && isVisible;
    if (opened || tappedAgain) {
      final token = _uiToken;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || token != _uiToken || !_tabVisible) return;
        unawaited(opened ? _openAndRefresh() : _refresh());
      });
    }
  }

  @override
  void dispose() {
    _uiToken++;
    CommitmentsStore.removeListener(_onStored);
    super.dispose();
  }

  void _onStored(String ownerId) {
    if (ownerId != _ownerId) return;
    final token = _uiToken;
    _scheduleUi(token, () async {
      final cached = await CommitmentsStore.load(ownerId);
      if (!mounted || token != _uiToken || !_tabVisible) return;
      CommitmentsStore.publish(cached);
      setState(() {
        _items = cached;
        _loading = CommitmentsStore.isRefreshing(ownerId);
      });
    });
  }

  bool get _isOnline =>
      Get.isRegistered<ConnectionService>() &&
      Get.find<ConnectionService>().currentMode.value != AppMode.offline;

  String get _ownerId {
    final user = _readUser();
    final nid = RealApiMapper.normalizeNumericId(user?['nid']);
    if (nid.isNotEmpty) return nid;
    final username = user?['username']?.toString().trim() ?? '';
    return username;
  }

  Map<String, dynamic>? _readUser() {
    final prefs = Get.find<MyServices>().sharedPreferences;
    for (final key in ['login_user', 'user_data']) {
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) continue;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return null;
  }

  /// `1` مدير، `2` نائب. غير ذلك لا تظهر فلاتر التصنيف.
  int? get _viewerLevel {
    final user = _readUser();
    final fromUser = RealApiMapper.normalizeNumericId(
      user?['mgr_level'] ?? user?['MGR_LEVEL'],
    );
    final raw = fromUser.isNotEmpty
        ? fromUser
        : RealApiMapper.normalizeNumericId(
            Get.find<MyServices>().sharedPreferences.getString('mgr_level'),
          );
    final level = int.tryParse(raw);
    if (level == 1 || level == 2) return level;
    return null;
  }

  bool get _showRoleFilters => _viewerLevel != null;

  List<Commitment> get _visibleItems {
    if (!_showRoleFilters) return _items;
    if (_roleFilter == 0) return _items;
    return [
      for (final item in _items)
        if (item.roleLevel == _roleFilter ||
            (_roleFilter == 1 && item.roleLevel == null))
          item,
    ];
  }

  Map<String, String>? _requestContext() {
    final user = _readUser();
    if (user == null) return null;
    final branchNo = RealApiMapper.normalizeNumericId(
      user['branch_code'] ?? user['BRANCH_CODE'] ?? user['branch_no'],
    );
    var calcTnz = RealApiMapper.normalizeNumericId(
      user['calc_tnz_unit_code'] ?? user['CALC_TNZ_UNIT_CODE'],
    );
    if (calcTnz.isEmpty) {
      calcTnz = RealApiMapper.normalizeNumericId(
        user['hia_unit_code'] ?? user['HIA_UNIT_CODE'],
      );
    }
    if (branchNo.isEmpty || calcTnz.isEmpty) return null;
    return {
      'branch_no': branchNo,
      'CALC_TNZ_UNIT_CODE': calcTnz,
    };
  }

  void _scheduleUi(int token, Future<void> Function() apply) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || token != _uiToken || !_tabVisible) return;
      unawaited(apply());
    });
  }

  /// يعرض النسخة المحفوظة. الطلب التلقائي يحصل فقط لو مفيش نسخة محفوظة.
  Future<void> _showStored({required bool allowInitialFetch}) async {
    final token = _uiToken;
    final ownerId = _ownerId;
    final cached = await CommitmentsStore.load(ownerId);
    final saved = await CommitmentsStore.hasSaved(ownerId);
    if (!mounted || token != _uiToken || !_tabVisible) return;
    CommitmentsStore.publish(cached);
    setState(() {
      _items = cached;
      _loading = CommitmentsStore.isRefreshing(ownerId);
    });
    if (allowInitialFetch &&
        !saved &&
        !CommitmentsStore.isRefreshing(ownerId)) {
      unawaited(_refresh());
    }
  }

  /// يعرض المحفوظ أولاً ثم يجلب آخر الالتزامات.
  Future<void> _openAndRefresh() async {
    await _showStored(allowInitialFetch: false);
    if (!mounted || !_tabVisible) return;
    await _refresh();
  }

  void _onRefreshPressed() {
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    final ownerId = _ownerId;
    if (ownerId.isEmpty || CommitmentsStore.isRefreshing(ownerId)) return;
    final token = _uiToken;
    if (!mounted || !_tabVisible) return;

    if (!_isOnline) return;

    setState(() => _loading = true);
    final outcome = await CommitmentsStore.track(
      ownerId,
      () => _fetchAndSave(ownerId),
    );
    _scheduleUi(token, () async {
      if (!mounted || token != _uiToken || !_tabVisible) return;
      final cached = outcome.items ?? await CommitmentsStore.load(ownerId);
      if (!mounted || token != _uiToken || !_tabVisible) return;
      if (outcome.saved) CommitmentsStore.publish(cached);
      setState(() {
        if (outcome.saved) _items = cached;
        _loading = CommitmentsStore.isRefreshing(ownerId);
      });
      if (!outcome.saved) {
        showStatusSnackbar(
          'تعذّر التحديث',
          _refreshError(outcome.error),
          isSuccess: false,
        );
      }
    });
  }

  /// لا يلمس الشاشة. الحفظ يتم هنا حتى لو التاب اتقفلت أثناء الانتظار.
  Future<CommitmentsRefreshOutcome> _fetchAndSave(String ownerId) async {
    final online = _isOnline;
    final ctx = _requestContext();
    if (!online) {
      return const CommitmentsRefreshOutcome(saved: false, error: 'offline');
    }
    if (ctx == null) {
      return const CommitmentsRefreshOutcome(saved: false, error: 'context');
    }
    if (!Get.isRegistered<IApiService>()) {
      return const CommitmentsRefreshOutcome(saved: false, error: 'api');
    }
    final result = await Get.find<IApiService>().getCalendarCommitments(
      branchNo: ctx['branch_no']!,
      calcTnzUnitCode: ctx['CALC_TNZ_UNIT_CODE']!,
    );
    if (!result.isSuccess || result.data == null) {
      return CommitmentsRefreshOutcome(
        saved: false,
        error: result.error ?? 'فشل جلب الالتزامات',
      );
    }
    await CommitmentsStore.save(ownerId, result.data!);
    return CommitmentsRefreshOutcome(saved: true, items: result.data);
  }

  String _refreshError(String? error) {
    switch (error) {
      case 'offline':
        return 'عرض آخر التزامات محفوظة';
      case 'context':
        return 'بيانات الفرع أو الوحدة غير مكتملة';
      case 'api':
        return 'فشل جلب الالتزامات';
      default:
        return error ?? 'فشل جلب الالتزامات';
    }
  }

  List<Commitment> _itemsOn(DateTime day) {
    final items = _visibleItems
        .where(
          (item) =>
              item.day.year == day.year &&
              item.day.month == day.month &&
              item.day.day == day.day,
        )
        .toList();
    items.sort((a, b) {
      final roleA = a.roleLevel ?? 1;
      final roleB = b.roleLevel ?? 1;
      final byRole = roleA.compareTo(roleB);
      if (byRole != 0) return byRole;
      final byKind = _kindOrder(a.kind).compareTo(_kindOrder(b.kind));
      if (byKind != 0) return byKind;
      return (a.start.hour * 60 + a.start.minute)
          .compareTo(b.start.hour * 60 + b.start.minute);
    });
    return items;
  }

  void _openDay(DateTime day, List<Commitment> items) {
    showDialog<void>(
      context: context,
      builder: (context) {
        return _DayCommitmentsDialog(
          day: day,
          items: items,
        );
      },
    );
  }

  void _shiftMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta);
    });
  }

  List<int> get _years {
    final years = <int>{_month.year, DateTime.now().year};
    for (final item in _visibleItems) {
      years.add(item.day.year);
    }
    final list = years.toList()..sort();
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = widget.embedded
        ? Colors.transparent
        : (isDark ? const Color(0xFF0B1F33) : const Color(0xFFF3F6FB));
    final cardBg = widget.embedded
        ? (isDark ? const Color(0xFF103348) : Colors.white)
        : (isDark ? const Color(0xFF123044) : Colors.white);
    final border = isDark
        ? AppColor.secondaryColor.withValues(alpha: 0.32)
        : AppColor.secondaryColor.withValues(alpha: 0.38);
    final calendarBorder = isDark
        ? AppColor.secondaryColor.withValues(alpha: 0.6)
        : AppColor.secondaryColor;
    final titleColor = isDark ? Colors.white : const Color(0xFF0F2744);

    final gridStart = _gridStart(_month);
    final weeks = List.generate(6, (week) {
      return List.generate(7, (col) {
        return gridStart.add(Duration(days: week * 7 + col));
      });
    });

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport =
            constraints.maxHeight.isFinite ? constraints.maxHeight : 800.0;
        final bodyHeight =
            widget.embedded ? viewport : (viewport < 760 ? 760.0 : viewport);
        return RefreshIndicator(
          color: AppColor.primaryColor,
          backgroundColor: isDark ? const Color(0xFF1E3A4A) : Colors.white,
          triggerMode: RefreshIndicatorTriggerMode.anywhere,
          notificationPredicate: (notification) =>
              notification.metrics.axis == Axis.vertical,
          onRefresh: _refresh,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: bodyHeight,
              child: _calendarBody(
                pageBg: pageBg,
                cardBg: cardBg,
                border: border,
                calendarBorder: calendarBorder,
                titleColor: titleColor,
                isDark: isDark,
                weeks: weeks,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _calendarBody({
    required Color pageBg,
    required Color cardBg,
    required Color border,
    required Color calendarBorder,
    required Color titleColor,
    required bool isDark,
    required List<List<DateTime>> weeks,
  }) {
    return ColoredBox(
      color: pageBg,
      child: Padding(
        padding: widget.embedded
            ? const EdgeInsets.fromLTRB(4, 4, 4, 4)
            : const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(
              subtitle: _showRoleFilters
                  ? '${_roleFilterLabel(_roleFilter)} — ${_months[_month.month - 1]} ${_month.year}'
                  : 'عرض جميع التزامات شهر ${_months[_month.month - 1]} ${_month.year}',
              year: _month.year,
              years: _years,
              month: _month.month,
              titleColor: titleColor,
              cardBg: cardBg,
              border: border,
              onPrevious: () => _shiftMonth(-1),
              onNext: () => _shiftMonth(1),
              onPickYear: (year) {
                setState(() => _month = DateTime(year, _month.month));
              },
              onPickMonth: (month) {
                setState(() => _month = DateTime(_month.year, month));
              },
              embedded: widget.embedded,
              loading: _loading,
              onRefresh: _onRefreshPressed,
            ),
            SizedBox(height: widget.embedded ? 8 : 12),
            Expanded(
              child: KeyedSubtree(
                key: widget.calendarKey,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: calendarBorder, width: 1.4),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Column(
                      children: [
                        _WeekdayHeader(
                          labels: _weekdays,
                          isDark: isDark,
                          border: border,
                        ),
                        Expanded(
                          child: Column(
                            children: [
                              for (final week in weeks)
                                Expanded(
                                  child: Row(
                                    textDirection: TextDirection.rtl,
                                    children: [
                                      for (final day in week)
                                        Expanded(
                                          child: _DayCell(
                                            day: day,
                                            inMonth: day.month == _month.month,
                                            items: _itemsOn(day),
                                            isDark: isDark,
                                            border: border,
                                            onTap: () =>
                                                _openDay(day, _itemsOn(day)),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (_showRoleFilters) ...[
              SizedBox(height: widget.embedded ? 8 : 12),
              KeyedSubtree(
                key: widget.filtersKey,
                child: _RoleFilterBar(
                  selected: _roleFilter,
                  isDark: isDark,
                  cardBg: cardBg,
                  border: border,
                  onSelected: (role) {
                    if (role != _roleFilter) {
                      setState(() => _roleFilter = role);
                    }
                    unawaited(_refresh());
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _roleFilterLabel(int role) {
    return switch (role) {
      0 => 'جميع الالتزامات',
      2 => 'التزامات النائب',
      3 => 'التزامات الأفرع',
      _ => 'التزامات المدير',
    };
  }

  /// السبت على اليمين، والأيام تكبر ناحية الشمال.
  static DateTime _gridStart(DateTime month) {
    final first = DateTime(month.year, month.month, 1);
    final daysAfterSaturday = (first.weekday + 1) % 7;
    return first.subtract(Duration(days: daysAfterSaturday));
  }
}

class _Header extends StatelessWidget {
  /// تم إخفاء زر التحديث مؤقتاً ويمكن إرجاعه بتغيير القيمة إلى true.
  static bool showRefreshButton = false;

  const _Header({
    required this.subtitle,
    required this.year,
    required this.years,
    required this.month,
    required this.titleColor,
    required this.cardBg,
    required this.border,
    required this.onPrevious,
    required this.onNext,
    required this.onPickYear,
    required this.onPickMonth,
    required this.onRefresh,
    this.embedded = false,
    this.loading = false,
  });

  final String subtitle;
  final int year;
  final List<int> years;
  final int month;
  final Color titleColor;
  final Color cardBg;
  final Color border;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final ValueChanged<int> onPickYear;
  final ValueChanged<int> onPickMonth;
  final VoidCallback onRefresh;
  final bool embedded;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final switcher = _MonthSwitcher(
      year: year,
      years: years,
      month: month,
      cardBg: cardBg,
      border: border,
      titleColor: titleColor,
      onPrevious: onPrevious,
      onNext: onNext,
      onPickYear: onPickYear,
      onPickMonth: onPickMonth,
    );

    final switcherWithLoading = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (showRefreshButton) ...[
          _RefreshButton(
            loading: loading,
            onPressed: onRefresh,
            color: titleColor,
          ),
          const SizedBox(width: 8),
        ],
        switcher,
      ],
    );

    if (embedded) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 600;
          if (isCompact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  textDirection: TextDirection.rtl,
                  children: [
                    Icon(
                      Icons.calendar_month_rounded,
                      size: 20,
                      color: titleColor.withValues(alpha: 0.8),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        subtitle,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: titleColor,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: switcherWithLoading,
                ),
              ],
            );
          }
          return Directionality(
            textDirection: TextDirection.rtl,
            child: Row(
              children: [
                Icon(
                  Icons.calendar_month_rounded,
                  size: 20,
                  color: titleColor.withValues(alpha: 0.8),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    subtitle,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: titleColor,
                    ),
                  ),
                ),
                switcherWithLoading,
              ],
            ),
          );
        },
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final inline = constraints.maxWidth >= 760;
        final heading = PageHeading(
          icon: Icons.calendar_month_rounded,
          title: 'الالتزامات',
          subtitle: subtitle,
          trailing: inline ? switcherWithLoading : null,
        );
        if (inline) return heading;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            heading,
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: switcherWithLoading,
            ),
          ],
        );
      },
    );
  }
}

class _RoleFilterBar extends StatelessWidget {
  const _RoleFilterBar({
    required this.selected,
    required this.isDark,
    required this.cardBg,
    required this.border,
    required this.onSelected,
  });

  final int selected;
  final bool isDark;
  final Color cardBg;
  final Color border;
  final ValueChanged<int> onSelected;

  static const _options = <({int role, String label, Color color})>[
    (role: 0, label: 'جميع الالتزامات', color: Color(0xFF7C3AED)),
    (role: 1, label: 'التزامات المدير', color: Color(0xFFDC2626)),
    (role: 2, label: 'التزامات النائب', color: Color(0xFF15803D)),
    (role: 3, label: 'التزامات الأفرع', color: Color(0xFF2563EB)),
  ];

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border, width: 1.4),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Row(
            children: [
              for (var index = 0; index < _options.length; index++) ...[
                if (index > 0) const SizedBox(width: 12),
                Expanded(child: _button(_options[index])),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _button(({int role, String label, Color color}) option) {
    final active = option.role == selected;
    final idleBorder =
        isDark ? Colors.white.withValues(alpha: 0.45) : const Color(0xFF64748B);
    final labelColor = active
        ? option.color
        : (isDark ? Colors.white70 : const Color(0xFF475569));

    return Material(
      color: active
          ? option.color.withValues(alpha: isDark ? 0.22 : 0.1)
          : (isDark
              ? Colors.white.withValues(alpha: 0.04)
              : const Color(0xFFF8FAFC)),
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: () => onSelected(option.role),
        borderRadius: BorderRadius.circular(11),
        child: Container(
          height: 42,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: active ? option.color : idleBorder,
              width: active ? 1.6 : 1.4,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: option.color,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  option.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    height: 1,
                    fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                    color: labelColor,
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

class _RefreshButton extends StatelessWidget {
  const _RefreshButton({
    required this.loading,
    required this.onPressed,
    required this.color,
  });

  final bool loading;
  final VoidCallback onPressed;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: loading ? 'جارٍ تحديث الالتزامات...' : 'تحديث الالتزامات',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: loading ? null : onPressed,
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            width: 36,
            height: 36,
            child: loading
                ? const Padding(
                    padding: EdgeInsets.all(8),
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        AppColor.secondaryColor,
                      ),
                    ),
                  )
                : Icon(Icons.refresh_rounded, color: color, size: 22),
          ),
        ),
      ),
    );
  }
}

class _MonthSwitcher extends StatelessWidget {
  const _MonthSwitcher({
    required this.year,
    required this.years,
    required this.month,
    required this.cardBg,
    required this.border,
    required this.titleColor,
    required this.onPrevious,
    required this.onNext,
    required this.onPickYear,
    required this.onPickMonth,
  });

  final int year;
  final List<int> years;
  final int month;
  final Color cardBg;
  final Color border;
  final Color titleColor;
  final VoidCallback onPrevious;
  final VoidCallback onNext;
  final ValueChanged<int> onPickYear;
  final ValueChanged<int> onPickMonth;

  @override
  Widget build(BuildContext context) {
    const menuStyle = TextStyle(
      fontFamily: 'Cairo',
      fontSize: 14,
      fontWeight: FontWeight.w700,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          PopupMenuButton<int>(
            tooltip: 'اختيار السنة',
            onSelected: onPickYear,
            itemBuilder: (context) => [
              for (final value in years)
                PopupMenuItem(
                  value: value,
                  child: Text('$value', style: menuStyle),
                ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.keyboard_arrow_down_rounded,
                      color: titleColor, size: 20),
                  const SizedBox(width: 4),
                  Text('$year', style: menuStyle),
                ],
              ),
            ),
          ),
          Container(width: 1, height: 22, color: border),
          PopupMenuButton<int>(
            tooltip: 'اختيار الشهر',
            onSelected: onPickMonth,
            itemBuilder: (context) => [
              for (var i = 0; i < _CommitmentsPageState._months.length; i++)
                PopupMenuItem(
                  value: i + 1,
                  child:
                      Text(_CommitmentsPageState._months[i], style: menuStyle),
                ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.keyboard_arrow_down_rounded,
                      color: titleColor, size: 20),
                  const SizedBox(width: 4),
                  Text(_CommitmentsPageState._months[month - 1],
                      style: menuStyle),
                ],
              ),
            ),
          ),
          _ArrowButton(
              icon: Icons.chevron_left, onTap: onPrevious, color: titleColor),
          _ArrowButton(
              icon: Icons.chevron_right, onTap: onNext, color: titleColor),
          const SizedBox(width: 4),
        ],
      ),
    );
  }
}

class _ArrowButton extends StatelessWidget {
  const _ArrowButton({
    required this.icon,
    required this.onTap,
    required this.color,
  });

  final IconData icon;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: Icon(icon, size: 20, color: color),
      ),
    );
  }
}

class _WeekdayHeader extends StatelessWidget {
  const _WeekdayHeader({
    required this.labels,
    required this.isDark,
    required this.border,
  });

  final List<String> labels;
  final bool isDark;
  final Color border;

  @override
  Widget build(BuildContext context) {
    final bg = isDark
        ? AppColor.secondaryColor.withValues(alpha: 0.28)
        : AppColor.secondaryColor;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        border: Border(bottom: BorderSide(color: border, width: 1.2)),
      ),
      child: SizedBox(
        height: 44,
        child: Row(
          textDirection: TextDirection.rtl,
          children: [
            for (final label in labels)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.inMonth,
    required this.items,
    required this.isDark,
    required this.border,
    this.onTap,
  });

  final DateTime day;
  final bool inMonth;
  final List<Commitment> items;
  final bool isDark;
  final Color border;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isToday =
        day.year == now.year && day.month == now.month && day.day == now.day;

    final numberColor = !inMonth
        ? (isDark ? Colors.white24 : const Color(0xFFCBD5E1))
        : (isDark ? Colors.white : const Color(0xFF334155));

    final cellBg = isToday
        ? (isDark
            ? AppColor.secondaryColor.withValues(alpha: 0.16)
            : AppColor.secondaryColor.withValues(alpha: 0.08))
        : null;

    final Widget dayNumberWidget;
    if (isToday) {
      dayNumberWidget = Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: AppColor.secondaryColor,
          borderRadius: BorderRadius.circular(10),
          boxShadow: [
            BoxShadow(
              color: AppColor.secondaryColor.withValues(alpha: 0.35),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${day.day}',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 14.5,
                fontWeight: FontWeight.w900,
                color: Colors.white,
                height: 1.1,
              ),
            ),
            const SizedBox(width: 4),
            const Text(
              'اليوم',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                height: 1.1,
              ),
            ),
          ],
        ),
      );
    } else {
      dayNumberWidget = Padding(
        padding: const EdgeInsets.only(right: 2, top: 1),
        child: Text(
          '${day.day}',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 15.5,
            fontWeight: FontWeight.w800,
            height: 1.1,
            color: numberColor,
          ),
        ),
      );
    }

    final cellDecoration = isToday
        ? BoxDecoration(
            color: cellBg,
            border: Border.all(
              color: AppColor.secondaryColor,
              width: 2.0,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColor.secondaryColor.withValues(alpha: 0.22),
                blurRadius: 6,
                spreadRadius: 1,
              ),
            ],
          )
        : BoxDecoration(
            color: cellBg,
            border: Border(
              left: BorderSide(
                color: border,
                width: 1.0,
              ),
              bottom: BorderSide(
                color: border,
                width: 1.0,
              ),
            ),
          );

    return DecoratedBox(
      decoration: cellDecoration,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: dayNumberWidget,
                ),
                const SizedBox(height: 2),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      if (items.isEmpty) return const SizedBox.shrink();

                      final maxFit = ((constraints.maxHeight + 2) / 24).floor();
                      final maxVisible = maxFit.clamp(1, 3);
                      final int takeCount;
                      if (items.length <= maxVisible) {
                        takeCount = items.length;
                      } else {
                        takeCount = (maxVisible - 1).clamp(1, items.length);
                      }
                      final shown = items.take(takeCount).toList();
                      final hidden = items.length - shown.length;

                      return ClipRect(
                        child: SingleChildScrollView(
                          physics: const NeverScrollableScrollPhysics(),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final item in shown) ...[
                                _CommitmentChip(item: item),
                                const SizedBox(height: 2),
                              ],
                              if (hidden > 0)
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.1)
                                          : const Color(0xFFE2E8F0),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      '+$hidden أخرى',
                                      textDirection: TextDirection.rtl,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                        color: isDark
                                            ? Colors.white70
                                            : const Color(0xFF475569),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CommitmentChip extends StatelessWidget {
  const _CommitmentChip({required this.item, this.dense = true});

  final Commitment item;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final style = _kindStyle(item);
    final titleSize = dense ? 10.0 : 14.5;
    final timeSize = dense ? 9.0 : 12.5;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final containerDecoration = dense
        ? BoxDecoration(
            color: isDark
                ? style.foreground.withValues(alpha: 0.18)
                : style.background,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: style.foreground.withValues(alpha: isDark ? 0.45 : 0.25),
              width: 0.8,
            ),
          )
        : BoxDecoration(
            color: isDark
                ? style.foreground.withValues(alpha: 0.12)
                : style.background,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: style.foreground.withValues(alpha: isDark ? 0.35 : 0.22),
              width: 1.2,
            ),
          );

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? 5 : 14,
        vertical: dense ? 2.5 : 12,
      ),
      decoration: containerDecoration,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (dense)
            Row(
              textDirection: TextDirection.rtl,
              children: [
                Icon(style.icon, size: 12, color: style.foreground),
                const SizedBox(width: 3),
                Expanded(
                  child: Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: titleSize,
                      height: 1.15,
                      fontWeight: FontWeight.w700,
                      color: style.foreground,
                    ),
                  ),
                ),
              ],
            )
          else
            ..._detailLines(context, style, titleSize),
          if (_visibleClock case final clock?) ...[
            SizedBox(height: dense ? 1 : 8),
            Row(
              textDirection: TextDirection.rtl,
              children: [
                Icon(
                  Icons.access_time_rounded,
                  size: dense ? 10 : 15,
                  color: dense
                      ? style.foreground
                      : (isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B)),
                ),
                SizedBox(width: dense ? 3 : 6),
                Expanded(
                  child: Text(
                    clock,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: timeSize,
                      fontWeight: dense ? FontWeight.w600 : FontWeight.w700,
                      color: dense
                          ? style.foreground
                          : (isDark
                              ? const Color(0xFFCBD5E1)
                              : const Color(0xFF475569)),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String? get _visibleClock {
    if (!dense && item.hasPresenceDetails) return null;
    return _clockLabel(item);
  }

  List<Widget> _detailLines(
    BuildContext context,
    _KindStyle style,
    double titleSize,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (item.hasPresenceDetails) {
      return _presenceDetailLines(isDark, style, titleSize);
    }
    final lines = item.title
        .split('\n')
        .map((line) => line.trim())
        .where((line) => line.isNotEmpty)
        .toList();

    // Distinct colors for place and officer/responsible:
    final placeColor =
        isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
    final ownerColor =
        isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
    final defaultTitleColor = isDark ? Colors.white : style.foreground;

    return [
      for (var index = 0; index < lines.length; index++) ...[
        if (index > 0) const SizedBox(height: 8),
        Builder(
          builder: (context) {
            final line = lines[index];
            final isPlace = line.startsWith('المكان');
            final isOwner =
                line.startsWith('المسئول') || line.startsWith('المسؤول');

            final Color rowColor;
            final IconData rowIcon;
            if (isPlace) {
              rowColor = placeColor;
              rowIcon = Icons.location_on_rounded;
            } else if (isOwner) {
              rowColor = ownerColor;
              rowIcon = Icons.person_rounded;
            } else {
              rowColor = defaultTitleColor;
              rowIcon = _lineIcon(line);
            }

            final isMainTitle = index == 0 && !isPlace && !isOwner;
            final fontSize = isMainTitle ? (titleSize + 1.5) : titleSize;
            final fontWeight = isMainTitle ? FontWeight.w800 : FontWeight.w700;

            return Row(
              textDirection: TextDirection.rtl,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(rowIcon, size: 18, color: rowColor),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    line,
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: fontSize,
                      height: 1.4,
                      fontWeight: fontWeight,
                      color: rowColor,
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    ];
  }

  List<Widget> _presenceDetailLines(
    bool isDark,
    _KindStyle style,
    double titleSize,
  ) {
    final labelColor = switch (item.roleLevel) {
      1 => const Color(0xFFDC2626),
      2 => const Color(0xFF15803D),
      3 => const Color(0xFF2563EB),
      _ => style.foreground,
    };
    final valueColor =
        isDark ? const Color(0xFFF8FAFC) : const Color(0xFF111827);

    final rows = <({String label, String value, IconData icon, bool title})>[
      (
        label: 'الالتزام',
        value: item.title,
        icon: Icons.event_note_rounded,
        title: true,
      ),
      if (item.location.isNotEmpty)
        (
          label: 'مكان التواجد',
          value: item.location,
          icon: Icons.location_on_rounded,
          title: false,
        ),
      if (item.presenceTime.isNotEmpty)
        (
          label: 'توقيت التواجد',
          value: _formatClockText(item.presenceTime),
          icon: Icons.schedule_rounded,
          title: false,
        ),
      if (item.commitmentTime.isNotEmpty)
        (
          label: 'توقيت البداية',
          value: _formatClockText(item.commitmentTime),
          icon: Icons.access_time_rounded,
          title: false,
        ),
      if (item.dressCode.isNotEmpty)
        (
          label: 'الزي',
          value: item.dressCode,
          icon: Icons.checkroom_rounded,
          title: false,
        ),
    ];

    return [
      for (var index = 0; index < rows.length; index++) ...[
        if (index > 0) const SizedBox(height: 8),
        Row(
          textDirection: TextDirection.rtl,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(rows[index].icon, size: 18, color: labelColor),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${rows[index].label}: ',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize:
                            rows[index].title ? titleSize + 1.5 : titleSize,
                        height: 1.4,
                        fontWeight: rows[index].title
                            ? FontWeight.w800
                            : FontWeight.w700,
                        color: labelColor,
                      ),
                    ),
                    TextSpan(
                      text: rows[index].value,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize:
                            rows[index].title ? titleSize + 1.5 : titleSize,
                        height: 1.4,
                        fontWeight: FontWeight.w700,
                        color: valueColor,
                      ),
                    ),
                  ],
                ),
                textAlign: TextAlign.right,
                textDirection: TextDirection.rtl,
              ),
            ),
          ],
        ),
      ],
    ];
  }

  static String _formatClockText(String raw) {
    final match = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(raw.trim());
    if (match == null) return raw;
    final hour = int.tryParse(match.group(1)!);
    final minute = int.tryParse(match.group(2)!);
    if (hour == null || minute == null || hour > 23 || minute > 59) {
      return raw;
    }
    return _formatTime(TimeOfDay(hour: hour, minute: minute));
  }

  static IconData _lineIcon(String line) {
    if (line.startsWith('المكان')) return Icons.location_on_outlined;
    if (line.startsWith('المسئول') || line.startsWith('المسؤول')) {
      return Icons.person_outline_rounded;
    }
    return Icons.event_note_rounded;
  }

  static String? _clockLabel(Commitment item) {
    final startMidnight = item.start.hour == 0 && item.start.minute == 0;
    final endMidnight = item.end.hour == 0 && item.end.minute == 0;
    if (startMidnight && endMidnight) return null;
    if (item.start.hour == item.end.hour &&
        item.start.minute == item.end.minute) {
      return _formatTime(item.start);
    }
    return '${_formatTime(item.end)} - ${_formatTime(item.start)}';
  }

  static String _formatTime(TimeOfDay time) {
    final isAm = time.hour < 12;
    final hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    final minute = time.minute.toString().padLeft(2, '0');
    return '${isAm ? 'ص' : 'م'} ${hour.toString().padLeft(2, '0')}:$minute';
  }

  static const _managerStyle = _KindStyle(
    background: Color(0xFFFDECEC),
    foreground: Color(0xFFDC2626),
    icon: Icons.event_note_rounded,
  );

  static const _deputyStyle = _KindStyle(
    background: Color(0xFFDCFCE7),
    foreground: Color(0xFF15803D),
    icon: Icons.event_note_rounded,
  );

  static const _branchStyle = _KindStyle(
    background: Color(0xFFEFF6FF),
    foreground: Color(0xFF2563EB),
    icon: Icons.groups_rounded,
  );

  /// المدير أحمر، والنائب أخضر، والأفرع أزرق.
  static _KindStyle _kindStyle(Commitment item) {
    return switch (item.roleLevel) {
      2 => _deputyStyle,
      1 => _managerStyle,
      3 => _branchStyle,
      _ => switch (item.kind) {
          CommitmentKind.personal => _managerStyle,
          CommitmentKind.highLevel => _managerStyle,
          CommitmentKind.otherBranch => const _KindStyle(
              background: Color(0xFFEFF6FF),
              foreground: Color(0xFF2563EB),
              icon: Icons.groups_rounded,
            ),
        },
    };
  }
}

class _KindStyle {
  const _KindStyle({
    required this.background,
    required this.foreground,
    required this.icon,
  });

  final Color background;
  final Color foreground;
  final IconData icon;
}

class _DayCategoryData {
  const _DayCategoryData({
    required this.kind,
    required this.label,
    required this.icon,
    required this.color,
    required this.items,
  });

  final CommitmentKind kind;
  final String label;
  final IconData icon;
  final Color color;
  final List<Commitment> items;
}

class _DayCommitmentsDialog extends StatelessWidget {
  const _DayCommitmentsDialog({
    required this.day,
    required this.items,
  });

  final DateTime day;
  final List<Commitment> items;

  static const _arabicWeekdays = [
    'السبت',
    'الأحد',
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surfaceColor = isDark ? const Color(0xFF102A3C) : Colors.white;
    final titleColor = isDark ? Colors.white : const Color(0xFF0F2744);
    final borderColor =
        isDark ? const Color(0xFF1E4660) : const Color(0xFFE2E8F0);

    final weekdayName = _arabicWeekdays[(day.weekday + 1) % 7];
    final dateStr =
        '${day.day} ${_CommitmentsPageState._months[day.month - 1]} ${day.year}';

    final managerItems = items
        .where((item) => item.roleLevel == 1 || item.roleLevel == null)
        .toList();
    final deputyItems = items.where((item) => item.roleLevel == 2).toList();
    final branchItems = items.where((item) => item.roleLevel == 3).toList();

    final categories = <_DayCategoryData>[
      if (managerItems.isNotEmpty)
        _DayCategoryData(
          kind: CommitmentKind.highLevel,
          label: 'التزامات المدير',
          icon: Icons.event_note_rounded,
          color: const Color(0xFFDC2626),
          items: managerItems,
        ),
      if (deputyItems.isNotEmpty)
        _DayCategoryData(
          kind: CommitmentKind.otherBranch,
          label: 'التزامات النائب',
          icon: Icons.event_note_rounded,
          color: const Color(0xFF15803D),
          items: deputyItems,
        ),
      if (branchItems.isNotEmpty)
        _DayCategoryData(
          kind: CommitmentKind.otherBranch,
          label: 'التزامات الأفرع',
          icon: Icons.groups_rounded,
          color: const Color(0xFF2563EB),
          items: branchItems,
        ),
    ];

    final media = MediaQuery.sizeOf(context);
    final availableWidth = media.width - 48 < 0 ? 0.0 : media.width - 48;
    final widthUpper = availableWidth < 1050 ? availableWidth : 1050.0;
    final widthLower = widthUpper < 520 ? widthUpper : 520.0;
    final dialogWidth =
        (media.width * 0.72).clamp(widthLower, widthUpper).toDouble();

    final availableHeight = media.height - 48 < 0 ? 0.0 : media.height - 48;
    final heightUpper = availableHeight < 760 ? availableHeight : 760.0;
    final heightLower = heightUpper < 420 ? heightUpper : 420.0;
    final dialogHeight =
        (media.height * 0.78).clamp(heightLower, heightUpper).toDouble();

    return Dialog(
      backgroundColor: surfaceColor,
      elevation: 12,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: AppColor.secondaryColor.withValues(alpha: isDark ? 0.45 : 0.6),
          width: 1.5,
        ),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(context, isDark, titleColor, weekdayName, dateStr),
              const SizedBox(height: 12),
              Divider(height: 1, color: borderColor),
              const SizedBox(height: 12),
              Expanded(
                child: items.isEmpty
                    ? _buildEmptyState(context, isDark)
                    : categories.length > 1
                        ? _buildTabsContent(isDark, categories)
                        : _buildCommitmentsList(context, isDark, items),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCommitmentsList(
    BuildContext context,
    bool isDark,
    List<Commitment> items,
  ) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: ListView.separated(
        padding: const EdgeInsets.only(top: 4, bottom: 8),
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, index) =>
            _CommitmentChip(item: items[index], dense: false),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    bool isDark,
    Color titleColor,
    String weekdayName,
    String dateStr,
  ) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColor.secondaryColor.withValues(
                alpha: isDark ? 0.22 : 0.12,
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.calendar_month_rounded,
              color: AppColor.secondaryColor,
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'التزامات يوم $weekdayName',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: titleColor,
                      ),
                    ),
                  ],
                ),
                Text(
                  dateStr,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white60 : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
          if (items.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: AppColor.secondaryColor.withValues(
                  alpha: isDark ? 0.2 : 0.1,
                ),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppColor.secondaryColor.withValues(alpha: 0.3),
                ),
              ),
              child: Text(
                'إجمالي: ${items.length}',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColor.secondaryColor,
                ),
              ),
            ),
            const SizedBox(width: 10),
          ],
          IconButton(
            onPressed: () => Navigator.of(context).pop(),
            tooltip: 'إغلاق',
            icon: Icon(
              Icons.close_rounded,
              size: 22,
              color: isDark ? Colors.white70 : const Color(0xFF475569),
            ),
            style: IconButton.styleFrom(
              backgroundColor: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : const Color(0xFFF1F5F9),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, bool isDark) {
    return InkWell(
      onTap: () => Navigator.of(context).pop(),
      splashColor: Colors.transparent,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final targetWidth = constraints.maxWidth;
          final targetHeight = constraints.maxHeight;

          return Center(
            child: Image.asset(
              'assets/icons/empry_attachment.png',
              width: targetWidth,
              height: targetHeight,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => Icon(
                Icons.event_available_rounded,
                size:
                    (targetWidth < targetHeight ? targetWidth : targetHeight) *
                        0.45,
                color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildTabsContent(
    bool isDark,
    List<_DayCategoryData> categories,
  ) {
    return DefaultTabController(
      length: categories.length,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Directionality(
            textDirection: TextDirection.rtl,
            child: Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                ),
              ),
              child: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                indicatorSize: TabBarIndicatorSize.tab,
                indicator: BoxDecoration(
                  color: isDark ? const Color(0xFF1E4660) : Colors.white,
                  borderRadius: BorderRadius.circular(9),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                labelColor: isDark ? Colors.white : AppColor.secondaryColor,
                unselectedLabelColor:
                    isDark ? Colors.white60 : const Color(0xFF64748B),
                dividerColor: Colors.transparent,
                labelStyle: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
                tabs: [
                  for (final cat in categories)
                    Tab(
                      height: 42,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        textDirection: TextDirection.rtl,
                        children: [
                          Icon(cat.icon, size: 17, color: cat.color),
                          const SizedBox(width: 8),
                          Text(cat.label),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: cat.color.withValues(
                                alpha: isDark ? 0.25 : 0.12,
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${cat.items.length}',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: cat.color,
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
          Expanded(
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: TabBarView(
                children: [
                  for (final cat in categories)
                    ListView.separated(
                      padding: const EdgeInsets.only(top: 4, bottom: 8),
                      itemCount: cat.items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (_, index) =>
                          _CommitmentChip(item: cat.items[index], dense: false),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
