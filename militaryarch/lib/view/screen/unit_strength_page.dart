import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/api/app_mode.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/api/firmwork_api.dart';
import 'package:newmsdcarcheive/core/api/unit_tamam_store.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/core/services/connection_service.dart';
import 'package:newmsdcarcheive/model/unit_tamam.dart';
import 'package:newmsdcarcheive/view/widgets/common/page_heading.dart';
import 'package:shimmer/shimmer.dart';

enum _ForceKind { unit, officers, ncos, soldiers }

enum _RosterScope { present, absent, total }

const _sideBySideMinWidth = 700.0;

String _searchHint(_ForceKind kind) {
  switch (kind) {
    case _ForceKind.unit:
      return 'بحث بالاسم أو الرتبة / الدرجة';
    case _ForceKind.officers:
      return 'بحث بالاسم أو الرتبة';
    case _ForceKind.ncos:
    case _ForceKind.soldiers:
      return 'بحث بالاسم أو الدرجة';
  }
}

String _rankColumnLabel(_ForceKind kind) {
  switch (kind) {
    case _ForceKind.unit:
      return 'رتبة/درجة';
    case _ForceKind.officers:
      return 'الرتبة';
    case _ForceKind.ncos:
    case _ForceKind.soldiers:
      return 'درجة';
  }
}

class _Person {
  const _Person({
    required this.name,
    required this.rank,
    required this.isPresent,
    required this.absenceType,
  });

  final String name;
  final String rank;
  final bool isPresent;
  final String absenceType;
}

class _ForceGroup {
  const _ForceGroup({
    required this.kind,
    required this.title,
    required this.present,
    required this.absent,
    required this.totalPeople,
    required this.totalCount,
    required this.presentCount,
    required this.absentCount,
  });

  final _ForceKind kind;
  final String title;
  final List<_Person> present;
  final List<_Person> absent;
  final List<_Person> totalPeople;
  final int totalCount;
  final int presentCount;
  final int absentCount;

  int get total => totalCount;

  List<_Person> peopleFor(_RosterScope scope) {
    switch (scope) {
      case _RosterScope.present:
        return present;
      case _RosterScope.absent:
        return absent;
      case _RosterScope.total:
        return totalPeople;
    }
  }
}

class _StrengthView {
  const _StrengthView({
    required this.firmName,
    required this.unit,
    required this.officers,
    required this.ncos,
    required this.soldiers,
  });

  final String firmName;
  final _ForceGroup unit;
  final _ForceGroup officers;
  final _ForceGroup ncos;
  final _ForceGroup soldiers;

  _ForceGroup groupFor(_ForceKind kind) {
    switch (kind) {
      case _ForceKind.unit:
        return unit;
      case _ForceKind.officers:
        return officers;
      case _ForceKind.ncos:
        return ncos;
      case _ForceKind.soldiers:
        return soldiers;
    }
  }
}

/// شاشة «التمام اليومي» — القوى من خدمة get_unit_tamam.
class UnitStrengthPage extends StatefulWidget {
  const UnitStrengthPage({
    super.key,
    this.embedded = false,
    this.active = true,
    this.dateKey,
    this.cardsKey,
    this.tableKey,
  });

  /// داخل تاب لوحة المعلومات: نفس الشاشة، والجلب يتم عند فتح التاب.
  final bool embedded;

  /// التاب ظاهرة. الجلب يتكرر كل مرة ترجع التاب تتفتح.
  final bool active;

  /// مفاتيح دليل لوحة المعلومات (سطر التاريخ، والكروت، والجدول).
  final Key? dateKey;
  final Key? cardsKey;
  final Key? tableKey;

  static void showUnitTotal() => _onShowUnitTotal?.call();

  static VoidCallback? _onShowUnitTotal;

  static const _weekdays = [
    '',
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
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
  State<UnitStrengthPage> createState() => _UnitStrengthPageState();
}

class _EmbeddedDateLine extends StatelessWidget {
  const _EmbeddedDateLine({required this.label, required this.isDark});

