import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/view/widgets/document_detail/tab_row.dart';

class DocumentsDetailsTabs extends StatelessWidget {
  final String documentType; // 'sader' or 'wared'
  final int attachmentsCount;
  final bool isArchive;
  /// إظهار تبويب التأشيرات (للقيادة فقط في الوارد غير الأرشيف)
  final bool showTasheratTab;
  /// تاب المؤيدات بعد المرفقات — الصادر حديثاً وأرشيف الصادر.
  final bool showMoaydatTab;
  final int moaydatCount;
  /// تظهر علامة صح بجانب «بيانات المكاتبة» إذا كان على الوارد قرار قائد أو رأي نائب.
  final bool showInfoDecisionIcon;
  /// عدد مكاتبات الإيماء — يظهر كعداد (badge) بجوار اسم التبويب إذا كان أكبر من 0.
  final int relatedCount;
  /// عدد مراحل مسار التوزيع في الوارد — يظهر كعداد بجوار اسم التبويب إذا كان أكبر من 0.
  final int distributionStepsCount;

  const DocumentsDetailsTabs({
    super.key,
    required this.documentType,
    this.attachmentsCount = 0,
    this.isArchive = false,
    this.showTasheratTab = true,
    this.showInfoDecisionIcon = false,
    this.showMoaydatTab = false,
    this.moaydatCount = 0,
    this.relatedCount = 0,
    this.distributionStepsCount = 0,
  });

  static int resolveTabCount({
    required String documentType,
    bool isArchive = false,
    bool showTasheratTab = true,
    bool showMoaydatTab = false,
  }) {
    if (documentType == 'sader') {
      return showMoaydatTab ? 6 : 5;
    }
    final showTasherat = !isArchive && showTasheratTab;
    return showTasherat ? 7 : 6;
  }

  int get _tabCount => resolveTabCount(
        documentType: documentType,
        isArchive: isArchive,
        showTasheratTab: showTasheratTab,
        showMoaydatTab: showMoaydatTab,
      );

  List<Widget> _buildTabs() {
    if (documentType == 'sader') {
      return [
        const TabRow(
          icon: Icons.description_outlined,
          selectedIcon: Icons.description,
          label: 'المكاتبة',
        ),
        TabRow(
          icon: Icons.info_outline,
          selectedIcon: Icons.info,
          label: 'بيانات المكاتبة',
          showCheckIcon: showInfoDecisionIcon,
        ),
        TabRow(
          icon: Icons.attach_file_outlined,
          selectedIcon: Icons.attach_file,
          label: 'المرفقات',
          badgeCount: attachmentsCount,
        ),
        if (showMoaydatTab)
          TabRow(
            key: ValueKey('moaydat-$moaydatCount'),
            icon: Icons.topic_outlined,
            selectedIcon: Icons.topic,
            label: 'المؤيدات',
            badgeCount: moaydatCount,
          ),
        const TabRow(
          icon: Icons.schedule_outlined,
          selectedIcon: Icons.schedule,
          label: 'المخطط الزمني',
        ),
        TabRow(
          key: ValueKey('related-$relatedCount'),
          icon: Icons.reply_outlined,
          selectedIcon: Icons.reply,
          label: 'إيماءً',
          badgeCount: relatedCount,
        ),
      ];
    }

    return [
      const TabRow(
        icon: Icons.description_outlined,
        selectedIcon: Icons.description,
        label: 'المكاتبة',
      ),
      TabRow(
        icon: Icons.info_outline,
        selectedIcon: Icons.info,
        label: 'بيانات المكاتبة',
        showCheckIcon: showInfoDecisionIcon,
      ),
      TabRow(
        icon: Icons.attach_file_outlined,
        selectedIcon: Icons.attach_file,
        label: 'المرفقات',
        badgeCount: attachmentsCount,
      ),
      TabRow(
        key: ValueKey('related-$relatedCount'),
        icon: Icons.reply_outlined,
        selectedIcon: Icons.reply,
        label: 'إيماءً',
        badgeCount: relatedCount,
      ),
      TabRow(
        key: ValueKey('distribution-path-$distributionStepsCount'),
        icon: Icons.alt_route_outlined,
        selectedIcon: Icons.alt_route_rounded,
        label: 'مسار التوزيع',
        badgeCount: distributionStepsCount,
      ),
      const TabRow(
        icon: Icons.account_tree_outlined,
        selectedIcon: Icons.account_tree,
        label: 'التوزيعات',
      ),
      if (!isArchive && showTasheratTab)
        const TabRow(
          icon: Icons.note_alt_outlined,
          selectedIcon: Icons.note_alt,
          label: 'التأشيرات',
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final tabWidth = width / _tabCount;
        final compact = tabWidth < 150;
        final tight = tabWidth < 118;
        final selectedSize = tight ? 14.0 : compact ? 16.0 : 17.0;
        final unselectedSize = tight ? 13.0 : compact ? 15.0 : 16.0;
        final horizontalPad = tight ? 2.0 : compact ? 4.0 : 6.0;

        return Container(
          color: isDark ? const Color(0xFF1E3A4A) : AppColor.backgroundColor,
          child: TabBar(
            isScrollable: false,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            labelPadding: EdgeInsets.symmetric(horizontal: horizontalPad),
            indicatorColor: AppColor.secondaryColor,
            labelColor: isDark ? Colors.white : AppColor.primaryColor,
            unselectedLabelColor: isDark ? Colors.white60 : Colors.grey,
            indicatorWeight: 4,
            labelStyle: TextStyle(
              fontWeight: FontWeight.bold,
              color: isDark ? Colors.white : AppColor.primaryColor,
              fontSize: selectedSize,
            ),
            unselectedLabelStyle: TextStyle(
              fontWeight: FontWeight.normal,
              color: isDark ? Colors.white60 : Colors.grey,
              fontSize: unselectedSize,
            ),
            tabs: _buildTabs(),
          ),
        );
      },
    );
  }
}