  final String label;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final color = isDark ? Colors.white : const Color(0xFF0F2744);
    final iconColor = isDark ? Colors.white70 : const Color(0xFF64748B);
    final hintColor =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Row(
        children: [
          Icon(Icons.calendar_today_rounded, size: 16, color: iconColor),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 14,
              fontWeight: FontWeight.w700,
              height: 1.2,
              color: color,
            ),
          ),
          const Spacer(),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 14,
                color: hintColor,
              ),
              const SizedBox(width: 6),
              Text(
                'البيانات طبقاً لمنظومة العمل اليومي',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: hintColor,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _UnitStrengthPageState extends State<UnitStrengthPage> {
  _ForceKind _kind = _ForceKind.unit;
  _RosterScope _scope = _RosterScope.total;
  _ForceKind? _highlighted = _ForceKind.unit;
  String? _absenceFilter;
  _StrengthView? _view;
  bool _loading = true;
  String? _error;
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void initState() {
    super.initState();
    UnitStrengthPage._onShowUnitTotal = _showUnitTotal;
    if (!widget.embedded || widget.active) _load();
  }

  @override
  void didUpdateWidget(covariant UnitStrengthPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.embedded && widget.active && !oldWidget.active) {
      _load();
    }
  }

  @override
  void dispose() {
    if (UnitStrengthPage._onShowUnitTotal == _showUnitTotal) {
      UnitStrengthPage._onShowUnitTotal = null;
    }
    _searchController.dispose();
    super.dispose();
  }

  void _showUnitTotal() {
    if (!mounted) return;
    setState(() {
      if (_kind != _ForceKind.unit) _clearSearch();
      _kind = _ForceKind.unit;
      _scope = _RosterScope.total;
      _highlighted = _ForceKind.unit;
      _absenceFilter = null;
    });
  }

  void _select(_ForceKind kind, _RosterScope scope,
      {bool highlightCard = true, String? absenceFilter}) {
    setState(() {
      if (_kind != kind) _clearSearch();
      _kind = kind;
      _scope = scope;
      _highlighted = highlightCard ? kind : null;
      _absenceFilter = absenceFilter;
    });
  }

  void _selectAbsenceSlice(String label) {
    if (_highlighted == null &&
        _kind == _ForceKind.unit &&
        _scope == _RosterScope.absent &&
        _absenceFilter == label) {
      _select(_ForceKind.unit, _RosterScope.absent,
          highlightCard: false, absenceFilter: null);
    } else {
      _select(_ForceKind.unit, _RosterScope.absent,
          highlightCard: false, absenceFilter: label);
    }
  }

  void _clearAbsenceFilter() {
    if (_absenceFilter != null) {
      setState(() => _absenceFilter = null);
    }
  }

  void _clearSearch() {
    _query = '';
    _searchController.clear();
  }

  bool get _isOnline =>
      Get.isRegistered<ConnectionService>() &&
      Get.find<ConnectionService>().currentMode.value != AppMode.offline;

  void _showLoadFailure(String message) {
    if (!mounted) return;
    setState(() {
      _view ??= _emptyView();
      _error = null;
      _loading = false;
    });
    showStatusSnackbar('التمام اليومي', message, isSuccess: false);
  }

  _StrengthView _emptyView() {
    return _StrengthView(
      firmName: '',
      unit: _emptyGroup(_ForceKind.unit, 'قوة الوحدة'),
      officers: _emptyGroup(_ForceKind.officers, 'قوة الضباط'),
      ncos: _emptyGroup(_ForceKind.ncos, 'قوة ضباط الصف'),
      soldiers: _emptyGroup(_ForceKind.soldiers, 'قوة الجنود'),
    );
  }

  _ForceGroup _emptyGroup(_ForceKind kind, String title) {
    return _ForceGroup(
      kind: kind,
      title: title,
      present: const [],
      absent: const [],
      totalPeople: const [],
      totalCount: 0,
      presentCount: 0,
      absentCount: 0,
    );
  }

  Future<void> _load() async {
    final firmCode = FirmworkApi.loggedInFirmCode();
    if (firmCode == null || firmCode.isEmpty) {
      _showLoadFailure('لا يوجد كود الوحدة (calc) للمستخدم الحالي');
      return;
    }

    if (_view == null) {
      final cached = await UnitTamamStore.load(firmCode);
      if (!mounted) return;
      if (cached != null) {
        setState(() {
          _view = _viewFrom(cached);
          _error = null;
        });
      }
    }

    if (!_isOnline) {
      _showLoadFailure('تعذر الاتصال بخدمة التمام اليومي');
      return;
    }

    final hadData = _view != null;
    setState(() {
      _loading = true;
      if (!hadData) _error = null;
    });
    try {
      final tamam = await FirmworkApi.instance.fetchUnitTamam(firmCode);
      await UnitTamamStore.save(firmCode, tamam);
      if (!mounted) return;
      setState(() {
        _view = _viewFrom(tamam);
        _error = null;
        _loading = false;
      });
    } catch (error) {
      final message = error is FirmworkException
          ? error.message
          : 'تعذر تحميل التمام اليومي';
      _showLoadFailure(message);
    }
  }

  _StrengthView _viewFrom(UnitTamam tamam) {
    final officers = _group(
      kind: _ForceKind.officers,
      title: 'قوة الضباط',
      total: tamam.offWeight,
      presentCount: tamam.offIn,
      absentCount: tamam.offOut,
      totalPeople: tamam.offWeightDet,
      present: tamam.offInDet,
      absent: tamam.offOutDet,
    );
    final ncos = _group(
      kind: _ForceKind.ncos,
      title: 'قوة ضباط الصف',
      total: tamam.safWeight,
      presentCount: tamam.safIn,
      absentCount: tamam.safOut,
      totalPeople: tamam.safWeightDet,
      present: tamam.safInDet,
      absent: tamam.safOutDet,
    );
    final soldiers = _group(
      kind: _ForceKind.soldiers,
      title: 'قوة الجنود',
      total: tamam.soliWeight,
      presentCount: tamam.soliIn,
      absentCount: tamam.soliOut,
      totalPeople: tamam.soliWeightDet,
      present: tamam.soliInDet,
      absent: tamam.soliOutDet,
    );
    final unit = _group(
      kind: _ForceKind.unit,
      title: 'قوة الوحدة',
      total: tamam.totalWeight,
      presentCount: tamam.totalIn,
      absentCount: tamam.totalOut,
      totalPeople: tamam.totalWeightDet,
      present: tamam.totalInDet,
      absent: tamam.totalOutDet,
    );
    return _StrengthView(
      firmName: tamam.firmName,
      unit: unit,
      officers: officers,
      ncos: ncos,
      soldiers: soldiers,
    );
  }

  _ForceGroup _group({
    required _ForceKind kind,
    required String title,
    required int total,
    required int presentCount,
    required int absentCount,
    required List<UnitTamamPerson> totalPeople,
    required List<UnitTamamPerson> present,
    required List<UnitTamamPerson> absent,
  }) {
    return _ForceGroup(
      kind: kind,
      title: title,
      totalCount: total,
      presentCount: presentCount,
      absentCount: absentCount,
      totalPeople: totalPeople.map(_person).toList(),
      present: present.map(_person).toList(),
      absent: absent.map(_person).toList(),
    );
  }

  _Person _person(UnitTamamPerson person) {
    final name = person.personName.trim();
    final absence = person.absenceType.trim();
    return _Person(
      name: name.isEmpty ? person.personCode : name,
      rank: person.rank.trim(),
      isPresent: person.isPresent,
      absenceType:
          absence.isEmpty ? (person.isPresent ? 'موجود' : 'خارج') : absence,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = widget.embedded
        ? Colors.transparent
        : (isDark ? const Color(0xFF0B1F33) : const Color(0xFFF3F6FB));
    final now = DateTime.now();
    final dateLabel =
        'عن يوم ${UnitStrengthPage._weekdays[now.weekday]} الموافق ${now.day} ${UnitStrengthPage._months[now.month - 1]} ${now.year}';

    return ColoredBox(
      color: pageBg,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final padH = constraints.maxWidth < 480 ? 10.0 : 16.0;
          final isWide = constraints.maxWidth >= _sideBySideMinWidth &&
              constraints.maxWidth >= constraints.maxHeight;
          final minHeight = isWide ? 500.0 : 720.0;
          final contentHeight = widget.embedded
              ? (constraints.maxHeight.isFinite
                  ? constraints.maxHeight
                  : minHeight)
              : math.max(constraints.maxHeight, minHeight);

          if (widget.embedded) {
            return RefreshIndicator(
              color: AppColor.primaryColor,
              backgroundColor: isDark ? const Color(0xFF1E3A4A) : Colors.white,
              triggerMode: RefreshIndicatorTriggerMode.anywhere,
              notificationPredicate: (notification) =>
                  notification.metrics.axis == Axis.vertical,
              onRefresh: _load,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: SizedBox(
                  height: contentHeight,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 8),
                      KeyedSubtree(
                        key: widget.dateKey,
                        child: _EmbeddedDateLine(
                          label: dateLabel,
                          isDark: isDark,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Expanded(child: _body(isDark)),
                    ],
                  ),
                ),
              ),
            );
          }

          return RefreshIndicator(
            color: AppColor.primaryColor,
            backgroundColor: isDark ? const Color(0xFF1E3A4A) : Colors.white,
            notificationPredicate: (notification) =>
                notification.metrics.axis == Axis.vertical,
            onRefresh: _load,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              child: SizedBox(
                height: contentHeight,
                child: Padding(
                  padding: widget.embedded
                      ? EdgeInsets.zero
                      : EdgeInsets.fromLTRB(padH, 14, padH, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (widget.embedded) ...[
                        const SizedBox(height: 8),
                        _EmbeddedDateLine(label: dateLabel, isDark: isDark),
                        const SizedBox(height: 10),
                      ] else ...[
                        PageHeading(
                          icon: Icons.groups_rounded,
                          title: 'التمام اليومي',
                          subtitle: dateLabel,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.info_outline_rounded,
                                  size: 14,
                                  color: isDark
                                      ? const Color(0xFF94A3B8)
                                      : const Color(0xFF64748B)),
                              const SizedBox(width: 6),
                              Text(
                                'البيانات طبقاً لمنظومة العمل اليومي',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: isDark
                                      ? const Color(0xFF94A3B8)
                                      : const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                      ],
                      Expanded(child: _body(isDark)),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _body(bool isDark) {
    final view = _view;
    if (view == null) {
      if (_loading) return _loadingBody(isDark);
      return _LoadError(
          message: _error ?? 'تعذر تحميل التمام اليومي', onRetry: _load);
    }
    return _panels(
      cards: _cards(isDark, view),
      table: _RosterTable(
        group: view.groupFor(_kind),
        scope: _scope,
        query: _query,
        absenceFilter: _absenceFilter,
        onClearAbsenceFilter: _clearAbsenceFilter,
        isDark: isDark,
        searchController: _searchController,
        onQueryChanged: (value) => setState(() => _query = value),
      ),
    );
  }

  Widget _panels({required Widget cards, required Widget table}) {
    final gap = widget.embedded ? 8.0 : 10.0;
    // مفاتيح الدليل على كل لوح منفصل عشان كل شرح يظلل جزء صغير ظاهر.
    final cardsPanel = KeyedSubtree(key: widget.cardsKey, child: cards);
    final tablePanel = KeyedSubtree(key: widget.tableKey, child: table);
    return LayoutBuilder(
      builder: (context, constraints) {
        final sideBySide = widget.embedded ||
            (constraints.maxWidth >= _sideBySideMinWidth &&
                constraints.maxWidth >= constraints.maxHeight);
        if (sideBySide) {
          return Row(
            textDirection: TextDirection.rtl,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: cardsPanel),
              SizedBox(width: gap),
              Expanded(child: tablePanel),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: 5, child: cardsPanel),
            SizedBox(height: gap),
            Expanded(flex: 6, child: tablePanel),
          ],
        );
      },
    );
  }

  Widget _cards(bool isDark, _StrengthView view) {
    final gap = widget.embedded ? 8.0 : 10.0;
    final forceFlex = widget.embedded ? 4 : 5;
    const bottomFlex = 6;
    return Column(
      children: [
        Expanded(
          flex: forceFlex,
          child: Row(
            textDirection: TextDirection.rtl,
            children: [
              Expanded(
                child: _ForceCard(
                  group: view.unit,
                  isDark: isDark,
                  presentSelected: _highlighted == _ForceKind.unit &&
                      _scope == _RosterScope.present,
                  absentSelected: _highlighted == _ForceKind.unit &&
                      _scope == _RosterScope.absent,
                  totalSelected: _highlighted == _ForceKind.unit,
                  onSelect: (scope) => _select(_ForceKind.unit, scope),
                ),
              ),
              SizedBox(width: gap),
              Expanded(
                child: _ForceCard(
                  group: view.officers,
                  isDark: isDark,
                  presentSelected: _highlighted == _ForceKind.officers &&
                      _scope == _RosterScope.present,
                  absentSelected: _highlighted == _ForceKind.officers &&
                      _scope == _RosterScope.absent,
                  totalSelected: _highlighted == _ForceKind.officers,
                  onSelect: (scope) => _select(_ForceKind.officers, scope),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: gap),
        Expanded(
          flex: forceFlex,
          child: Row(
            textDirection: TextDirection.rtl,
            children: [
              Expanded(
                child: _ForceCard(
                  group: view.ncos,
                  isDark: isDark,
                  presentSelected: _highlighted == _ForceKind.ncos &&
                      _scope == _RosterScope.present,
                  absentSelected: _highlighted == _ForceKind.ncos &&
                      _scope == _RosterScope.absent,
                  totalSelected: _highlighted == _ForceKind.ncos,
                  onSelect: (scope) => _select(_ForceKind.ncos, scope),
                ),
              ),
              SizedBox(width: gap),
              Expanded(
                child: _ForceCard(
                  group: view.soldiers,
                  isDark: isDark,
                  presentSelected: _highlighted == _ForceKind.soldiers &&
                      _scope == _RosterScope.present,
                  absentSelected: _highlighted == _ForceKind.soldiers &&
                      _scope == _RosterScope.absent,
                  totalSelected: _highlighted == _ForceKind.soldiers,
                  onSelect: (scope) => _select(_ForceKind.soldiers, scope),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: gap),
        Expanded(
          flex: bottomFlex,
          child: Row(
            textDirection: TextDirection.rtl,
            children: [
              Expanded(
                flex: 1,
                child: _PresenceCard(
                  present: view.unit.presentCount,
                  total: view.unit.total,
                  isDark: isDark,
                  selected: _highlighted == null &&
                      _kind == _ForceKind.unit &&
                      _scope == _RosterScope.present,
                  onTap: () => _select(
                    _ForceKind.unit,
                    _RosterScope.present,
                    highlightCard: false,
                  ),
                ),
              ),
              SizedBox(width: gap),
              Expanded(
                flex: 2,
                child: _OutsidersCard(
                  count: view.unit.absentCount,
                  people: view.unit.absent,
                  isDark: isDark,
                  selected: _highlighted == null &&
                      _kind == _ForceKind.unit &&
                      _scope == _RosterScope.absent,
                  selectedSlice: _absenceFilter,
                  onSelectSlice: _selectAbsenceSlice,
                  onTap: () => _select(
                    _ForceKind.unit,
                    _RosterScope.absent,
                    highlightCard: false,
                    absenceFilter: null,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _loadingBody(bool isDark) {
    return _panels(
      cards: _skeletonCards(isDark),
      table: _RosterTableSkeleton(isDark: isDark),
    );
  }

  Widget _skeletonCards(bool isDark) {
    final gap = widget.embedded ? 8.0 : 10.0;
    final forceFlex = widget.embedded ? 4 : 5;
    const bottomFlex = 6;
    return Column(
      children: [
        Expanded(
          flex: forceFlex,
          child: Row(
            textDirection: TextDirection.rtl,
            children: [
              Expanded(
                child: _ForceCardSkeleton(
                  kind: _ForceKind.unit,
                  isDark: isDark,
                ),
              ),
              SizedBox(width: gap),
              Expanded(
                child: _ForceCardSkeleton(
                  kind: _ForceKind.officers,
                  isDark: isDark,
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: gap),
        Expanded(
          flex: forceFlex,
          child: Row(
            textDirection: TextDirection.rtl,
            children: [
              Expanded(
                child: _ForceCardSkeleton(
                  kind: _ForceKind.ncos,
                  isDark: isDark,
                ),
              ),
              SizedBox(width: gap),
              Expanded(
                child: _ForceCardSkeleton(
                  kind: _ForceKind.soldiers,
                  isDark: isDark,
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: gap),
        Expanded(
          flex: bottomFlex,
          child: Row(
            textDirection: TextDirection.rtl,
            children: [
              Expanded(
                flex: 1,
                child: _PresenceCardSkeleton(isDark: isDark),
              ),
              SizedBox(width: gap),
              Expanded(
                flex: 2,
                child: _OutsidersCardSkeleton(isDark: isDark),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ForceCard extends StatelessWidget {
  const _ForceCard({
    required this.group,
    required this.isDark,
    required this.presentSelected,
    required this.absentSelected,
    required this.totalSelected,
    required this.onSelect,
  });

  final _ForceGroup group;
  final bool isDark;
  final bool presentSelected;
  final bool absentSelected;
  final bool totalSelected;
  final ValueChanged<_RosterScope> onSelect;

  @override
  Widget build(BuildContext context) {
    final style = _kindStyle(group.kind);
    final cardBg = isDark ? const Color(0xFF123044) : Colors.white;
    final titleColor = isDark ? Colors.white : const Color(0xFF334155);
    final totalColor = isDark ? Colors.white : style.total;

    final selectedBg = isDark
        ? Color.alphaBlend(
            style.total.withValues(alpha: 0.48),
            const Color(0xFF0B1F33),
          )
        : const Color(0xFFECFEFF);
    final borderColor = totalSelected
        ? style.total
        : (isDark ? Colors.white24 : const Color(0xFFE2E8F0));

    final radius = BorderRadius.circular(18);

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: totalSelected
                ? style.total.withValues(alpha: 0.22)
                : Colors.black.withValues(alpha: isDark ? 0.28 : 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: totalSelected ? selectedBg : cardBg,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(
            color: borderColor,
            width: totalSelected ? 3 : 1.5,
          ),
        ),
        child: InkWell(
          customBorder: RoundedRectangleBorder(borderRadius: radius),
          onTap: () => onSelect(_RosterScope.total),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final frame = _CardFrame.from(constraints);
              return Padding(
                padding: EdgeInsets.all(frame.padding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: frame.headerHeight,
                      child: LayoutBuilder(
                        builder: (context, header) {
                          final iconSize =
                              _headerIconSize(header, frame.iconMax);
                          final gap = iconSize <= 0 ? 0.0 : 8.0;
                          final textWidth = header.maxWidth - iconSize - gap;
                          final titleSize = _fontSizeFillingWidth(
                            'قوة ضباط الصف',
                            textWidth,
                          );
                          final tight = header.maxHeight < 50;
                          return Row(
                            textDirection: TextDirection.rtl,
                            children: [
                              Expanded(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        group.title,
                                        maxLines: 1,
                                        softWrap: false,
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: titleSize,
                                          fontWeight: FontWeight.w800,
                                          color: titleColor,
                                        ),
                                      ),
                                      SizedBox(height: tight ? 2 : 6),
                                      Text(
                                        '${group.total}',
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: tight ? 18 : 22,
                                          height: 1,
                                          fontWeight: FontWeight.w800,
                                          color: totalColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              if (iconSize > 0) ...[
                                SizedBox(width: gap),
                                style.mark(iconSize),
                              ],
                            ],
                          );
                        },
                      ),
                    ),
                    SizedBox(height: frame.sectionGap),
                    SizedBox(
                      height: frame.pillHeight,
                      child: Row(
                        textDirection: TextDirection.rtl,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: _CountPill(
                              label: 'موجود',
                              count: group.presentCount,
                              icon: Icons.person_rounded,
                              background: isDark
                                  ? const Color(0xFF14532D)
                                  : const Color(0xFFDCFCE7),
                              foreground: const Color(0xFF16A34A),
                              selected: presentSelected,
                              onTap: () => onSelect(_RosterScope.present),
                            ),
                          ),
                          SizedBox(width: frame.pillGap),
                          Expanded(
                            child: _CountPill(
                              label: 'خارج',
                              count: group.absentCount,
                              icon: Icons.output_rounded,
                              background: isDark
                                  ? const Color(0xFF3A2430)
                                  : const Color(0xFFFDECEC),
                              foreground: const Color(0xFFDC2626),
                              selected: absentSelected,
                              onTap: () => onSelect(_RosterScope.absent),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  static _KindStyle _kindStyle(_ForceKind kind) {
    switch (kind) {
      case _ForceKind.unit:
        return const _KindStyle(
          icon: Icons.groups_outlined,
          asset: 'assets/icons/unit_strength_icons/army.png',
          iconScale: 1.2,
          total: Color(0xFF0891B2),
          cardBackground: Colors.white,
        );
      case _ForceKind.officers:
        return const _KindStyle(
          icon: Icons.military_tech_rounded,
          asset: 'assets/icons/unit_strength_icons/officers.png',
          total: Color(0xFF0891B2),
          cardBackground: Colors.white,
        );
      case _ForceKind.ncos:
        return const _KindStyle(
          icon: Icons.badge_rounded,
          asset: 'assets/icons/unit_strength_icons/NCO.png',
          total: Color(0xFF0891B2),
          cardBackground: Colors.white,
        );
      case _ForceKind.soldiers:
        return const _KindStyle(
          icon: Icons.person_rounded,
          asset: 'assets/icons/unit_strength_icons/soldier.png',
          total: Color(0xFF0891B2),
          cardBackground: Colors.white,
        );
    }
  }
}

class _CardFrame {
  const _CardFrame({
    required this.padding,
    required this.sectionGap,
    required this.pillGap,
    required this.headerHeight,
    required this.pillHeight,
    required this.iconMax,
  });

  final double padding;
  final double sectionGap;
  final double pillGap;
  final double headerHeight;
  final double pillHeight;
  final double iconMax;

  static _CardFrame from(BoxConstraints constraints) {
    final width = constraints.maxWidth.isFinite ? constraints.maxWidth : 0.0;
    final height = constraints.maxHeight.isFinite ? constraints.maxHeight : 0.0;
    var padding = width < 200 ? 6.0 : (width < 260 ? 8.0 : 10.0);
    if (height < padding * 2 + 20) {
      padding = (height * 0.08).clamp(0.0, padding);
    }
    final innerH = (height - padding * 2).clamp(0.0, height);
    final sectionGap = innerH < 24 ? 0.0 : (innerH < 140 ? 4.0 : 8.0);
    final pillGap = width < 220 ? 4.0 : 6.0;
    final iconMax = width < 180 ? 48.0 : 72.0;
    final available = (innerH - sectionGap).clamp(0.0, innerH);
    var header = 0.0;
    var pill = 0.0;
    if (available > 0 && available < 52) {
      header = available * 0.46;
      pill = available - header;
    } else if (available >= 52) {
      pill = (available * 0.30).clamp(32.0, 70.0);
      header = available - pill;
      if (header < 28 && available >= 28) {
        header = 28;
        pill = available - header;
      }
    }
    return _CardFrame(
      padding: padding,
      sectionGap: sectionGap,
      pillGap: pillGap,
      headerHeight: header,
      pillHeight: pill,
      iconMax: iconMax,
    );
  }
}

double _headerIconSize(BoxConstraints header, double iconMax) {
  if (!header.maxWidth.isFinite ||
      !header.maxHeight.isFinite ||
      header.maxWidth <= 16 ||
      header.maxHeight <= 16) {
    return 0;
  }
  var size = header.maxHeight * 0.92;
  final widthCap = header.maxWidth * 0.40;
  if (size > iconMax) size = iconMax;
  if (size > widthCap) size = widthCap;
  final room = header.maxWidth - 36;
  if (size > room) size = room;
  if (size < 20) return 0;
  return size;
}

class _RosterWidths {
  const _RosterWidths({
    required this.index,
    required this.rank,
    required this.status,
    required this.fontSize,
  });

  final double index;
  final double rank;
  final double status;
  final double fontSize;

  static _RosterWidths forWidth(double width) {
    if (!width.isFinite || width <= 0) {
      return const _RosterWidths(
        index: 0,
        rank: 0,
        status: 0,
        fontSize: 12,
      );
    }
    final fontSize = width < 420 ? 12.0 : 14.0;
    var index = width < 360 ? 22.0 : 36.0;
    var rank = (width * 0.24).clamp(48.0, 140.0);
    var status = (width * 0.20).clamp(44.0, 120.0);
    const minName = 28.0;
    final budget = width - minName;
    final used = index + rank + status;
    if (used > 0 && (budget <= 0 || used > budget)) {
      final scale = (budget <= 0 ? width : budget) / used;
      index *= scale;
      rank *= scale;
      status *= scale;
    }
    return _RosterWidths(
      index: index,
      rank: rank,
      status: status,
      fontSize: fontSize,
    );
  }
}

double _fontSizeFillingWidth(String sample, double maxWidth) {
  if (maxWidth <= 0) return 13;
  const base = TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800);
  var low = 12.0;
  var high = 18.0;
  var best = low;
  while (high - low > 0.25) {
    final mid = (low + high) / 2;
    final painter = TextPainter(
      text: TextSpan(text: sample, style: base.copyWith(fontSize: mid)),
      textDirection: TextDirection.rtl,
      maxLines: 1,
    )..layout();
    final fits = painter.width <= maxWidth;
    painter.dispose();
    if (fits) {
      best = mid;
      low = mid;
    } else {
      high = mid;
    }
  }
  return best;
}

class _KindStyle {
  const _KindStyle({
    required this.icon,
    required this.total,
    required this.cardBackground,
    this.sergeant = false,
    this.asset,
    this.tintAsset = true,
    this.iconScale = 1,
  });

  final IconData icon;
  final Color total;
  final Color cardBackground;
  final bool sergeant;
  final String? asset;
  final bool tintAsset;
  final double iconScale;

  Widget mark(double size) {
    final Widget picture;
    if (sergeant) {
      picture = _SergeantChevron(size: size, color: total);
    } else {
      final image = asset;
      if (image != null) {
        final imageWidget = Image.asset(
          image,
          width: size,
          height: size,
          fit: BoxFit.contain,
        );
        picture = tintAsset
            ? ColorFiltered(
                colorFilter: ColorFilter.mode(total, BlendMode.srcIn),
                child: imageWidget,
              )
            : imageWidget;
      } else {
        picture = Icon(icon, size: size, color: total);
      }
    }
    if (iconScale == 1) return picture;
    return Transform.scale(scale: iconScale, child: picture);
  }
}

class _SergeantChevron extends StatelessWidget {
  const _SergeantChevron({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _SergeantChevronPainter(color: color)),
    );
  }
}

class _SergeantChevronPainter extends CustomPainter {
  const _SergeantChevronPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.shortestSide * 0.045
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    const count = 3;
    final depth = size.height * 0.13;
    final band = size.height * 0.09;
    final gap = size.height * 0.045;
    final inset = size.width * 0.16;
    final block = depth + band;
    final totalH = count * block + (count - 1) * gap;
    var y = (size.height - totalH) / 2;
    final centerX = size.width / 2;
    for (var i = 0; i < count; i++) {
      final path = Path()
        ..moveTo(inset, y)
        ..lineTo(centerX, y + depth)
        ..lineTo(size.width - inset, y)
        ..lineTo(size.width - inset, y + band)
        ..lineTo(centerX, y + depth + band)
        ..lineTo(inset, y + band)
        ..close();
      canvas.drawPath(path, paint);
      y += block + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _SergeantChevronPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

class _CountPill extends StatelessWidget {
  const _CountPill({
    required this.label,
    required this.count,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.selected,
    required this.onTap,
    this.inline = false,
  });

  final String label;
  final int count;
  final IconData icon;
  final Color background;
  final Color foreground;
  final bool selected;
  final VoidCallback onTap;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(
        color: foreground.withValues(alpha: selected ? 0.9 : 0.55),
        width: 1,
      ),
    );
    return Material(
      color: background,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        customBorder: shape,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: inline
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    textDirection: TextDirection.rtl,
                    children: [
                      Icon(icon, size: 18, color: foreground),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: foreground,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '$count',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 18,
                          height: 1,
                          fontWeight: FontWeight.w800,
                          color: foreground,
                        ),
                      ),
                    ],
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: 18, color: foreground),
                          const SizedBox(width: 6),
                          Text(
                            '$count',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 18,
                              height: 1,
                              fontWeight: FontWeight.w800,
                              color: foreground,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        label,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: foreground,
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

class _RosterLine {
  const _RosterLine(this.category, this.name, {this.status, this.statusColor});

  final String category;
  final String name;
  final String? status;
  final Color? statusColor;
}

class _RosterTable extends StatelessWidget {
  const _RosterTable({
    required this.group,
    required this.scope,
    required this.query,
    required this.isDark,
    required this.searchController,
    required this.onQueryChanged,
    this.absenceFilter,
    this.onClearAbsenceFilter,
  });

  final _ForceGroup group;
  final _RosterScope scope;
  final String query;
  final bool isDark;
  final TextEditingController searchController;
  final ValueChanged<String> onQueryChanged;
  final String? absenceFilter;
  final VoidCallback? onClearAbsenceFilter;

  @override
  Widget build(BuildContext context) {
    final lines = _lines();
    final hasAbsenceFilter =
        absenceFilter != null && absenceFilter!.trim().isNotEmpty;
    final status = switch (scope) {
      _RosterScope.present => 'موجود',
      _RosterScope.absent => 'خارج',
      _RosterScope.total => 'قوة',
    };
    final accent = switch (scope) {
      _RosterScope.present => const Color(0xFF16A34A),
      _RosterScope.absent => const Color(0xFFDC2626),
      _RosterScope.total => _ForceCard._kindStyle(group.kind).total,
    };
    final titleColor = isDark ? Colors.white : const Color(0xFF0F2744);
    final muted = isDark ? Colors.white70 : const Color(0xFF64748B);
    final cardBg = isDark ? const Color(0xFF123044) : Colors.white;
    final border = isDark
        ? accent.withValues(alpha: 0.55)
        : accent.withValues(alpha: 0.34);
    final headerBg = isDark ? const Color(0xFF0E2940) : const Color(0xFFF8FAFC);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: isDark ? 0.16 : 0.14),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.06),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              textDirection: TextDirection.rtl,
              children: [
                Icon(
                  switch (scope) {
                    _RosterScope.present => Icons.person_rounded,
                    _RosterScope.absent => Icons.output_rounded,
                    _RosterScope.total => Icons.groups_rounded,
                  },
                  color: accent,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    hasAbsenceFilter
                        ? 'تمام الخوارج - ${absenceFilter!.trim()}'
                        : '${group.title} - $status',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: titleColor,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${lines.length}',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: accent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: searchController,
              onChanged: onQueryChanged,
              textDirection: TextDirection.rtl,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: titleColor,
              ),
              decoration: InputDecoration(
                isDense: true,
                hintText: _searchHint(group.kind),
                hintStyle: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: muted,
                ),
                prefixIcon: Icon(Icons.search_rounded, color: accent, size: 20),
                suffixIcon: query.trim().isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'مسح',
                        onPressed: () {
                          searchController.clear();
                          onQueryChanged('');
                        },
                        icon: Icon(Icons.close_rounded, color: muted, size: 18),
                      ),
                filled: true,
                fillColor: headerBg,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 10),
            DecoratedBox(
              decoration: BoxDecoration(
                color: headerBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: _RosterColumns(
                  index: 'م',
                  category: _rankColumnLabel(group.kind),
                  name: 'الاسم',
                  status: 'التمام',
                  color: muted,
                  bold: true,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: lines.isEmpty
                  ? Center(
                      child: Text(
                        hasAbsenceFilter
                            ? 'لا يوجد أفراد في تمام $absenceFilter'
                            : (query.trim().isEmpty
                                ? 'لا يوجد أسماء'
                                : 'لا توجد نتائج'),
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: muted,
                        ),
                      ),
                    )
                  : ListView.builder(
                      itemCount: lines.length,
                      itemBuilder: (context, index) {
                        final line = lines[index];
                        final zebra = index.isEven
                            ? Colors.transparent
                            : (isDark
                                ? const Color(0xFF0E2940)
                                : const Color(0xFFF8FAFC));
                        return DecoratedBox(
                          decoration: BoxDecoration(
                            color: zebra,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 10),
                            child: _RosterColumns(
                              index: '${index + 1}',
                              category: line.category,
                              name: line.name,
                              status: line.status,
                              statusColor: line.statusColor,
                              color: titleColor,
                              bold: false,
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  List<_RosterLine> _lines() {
    final needle = query.trim().toLowerCase();
    final filter = absenceFilter?.trim();
    return [
      for (final person in group.peopleFor(scope))
        if ((filter == null ||
                filter.isEmpty ||
                (person.absenceType.trim().isEmpty
                        ? 'خارج'
                        : person.absenceType.trim()) ==
                    filter) &&
            (needle.isEmpty ||
                person.name.toLowerCase().contains(needle) ||
                person.rank.toLowerCase().contains(needle)))
          _RosterLine(
            person.rank.isEmpty ? '—' : person.rank,
            person.name,
            status: person.absenceType.isEmpty ? 'خارج' : person.absenceType,
            statusColor: person.isPresent
                ? const Color(0xFF16A34A)
                : const Color(0xFFDC2626),
          ),
    ];
  }
}

class _RosterColumns extends StatelessWidget {
  const _RosterColumns({
    required this.index,
    required this.category,
    required this.name,
    required this.color,
    required this.bold,
    this.status,
    this.statusColor,
  });

  final String index;
  final String? category;
  final String name;
  final String? status;
  final Color? statusColor;
  final Color color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final widths = _RosterWidths.forWidth(constraints.maxWidth);
        final style = TextStyle(
          fontFamily: 'Cairo',
          fontSize: widths.fontSize,
          fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
          color: color,
        );
        return Row(
          textDirection: TextDirection.rtl,
          children: [
            SizedBox(
              width: widths.index,
              child: Text(
                index,
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (category != null)
              SizedBox(
                width: widths.rank,
                child: Text(
                  category!,
                  style: style,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            Expanded(
              child: Text(
                name,
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (status != null)
              SizedBox(
                width: widths.status,
                child: Text(
                  status!,
                  style: style.copyWith(color: statusColor ?? color),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _StrengthShimmer {
  static Color base(bool isDark) =>
      isDark ? const Color(0xFF3A5568) : const Color(0xFFC5D0DC);

  static Color highlight(bool isDark) =>
      isDark ? const Color(0xFF7D9AAD) : const Color(0xFFF7FAFC);

  static Widget block({
    required bool isDark,
    double? width,
    required double height,
    double radius = 6,
  }) {
    return Shimmer.fromColors(
      baseColor: base(isDark),
      highlightColor: highlight(isDark),
      direction: ShimmerDirection.rtl,
      child: bar(isDark: isDark, width: width, height: height, radius: radius),
    );
  }

  static Widget bar({
    required bool isDark,
    double? width,
    required double height,
    double radius = 6,
  }) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: base(isDark),
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

class _ForceCardSkeleton extends StatelessWidget {
  const _ForceCardSkeleton({required this.kind, required this.isDark});

  final _ForceKind kind;
  final bool isDark;

  static const _titles = {
    _ForceKind.unit: 'قوة الوحدة',
    _ForceKind.officers: 'قوة الضباط',
    _ForceKind.ncos: 'قوة ضباط الصف',
    _ForceKind.soldiers: 'قوة الجنود',
  };

  @override
  Widget build(BuildContext context) {
    final style = _ForceCard._kindStyle(kind);
    final cardBg = isDark ? const Color(0xFF123044) : Colors.white;
    final titleColor = isDark ? Colors.white : const Color(0xFF334155);
    final borderColor = isDark ? Colors.white24 : const Color(0xFFE2E8F0);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final frame = _CardFrame.from(constraints);
          return Padding(
            padding: EdgeInsets.all(frame.padding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: frame.headerHeight,
                  child: LayoutBuilder(
                    builder: (context, header) {
                      final iconSize = _headerIconSize(header, frame.iconMax);
                      final gap = iconSize <= 0 ? 0.0 : 8.0;
                      final textWidth = header.maxWidth - iconSize - gap;
                      final titleSize = _fontSizeFillingWidth(
                        'قوة ضباط الصف',
                        textWidth,
                      );
                      return Row(
                        textDirection: TextDirection.rtl,
                        children: [
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _titles[kind]!,
                                    maxLines: 1,
                                    softWrap: false,
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: titleSize,
                                      fontWeight: FontWeight.w800,
                                      color: titleColor,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  _StrengthShimmer.block(
                                    isDark: isDark,
                                    width: textWidth <= 0
                                        ? 0
                                        : (textWidth < 56 ? textWidth : 56),
                                    height: 22,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (iconSize > 0) ...[
                            SizedBox(width: gap),
                            style.mark(iconSize),
                          ],
                        ],
                      );
                    },
                  ),
                ),
                SizedBox(height: frame.sectionGap),
                SizedBox(
                  height: frame.pillHeight,
                  child: Row(
                    textDirection: TextDirection.rtl,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _CountPillSkeleton(
                          label: 'موجود',
                          icon: Icons.person_rounded,
                          background: isDark
                              ? const Color(0xFF14532D)
                              : const Color(0xFFDCFCE7),
                          foreground: const Color(0xFF16A34A),
                          isDark: isDark,
                        ),
                      ),
                      SizedBox(width: frame.pillGap),
                      Expanded(
                        child: _CountPillSkeleton(
                          label: 'خارج',
                          icon: Icons.output_rounded,
                          background: isDark
                              ? const Color(0xFF3A2430)
                              : const Color(0xFFFDECEC),
                          foreground: const Color(0xFFDC2626),
                          isDark: isDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _CountPillSkeleton extends StatelessWidget {
  const _CountPillSkeleton({
    required this.label,
    required this.icon,
    required this.background,
    required this.foreground,
    required this.isDark,
    this.inline = false,
  });

  final String label;
  final IconData icon;
  final Color background;
  final Color foreground;
  final bool isDark;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: foreground.withValues(alpha: 0.55)),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: inline
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  textDirection: TextDirection.rtl,
                  children: [
                    Icon(icon, size: 18, color: foreground),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: foreground,
                      ),
                    ),
                    const SizedBox(width: 8),
                    _StrengthShimmer.block(
                      isDark: isDark,
                      width: 28,
                      height: 16,
                      radius: 4,
                    ),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 18, color: foreground),
                        const SizedBox(width: 6),
                        _StrengthShimmer.block(
                          isDark: isDark,
                          width: 28,
                          height: 16,
                          radius: 4,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      label,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: foreground,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _RosterTableSkeleton extends StatelessWidget {
  const _RosterTableSkeleton({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final accent = _ForceCard._kindStyle(_ForceKind.unit).total;
    final titleColor = isDark ? Colors.white : const Color(0xFF0F2744);
    final muted = isDark ? Colors.white70 : const Color(0xFF64748B);
    final cardBg = isDark ? const Color(0xFF123044) : Colors.white;
    final border = isDark
        ? accent.withValues(alpha: 0.55)
        : accent.withValues(alpha: 0.34);
    final headerBg = isDark ? const Color(0xFF0E2940) : const Color(0xFFF8FAFC);

    return DecoratedBox(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: border, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: accent.withValues(alpha: isDark ? 0.16 : 0.14),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.06),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              textDirection: TextDirection.rtl,
              children: [
                Image.asset(
                  'assets/icons/unit_strength_icons/army.png',
                  width: 22,
                  height: 22,
                  color: accent,
                  colorBlendMode: BlendMode.srcIn,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'قوة الوحدة - قوة',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: titleColor,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _StrengthShimmer.block(isDark: isDark, width: 28, height: 18),
              ],
            ),
            const SizedBox(height: 10),
            DecoratedBox(
              decoration: BoxDecoration(
                color: headerBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: _RosterColumns(
                  index: 'م',
                  category: _rankColumnLabel(_ForceKind.unit),
                  name: 'الاسم',
                  status: 'التمام',
                  color: muted,
                  bold: true,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const rowExtent = 38.0;
                  final available = constraints.maxHeight;
                  if (!available.isFinite || available < rowExtent) {
                    return const SizedBox.shrink();
                  }
                  final rows = (available / rowExtent).floor().clamp(1, 14);
                  final widths = _RosterWidths.forWidth(
                    (constraints.maxWidth - 24)
                        .clamp(0.0, constraints.maxWidth),
                  );
                  return Shimmer.fromColors(
                    baseColor: _StrengthShimmer.base(isDark),
                    highlightColor: _StrengthShimmer.highlight(isDark),
                    direction: ShimmerDirection.rtl,
                    child: Column(
                      children: [
                        for (var i = 0; i < rows; i++)
                          SizedBox(
                            height: rowExtent,
                            child: Padding(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 12),
                              child: Row(
                                textDirection: TextDirection.rtl,
                                children: [
                                  SizedBox(
                                    width: widths.index,
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: _StrengthShimmer.bar(
                                        isDark: isDark,
                                        width: widths.index <= 0
                                            ? 0
                                            : widths.index * 0.45,
                                        height: 12,
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: widths.rank,
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: _StrengthShimmer.bar(
                                        isDark: isDark,
                                        width: widths.rank <= 0
                                            ? 0
                                            : widths.rank *
                                                (0.45 + (i % 3) * 0.15),
                                        height: 12,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: FractionallySizedBox(
                                        widthFactor: 0.48 + (i % 3) * 0.14,
                                        alignment: Alignment.centerRight,
                                        child: _StrengthShimmer.bar(
                                          isDark: isDark,
                                          height: 12,
                                        ),
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: widths.status,
                                    child: Align(
                                      alignment: Alignment.centerRight,
                                      child: _StrengthShimmer.bar(
                                        isDark: isDark,
                                        width: widths.status <= 0
                                            ? 0
                                            : widths.status *
                                                (0.4 + (i % 2) * 0.2),
                                        height: 12,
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
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InsightShell extends StatelessWidget {
  const _InsightShell({
    required this.isDark,
    required this.accent,
    required this.background,
    required this.selected,
    required this.onTap,
    required this.child,
    this.solidBorder = false,
  });

  final bool isDark;
  final Color accent;
  final Color background;
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  final bool solidBorder;

  @override
  Widget build(BuildContext context) {
    final cardBg = solidBorder
        ? (isDark ? const Color(0xFF123044) : background)
        : (isDark
            ? Color.alphaBlend(
                accent.withValues(alpha: 0.28), const Color(0xFF0B1F33))
            : background);
    return Material(
      color: cardBg,
      surfaceTintColor: Colors.transparent,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: solidBorder
                  ? accent
                  : accent.withValues(
                      alpha: selected ? 0.9 : (isDark ? 0.55 : 0.34)),
              width: selected ? 2 : 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: solidBorder
                    ? Colors.black.withValues(alpha: isDark ? 0.28 : 0.06)
                    : accent.withValues(alpha: isDark ? 0.16 : 0.14),
                blurRadius: solidBorder ? 4 : 16,
                offset: solidBorder ? const Offset(0, 1) : const Offset(0, 6),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

class _PresenceCard extends StatelessWidget {
  const _PresenceCard({
    required this.present,
    required this.total,
    required this.isDark,
    required this.selected,
    required this.onTap,
  });

  final int present;
  final int total;
  final bool isDark;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFF16A34A);
    final titleColor = isDark ? Colors.white : const Color(0xFF0F2744);
    final muted = isDark ? Colors.white70 : const Color(0xFF64748B);

    return _InsightShell(
      isDark: isDark,
      accent: accent,
      background: const Color(0xFFF0FDF4),
      selected: selected,
      onTap: onTap,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxHeight < 120;
          return Padding(
            padding:
                EdgeInsets.fromLTRB(8, compact ? 5 : 7, 8, compact ? 5 : 7),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  textDirection: TextDirection.rtl,
                  children: [
                    Icon(
                      Icons.person_rounded,
                      size: compact ? 16 : 20,
                      color: accent,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'نسبة التواجد',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: compact ? 13 : 16,
                          height: 1.1,
                          fontWeight: FontWeight.w800,
                          color: titleColor,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: compact ? 2 : 4),
                Expanded(
                  child: _AnimatedPresenceRing(
                    present: present,
                    total: total,
                    accent: accent,
                    muted: muted,
                    compact: compact,
                    isDark: isDark,
                    track: isDark
                        ? Colors.white.withValues(alpha: 0.14)
                        : const Color(0xFFE2E8F0),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _AnimatedPresenceRing extends StatefulWidget {
  const _AnimatedPresenceRing({
    required this.present,
    required this.total,
    required this.accent,
    required this.muted,
    required this.compact,
    required this.track,
    required this.isDark,
  });

  final int present;
  final int total;
  final Color accent;
  final Color muted;
  final bool compact;
  final Color track;
  final bool isDark;

  @override
  State<_AnimatedPresenceRing> createState() => _AnimatedPresenceRingState();
}

class _AnimatedPresenceRingState extends State<_AnimatedPresenceRing>
    with SingleTickerProviderStateMixin {
  static const _duration = Duration(milliseconds: 4500);

  late final AnimationController _controller;
  late final Animation<double> _curve;
  double _from = 0;
  double _to = 0;

  double get _target {
    if (widget.total <= 0) return 0;
    return (widget.present / widget.total * 100).clamp(0.0, 100.0);
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: _duration);
    _curve = CurvedAnimation(parent: _controller, curve: Curves.easeOutExpo);
    _to = _target;
    _controller.forward();
  }

  @override
  void didUpdateWidget(covariant _AnimatedPresenceRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.present == widget.present &&
        oldWidget.total == widget.total) {
      return;
    }
    _from = _from + (_to - _from) * _curve.value;
    _to = _target;
    _controller
      ..reset()
      ..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final presentColor =
        widget.isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A);
    final totalColor =
        widget.isDark ? const Color(0xFF38BDF8) : const Color(0xFF0891B2);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxH = constraints.maxHeight;
        final maxW = constraints.maxWidth;
        if (maxH <= 0 || maxW <= 0) return const SizedBox.shrink();

        final textH = widget.compact ? 15.0 : 18.0;
        final gap = widget.compact ? 4.0 : 6.0;
        final reservedForText = textH + gap;
        final availableForRing = (maxH - reservedForText).clamp(24.0, maxH);
        final ringSide = math.min(maxW, availableForRing).clamp(24.0, 130.0);

        return AnimatedBuilder(
          animation: _curve,
          builder: (context, child) {
            final t = _curve.value;
            final animated = (_from + (_to - _from) * t).clamp(0.0, 100.0);
            final shown = animated <= 0 ? 0 : animated.floor().clamp(0, 100);

            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: ringSide,
                    height: ringSide,
                    child: CustomPaint(
                      painter: _PresenceRingPainter(
                        progress: animated / 100,
                        color: widget.accent,
                        track: widget.track,
                      ),
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '$shown%',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: widget.compact ? 16 : 22,
                              height: 1,
                              fontWeight: FontWeight.w800,
                              color: widget.accent,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(height: gap),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: RichText(
                      textDirection: TextDirection.rtl,
                      text: TextSpan(
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: widget.compact ? 11 : 13,
                          fontWeight: FontWeight.w800,
                          height: 1.1,
                        ),
                        children: [
                          TextSpan(
                            text: '${widget.present}',
                            style: TextStyle(
                              color: presentColor,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          TextSpan(
                            text: ' من ',
                            style: TextStyle(
                              color: widget.muted,
                              fontWeight: FontWeight.w700,
                              fontSize: widget.compact ? 10 : 12,
                            ),
                          ),
                          TextSpan(
                            text: '${widget.total}',
                            style: TextStyle(
                              color: totalColor,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _PresenceRingPainter extends CustomPainter {
  const _PresenceRingPainter({
    required this.progress,
    required this.color,
    required this.track,
  });

  final double progress;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rawSide = size.width < size.height ? size.width : size.height;
    if (rawSide <= 0) return;
    final side = rawSide * 0.96;
    final stroke = (side * 0.16).clamp(9.0, 20.0);
    final radius = (side - stroke) / 2;
    final center = Offset(size.width / 2, size.height / 2);
    final rect = Rect.fromCircle(center: center, radius: radius);
    final trackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    final arcPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, 0, math.pi * 2, false, trackPaint);
    final sweep = progress.clamp(0.0, 1.0) * math.pi * 2;
    if (sweep <= 0) return;
    canvas.drawArc(rect, -math.pi / 2, sweep, false, arcPaint);
  }

  @override
  bool shouldRepaint(covariant _PresenceRingPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.color != color ||
        oldDelegate.track != track;
  }
}

class _AbsenceSlice {
  const _AbsenceSlice(this.label, this.count);

  final String label;
  final int count;
}

List<_AbsenceSlice> _absenceSlices(List<_Person> people, int totalOut) {
  if (people.isEmpty) {
    if (totalOut <= 0) return const [];
    return [_AbsenceSlice('خارج', totalOut)];
  }
  final counts = <String, int>{};
  for (final person in people) {
    final label =
        person.absenceType.trim().isEmpty ? 'خارج' : person.absenceType.trim();
    counts[label] = (counts[label] ?? 0) + 1;
  }
  final slices = [
    for (final entry in counts.entries) _AbsenceSlice(entry.key, entry.value),
  ]..sort((a, b) => b.count.compareTo(a.count));
  return slices;
}

class _OutsidersCard extends StatelessWidget {
  const _OutsidersCard({
    required this.count,
    required this.people,
    required this.isDark,
    required this.selected,
    required this.onTap,
    this.selectedSlice,
    this.onSelectSlice,
  });

  final int count;
  final List<_Person> people;
  final bool isDark;
  final bool selected;
  final VoidCallback onTap;
  final String? selectedSlice;
  final ValueChanged<String>? onSelectSlice;

  static const _colors = [
    Color(0xFF2563EB),
    Color(0xFF22C55E),
    Color(0xFF7C3AED),
    Color(0xFFF97316),
    Color(0xFF38BDF8),
    Color(0xFFEC4899),
    Color(0xFF14B8A6),
    Color(0xFFEAB308),
  ];

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFFDC2626);
    final titleColor = isDark ? Colors.white : const Color(0xFF0F2744);
    final muted = isDark ? Colors.white70 : const Color(0xFF64748B);
    final slices = _absenceSlices(people, count);

    return _InsightShell(
      isDark: isDark,
      accent: accent,
      background: const Color(0xFFFFF5F5),
      selected: selected,
      onTap: onTap,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxHeight < 120;
          return Padding(
            padding:
                EdgeInsets.fromLTRB(10, compact ? 6 : 8, 10, compact ? 6 : 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  textDirection: TextDirection.rtl,
                  children: [
                    Icon(
                      Icons.output_rounded,
                      size: compact ? 16 : 20,
                      color: accent,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'تمام الخوارج',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: compact ? 13 : 16,
                          height: 1.1,
                          fontWeight: FontWeight.w800,
                          color: titleColor,
                        ),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: compact ? 4 : 8),
                Expanded(
                  child: slices.isEmpty
                      ? Center(
                          child: Text(
                            'لا يوجد خوارج',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: muted,
                            ),
                          ),
                        )
                      : Row(
                          textDirection: TextDirection.rtl,
                          children: [
                            Expanded(
                              flex: 3,
                              child: _AbsenceLegend(
                                slices: slices,
                                colors: _colors,
                                isDark: isDark,
                                selectedSlice: selectedSlice,
                                onSelectSlice: onSelectSlice,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 2,
                              child: _AbsenceDonut(
                                count: count,
                                slices: slices,
                                colors: _colors,
                                isDark: isDark,
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _AbsenceDonut extends StatelessWidget {
  const _AbsenceDonut({
    required this.count,
    required this.slices,
    required this.colors,
    required this.isDark,
  });

  final int count;
  final List<_AbsenceSlice> slices;
  final List<Color> colors;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final total = slices.fold<int>(0, (sum, slice) => sum + slice.count);
    final centerColor = isDark ? Colors.white : const Color(0xFF0F2744);
    final captionColor = isDark ? Colors.white70 : const Color(0xFF64748B);
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = constraints.maxWidth < constraints.maxHeight
            ? constraints.maxWidth
            : constraints.maxHeight;
        final numberSize = (side * 0.22).clamp(14.0, 26.0);
        return Center(
          child: SizedBox(
            width: side,
            height: side,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color:
                    isDark ? const Color(0xFF0C2836) : const Color(0xFFF8FAFC),
                border: Border.all(
                  color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                ),
              ),
              child: Padding(
                padding: EdgeInsets.all(side * 0.08),
                child: CustomPaint(
                  painter: _AbsenceDonutPainter(
                    slices: slices,
                    colors: colors,
                    total: total,
                    track: isDark
                        ? Colors.white.withValues(alpha: 0.12)
                        : const Color(0xFFE2E8F0),
                  ),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$count',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: numberSize,
                              height: 1,
                              fontWeight: FontWeight.w800,
                              color: centerColor,
                            ),
                          ),
                          Text(
                            'خارج',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: numberSize * 0.42,
                              fontWeight: FontWeight.w700,
                              color: captionColor,
                            ),
                          ),
                        ],
                      ),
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

class _AbsenceDonutPainter extends CustomPainter {
  const _AbsenceDonutPainter({
    required this.slices,
    required this.colors,
    required this.total,
    required this.track,
  });

  final List<_AbsenceSlice> slices;
  final List<Color> colors;
  final int total;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.width < size.height ? size.width : size.height;
    if (side <= 0 || total <= 0) return;
    final stroke = (side * 0.16).clamp(8.0, 18.0);
    final radius = (side - stroke) / 2;
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: radius,
    );
    final trackPaint = Paint()
      ..color = track
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(rect, 0, math.pi * 2, false, trackPaint);

    final positive = slices.where((slice) => slice.count > 0).length;
    final gap = positive > 1 ? 0.08 : 0.0;
    final usable = math.pi * 2 - gap * positive;
    var start = -math.pi / 2;
    for (var i = 0; i < slices.length; i++) {
      if (slices[i].count <= 0) continue;
      final sweep = usable * (slices[i].count / total);
      final paint = Paint()
        ..color = colors[i % colors.length]
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(rect, start, sweep, false, paint);
      start += sweep + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _AbsenceDonutPainter oldDelegate) {
    return oldDelegate.total != total ||
        oldDelegate.track != track ||
        oldDelegate.slices != slices;
  }
}

class _AbsenceLegend extends StatelessWidget {
  const _AbsenceLegend({
    required this.slices,
    required this.colors,
    required this.isDark,
    this.selectedSlice,
    this.onSelectSlice,
  });

  final List<_AbsenceSlice> slices;
  final List<Color> colors;
  final bool isDark;
  final String? selectedSlice;
  final ValueChanged<String>? onSelectSlice;

  @override
  Widget build(BuildContext context) {
    final titleColor = isDark ? Colors.white : const Color(0xFF1E293B);
    const labelSize = 14.5;
    return ListView.separated(
      padding: const EdgeInsets.symmetric(vertical: 2),
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      itemCount: slices.length,
      separatorBuilder: (_, __) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final slice = slices[index];
        final color = colors[index % colors.length];
        final isSelected = selectedSlice == slice.label;

        return Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onSelectSlice != null
                ? () => onSelectSlice!(slice.label)
                : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              decoration: BoxDecoration(
                color: isSelected
                    ? color.withValues(alpha: isDark ? 0.12 : 0.06)
                    : (isDark
                        ? Colors.white.withValues(alpha: 0.04)
                        : const Color(0xFFF8FAFC)),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isSelected
                      ? color.withValues(alpha: isDark ? 0.65 : 0.45)
                      : (isDark ? Colors.white10 : const Color(0xFFE8EEF4)),
                  width: isSelected ? 1.4 : 1.0,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  textDirection: TextDirection.rtl,
                  children: [
                    Container(
                      width: 4,
                      height: labelSize * 1.35,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        slice.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: labelSize,
                          fontWeight:
                              isSelected ? FontWeight.w800 : FontWeight.w700,
                          height: 1.2,
                          color: titleColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: isDark ? 0.22 : 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        child: Text(
                          '${slice.count}',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: labelSize,
                            fontWeight: FontWeight.w800,
                            color: color,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PresenceCardSkeleton extends StatelessWidget {
  const _PresenceCardSkeleton({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return _InsightShell(
      isDark: isDark,
      accent: const Color(0xFF16A34A),
      background: Colors.white,
      solidBorder: true,
      selected: false,
      onTap: () {},
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: _StrengthShimmer.block(
                isDark: isDark,
                width: 96,
                height: 14,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final rawSide = constraints.maxWidth < constraints.maxHeight
                      ? constraints.maxWidth
                      : constraints.maxHeight;
                  final side = rawSide * 0.78;
                  return Center(
                    child: _StrengthShimmer.block(
                      isDark: isDark,
                      width: side,
                      height: side,
                      radius: side / 2,
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OutsidersCardSkeleton extends StatelessWidget {
  const _OutsidersCardSkeleton({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return _InsightShell(
      isDark: isDark,
      accent: const Color(0xFFDC2626),
      background: const Color(0xFFFFF5F5),
      selected: false,
      onTap: () {},
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: _StrengthShimmer.block(
                isDark: isDark,
                width: 96,
                height: 14,
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: Row(
                textDirection: TextDirection.rtl,
                children: [
                  Expanded(
                    flex: 3,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < 3; i++) ...[
                          if (i > 0) const SizedBox(height: 6),
                          _StrengthShimmer.block(
                            isDark: isDark,
                            height: 16,
                            radius: 8,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final side =
                            constraints.maxWidth < constraints.maxHeight
                                ? constraints.maxWidth
                                : constraints.maxHeight;
                        return Center(
                          child: _StrengthShimmer.block(
                            isDark: isDark,
                            width: side,
                            height: side,
                            radius: side / 2,
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = isDark ? Colors.white : const Color(0xFF0F2744);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 42,
              color: color.withValues(alpha: 0.7),
            ),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text(
                'إعادة المحاولة',
                style:
                    TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
