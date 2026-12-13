import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/core/constant/app_version.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

/// شاشة «حول التطبيق» — عرض رقم الإصدار وقائمة المميزات والإصلاحات.
class AboutAppPage extends StatefulWidget {
  /// عند التمرير يحدد عرض تحديثات القيادة (المدير/النائب) أو باقي المستخدمين؛
  /// وعند تركه فارغاً يُقرأ تلقائياً من [MainPageController.isLeadership].
  final bool? isLeadership;

  const AboutAppPage({super.key, this.isLeadership});

  /// عدد التحديثات الجديدة المعروضة داخل صفحة «حول التطبيق» (إجمالي القيادة).
  static int get updatesCount => updatesCountFor(isLeadership: true);

  /// عدد التحديثات الظاهرة حسب فئة المستخدم (المدير/النائب مقابل باقي المستخدمين).
  static int updatesCountFor({required bool isLeadership}) =>
      _AboutAppPageState._entriesFor(isLeadership: isLeadership).length;

  /// تاريخ أحدث تحديث معروض في رأس صفحة «حول التطبيق».
  static const String latestUpdateDate = '2026/12/8';

  /// صياغة عدد التحديثات باللغة العربية السليمة.
  static String formatUpdatesCount(int count) {
    if (count <= 0) return '0 تحديثات';
    if (count == 1) return 'تحديث واحد';
    if (count == 2) return 'تحديثين';
    if (count <= 10) return '$count تحديثات';
    return '$count تحديثاً';
  }

  @override
  State<AboutAppPage> createState() => _AboutAppPageState();
}

class _AboutAppPageState extends State<AboutAppPage>
    with TickerProviderStateMixin {
  late final AnimationController _headerController;
  late final Animation<double> _headerFade;
  late final Animation<Offset> _headerSlide;

  late final AnimationController _listController;

  // قائمة المميزات والإصلاحات في الإصدار الحالي
  static final List<_ChangelogEntry> _changelog = [
    _ChangelogEntry(
      type: _EntryType.feature,
      title: 'تاب «ملاحظاتي» في المعلومات العامة',
      description:
          'تاب جديد بعد «الالتزامات» لتدوين ملاحظاتك الخاصة بالنص المنسّق أو بالقلم (متعدد الصفحات) مع الإملاء الصوتي، وبحث وفرز وتثبيت وألوان للكروت. تُحفظ على جهازك بزر «حفظ» وتظهر لك وحدك، وتعمل أونلاين وأوفلاين.',
      icon: Icons.edit_note_rounded,
      accent: Color(0xFF0D91E8),
      audience: _EntryAudience.leadershipOnly,
    ),
    _ChangelogEntry(
      type: _EntryType.feature,
      title: 'التذكير بالتوقيع في الوارد',
      description:
          'إعداد جديد في «الإعدادات» ضمن قسم «الوارد حديثاً». عند تفعيله، وإذا ضغطت «حفظ وإرسال» دون إضافة توقيع سريع، تظهر نافذة «هل تم التوقيع يدويا؟» لتنبيهك قبل الإرسال. وإذا أغلقته فلن يظهر أي تنبيه.',
      icon: Icons.draw_rounded,
      accent: Color(0xFFDC2626),
      audience: _EntryAudience.leadershipOnly,
    ),
    _ChangelogEntry(
      type: _EntryType.feature,
      title: 'أداة الماركر في الوارد والصادر حديثاً',
      description:
          'زر ماركر مستقل في آخر شريط أدوات المكاتبة. عند تفعيله تظهر ألوان التمييز (أصفر وأخضر ووردي وسماوي وبرتقالي وبنفسجي) لتمييز النص على المكاتبة بخط شفاف أسمك، مع إمكانية ضبط السمك. متاح في الوارد حديثاً والصادر حديثاً.',
      icon: Icons.highlight_rounded,
      accent: Color(0xFFFACC15),
    ),
    _ChangelogEntry(
      type: _EntryType.feature,
      title: 'منبّه للملاحظات',
      description:
          'يمكنك إضافة منبّه لأي ملاحظة (مرة واحدة أو يومياً أو في أيام محددة من الأسبوع) باختيار الوقت بعجلة تشبه منبّه الموبايل. يصلك التنبيه بصوت الالتزامات حتى لو كان التطبيق مغلقاً، ويعمل أونلاين وأوفلاين، ويمكن كتم صوته من «الإعدادات».',
      icon: Icons.alarm_rounded,
      accent: Color(0xFFF59E0B),
      audience: _EntryAudience.leadershipOnly,
    ),
    _ChangelogEntry(
      type: _EntryType.improvement,
      title: 'الحفظ التلقائي للتوزيعات في الوارد حديثاً',
      description:
          'بمجرد اختيار أي فرع أو ضابط في تبويب التوزيعات بالوارد حديثاً يتم حفظه تلقائياً، حتى لو لم تضغط على «حفظ».',
      icon: Icons.save_as_rounded,
      accent: Color(0xFF2563EB),
    ),
    _ChangelogEntry(
      type: _EntryType.feature,
      title: 'شاشة وارد الاتجاه والفرع',
      description:
          'إضافة شاشة جديدة باسم «وارد الاتجاه والفرع» لمتابعة المكاتبات الواردة للاتجاه أو الفرع، وتصفيتها حسب حالة التوزيع (وارد جديد، تم التوزيع، كل المكاتبات) مع عدّاد مباشر في القائمة الجانبية.',
      icon: Icons.move_to_inbox_rounded,
      accent: Color(0xFF0891B2),
      audience: _EntryAudience.nonLeadershipOnly,
    ),
    _ChangelogEntry(
      type: _EntryType.feature,
      title: 'مسار التوزيع في الوارد',
      description:
          'إضافة تبويب مستقل لـ «مسار التوزيع» لمتابعة مراحل إرسال وتوجيه المكاتبة، وحالة الاستلام، والإجراء المتخذ وتفاصيله في شاشات الوارد.',
      icon: Icons.alt_route_rounded,
      accent: Color(0xFF0D9488),
    ),
    _ChangelogEntry(
      type: _EntryType.feature,
      title: 'عرض جميع الالتزامات',
      description:
          'إضافة فلتر «جميع الالتزامات» في تبويب الالتزامات لعرض كافة التزامات الوحدة مجمعة.',
      icon: Icons.event_note_rounded,
      accent: Color(0xFF7C3AED),
      audience: _EntryAudience.leadershipOnly,
    ),
    _ChangelogEntry(
      type: _EntryType.feature,
      title: 'تبويب المؤيدات في دورة عمل الصادر',
      description:
          'إضافة تبويب جديد خاص بـ «المؤيدات» في دورة عمل مكاتبات الصادر لعرض المؤيدات المرتبطة بالمكاتبة.',
      icon: Icons.folder_copy_rounded,
      accent: Color(0xFF0284C7),
    ),
    _ChangelogEntry(
      type: _EntryType.feature,
      title: 'تنبيهات الالتزامات (متصل وغير متصل)',
      description:
          'تنبيه القائد بمواعيد الالتزامات قبل موعد الالتزام بـ 24 ساعة وقبله بساعتين، ويعمل التنبيه بانتظام سواء كان التابلت متصلاً بالشبكة أو في وضع عدم الاتصال (أوفلاين).',
      icon: Icons.notifications_active_rounded,
      accent: Color(0xFFEA580C),
      audience: _EntryAudience.leadershipOnly,
    ),
    _ChangelogEntry(
      type: _EntryType.feature,
      title: 'كتم وإلغاء صوت تنبيه الالتزامات',
      description:
          'إمكانية إلغاء أو تفعيل صوت تنبيه الالتزامات بكل سهولة من خلال شاشة الإعدادات.',
      icon: Icons.volume_off_rounded,
      accent: Color(0xFF9333EA),
      audience: _EntryAudience.leadershipOnly,
    ),
    _ChangelogEntry(
      type: _EntryType.feature,
      title: 'عدّاد المؤيدات وإيماءً',
      description:
          'إظهار عدّاد تنبيهي على تاب المؤيدات وتاب إيماءً ليعلم القائد بوجود مؤيدات أو إيماءات مرتبطة بالمكاتبة والانتقال للاطلاع عليها مباشرة.',
      icon: Icons.mark_chat_unread_rounded,
      accent: Color(0xFF16A34A),
    ),
    _ChangelogEntry(
      type: _EntryType.feature,
      title: 'الإعلانات',
      description:
          'إضافة رابط في الإعلانات لخريطة الكيان العسكري، مع عرض الإعلانات النشطة ومعرض تفاعلي لمشاهدة الإعلانات والاحتفاظ بآخر نسخة للعمل بدون اتصال.',
      icon: Icons.campaign_rounded,
      accent: Color(0xFFF97316),
      audience: _EntryAudience.leadershipOnly,
    ),
    _ChangelogEntry(
      type: _EntryType.feature,
      title: 'علامة قرار القائد ورأي النائب',
      description:
          'أيقونة علامة صح بجانب تاب «بيانات المكاتبة» في الوارد عندما يوجد قرار قائد أو رأي نائب، حتى يعرف المستخدم وجودهما من غير فتح التاب.',
      icon: Icons.check_circle_rounded,
      accent: Color(0xFF15803D),
    ),
    _ChangelogEntry(
      type: _EntryType.fix,
      title: 'تحسينات عامة واستقرار الأداء',
      description:
          'معالجة مشاكل الـ Overflow وتوافق الشاشات، وإتاحة الميكروفون مع تنبيه عند عدم الاتصال، وإمكانية إغلاق نافذة التوقيع بالنقر خارجها.',
      icon: Icons.auto_fix_high_rounded,
    ),
  ];

  static List<_ChangelogEntry> _entriesFor({required bool isLeadership}) {
    return _changelog.where((entry) {
      switch (entry.audience) {
        case _EntryAudience.all:
          return true;
        case _EntryAudience.leadershipOnly:
          return isLeadership;
        case _EntryAudience.nonLeadershipOnly:
          return !isLeadership;
      }
    }).toList();
  }

  bool _resolveIsLeadership() {
    if (widget.isLeadership != null) return widget.isLeadership!;
    if (Get.isRegistered<MainPageController>()) {
      return Get.find<MainPageController>().isLeadership;
    }
    return true;
  }

  @override
  void initState() {
    super.initState();

    // Animation for the header section
    _headerController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _headerFade = CurvedAnimation(
      parent: _headerController,
      curve: Curves.easeOut,
    );
    _headerSlide = Tween<Offset>(
      begin: const Offset(0, -0.3),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _headerController,
      curve: Curves.easeOutCubic,
    ));

    // Animation for the list items (staggered)
    final initialEntriesCount =
        _entriesFor(isLeadership: _resolveIsLeadership()).length;
    _listController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 400 + (initialEntriesCount * 80)),
    );

    // Start animations
    _headerController.forward();
    Future.delayed(const Duration(milliseconds: 350), () {
      if (mounted) _listController.forward();
    });
  }

  @override
  void dispose() {
    _headerController.dispose();
    _listController.dispose();
    super.dispose();
  }

  Animation<double> _itemAnimation(int index, int totalCount) {
    final step = totalCount == 0 ? 0.1 : (0.75 / totalCount);
    final start = (index * step).clamp(0.0, 0.85);
    final end = (start + 0.25).clamp(0.0, 1.0);
    return CurvedAnimation(
      parent: _listController,
      curve: Interval(start, end, curve: Curves.easeOutCubic),
    );
  }

  @override
  Widget build(BuildContext context) {
    final visibleEntries = _entriesFor(isLeadership: _resolveIsLeadership());
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF0D1B2A) : const Color(0xFFF5F7FA);
    final cardColor = isDark ? const Color(0xFF1B2D44) : Colors.white;
    final headerGradient = isDark
        ? const [Color(0xFF03416A), Color(0xFF0A2540)]
        : const [Color(0xFF03416A), Color(0xFF02A0C7)];
    final primaryText = isDark ? Colors.white : const Color(0xFF1A1A2E);
    final secondaryText = isDark ? Colors.white70 : const Color(0xFF555770);
    final borderColor =
        isDark ? const Color(0xFF2A4559) : const Color(0xFFE2E8F0);

    return Scaffold(
      backgroundColor: bgColor,
      body: SafeArea(
        child: Column(
          children: [
            // ─── HEADER ───
            SlideTransition(
              position: _headerSlide,
              child: FadeTransition(
                opacity: _headerFade,
                child: Container(
                  width: double.infinity,
                  margin:
                      const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: headerGradient,
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF03416A).withValues(alpha: 0.35),
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final rightInfo = Padding(
                        padding: const EdgeInsetsDirectional.only(start: 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'حول التطبيق',
                              style: TextStyle(
                                fontSize: 26,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                letterSpacing: 0.5,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'أرشيف القائد الإلكتروني',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w500,
                                color: Colors.white.withValues(alpha: 0.85),
                              ),
                            ),
                            const SizedBox(height: 16),
                            const _VersionBadge(version: AppVersion.display),
                          ],
                        ),
                      );

                      final latestUpdateCard = _LatestUpdateHeaderCard(
                        date: AboutAppPage.latestUpdateDate,
                        updatesCount: visibleEntries.length,
                        isDark: isDark,
                      );

                      if (constraints.maxWidth < 640) {
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            rightInfo,
                            const SizedBox(height: 18),
                            latestUpdateCard,
                          ],
                        );
                      }

                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(child: rightInfo),
                          const SizedBox(width: 24),
                          Expanded(
                            child: Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 480),
                                child: SizedBox(
                                  width: double.infinity,
                                  child: latestUpdateCard,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),

            // ─── SECTION TITLE ───
            FadeTransition(
              opacity: _headerFade,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 32, vertical: 4),
                child: Row(
                  children: [
                    Container(
                      width: 4,
                      height: 24,
                      decoration: BoxDecoration(
                        color: AppColor.secondaryColor,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'ما الجديد في هذا الإصدار',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: primaryText,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(Icons.auto_awesome, color: Colors.amber, size: 22),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 8),

            // ─── CHANGELOG LIST ───
            Expanded(
              child: ListView.builder(
                physics: const BouncingScrollPhysics(),
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
                itemCount: visibleEntries.length,
                itemBuilder: (context, index) {
                  final entry = visibleEntries[index];
                  final anim = _itemAnimation(index, visibleEntries.length);

                  return AnimatedBuilder(
                    animation: anim,
                    builder: (context, child) {
                      return Transform.translate(
                        offset: Offset(
                          40 * (1 - anim.value),
                          0,
                        ),
                        child: Opacity(
                          opacity: anim.value,
                          child: child,
                        ),
                      );
                    },
                    child: _ChangelogCard(
                      entry: entry,
                      index: index,
                      cardColor: cardColor,
                      primaryText: primaryText,
                      secondaryText: secondaryText,
                      borderColor: borderColor,
                      isDark: isDark,
                    ),
                  );
                },
              ),
            ),

            // ─── FOOTER ───
            FadeTransition(
              opacity: _headerFade,
              child: Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                child: Text(
                  'تصميم وتنفيذ • إدارة نظم المعلومات ق.م - مركز إنتاج البرمجيات الرئيسي',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: secondaryText,
                    fontWeight: FontWeight.w500,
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

// ─── DATA MODEL ───

enum _EntryType { feature, improvement, fix }

enum _EntryAudience { all, leadershipOnly, nonLeadershipOnly }

class _ChangelogEntry {
  final _EntryType type;
  final String title;
  final String description;
  final IconData icon;
  final Color? accent;
  final _EntryAudience audience;

  const _ChangelogEntry({
    required this.type,
    required this.title,
    required this.description,
    required this.icon,
    this.accent,
    this.audience = _EntryAudience.all,
  });
}

// ─── LATEST UPDATE HEADER CARD ───

class _LatestUpdateHeaderCard extends StatelessWidget {
  final String date;
  final int updatesCount;
  final bool isDark;

  const _LatestUpdateHeaderCard({
    required this.date,
    required this.updatesCount,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final titleColor = Colors.white;
    final dateColor = Colors.white;
    final subTextColor = Colors.white.withValues(alpha: 0.9);
    final dividerColor = Colors.white.withValues(alpha: 0.25);
    final pillFillColor = Colors.white.withValues(alpha: isDark ? 0.16 : 0.22);
    final pillBorderColor =
        Colors.white.withValues(alpha: isDark ? 0.28 : 0.38);

    return Container(
      key: const Key('about_header_latest_update'),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: pillFillColor,
              shape: BoxShape.circle,
              border: Border.all(color: pillBorderColor, width: 1),
            ),
            child: const Icon(
              Icons.new_releases_rounded,
              color: Colors.white,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: 'تحديث جديد بتاريخ ',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: titleColor,
                          height: 1.35,
                        ),
                      ),
                      TextSpan(
                        text: date,
                        style: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: dateColor,
                          letterSpacing: 0.5,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  height: 1,
                  color: dividerColor,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'ويشمل',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: subTextColor,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: pillFillColor,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: pillBorderColor, width: 1),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.auto_awesome_rounded,
                            color: Colors.white,
                            size: 15,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            AboutAppPage.formatUpdatesCount(updatesCount),
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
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
        ],
      ),
    );
  }
}

// ─── VERSION BADGE ───

class _VersionBadge extends StatelessWidget {
  final String version;
  const _VersionBadge({required this.version});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.35),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.verified_rounded, color: Colors.white, size: 18),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              'الإصدار $version',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: Colors.white,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── CHANGELOG CARD ───

class _ChangelogCard extends StatelessWidget {
  final _ChangelogEntry entry;
  final int index;
  final Color cardColor;
  final Color primaryText;
  final Color secondaryText;
  final Color borderColor;
  final bool isDark;

  const _ChangelogCard({
    required this.entry,
    required this.index,
    required this.cardColor,
    required this.primaryText,
    required this.secondaryText,
    required this.borderColor,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final Color tagColor;
    final String tagLabel;
    final IconData tagIcon;

    switch (entry.type) {
      case _EntryType.feature:
        tagColor = const Color(0xFF10B981); // Emerald
        tagLabel = 'ميزة جديدة';
        tagIcon = Icons.star_rounded;
      case _EntryType.improvement:
        tagColor = const Color(0xFF3B82F6); // Blue
        tagLabel = 'تحسين';
        tagIcon = Icons.trending_up_rounded;
      case _EntryType.fix:
        tagColor = const Color(0xFFF59E0B); // Amber
        tagLabel = 'إصلاح';
        tagIcon = Icons.build_circle_rounded;
    }
    final iconColor = entry.accent ?? tagColor;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.2)
                : Colors.grey.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Icon circle
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: iconColor.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                entry.icon,
                color: iconColor,
                size: 24,
              ),
            ),
            const SizedBox(width: 14),

            // Text content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Tag + Title row
                  Row(
                    children: [
                      // Tag badge
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: tagColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(tagIcon, size: 13, color: tagColor),
                            const SizedBox(width: 4),
                            Text(
                              tagLabel,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: tagColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          entry.title,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: primaryText,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    entry.description,
                    style: TextStyle(
                      fontSize: 13,
                      color: secondaryText,
                      height: 1.5,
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

// ─── ANIMATED BUILDER HELPER ───
// Needed because AnimatedBuilder was renamed from AnimatedWidget
class AnimatedBuilder extends StatelessWidget {
  final Animation<double> animation;
  final Widget Function(BuildContext context, Widget? child) builder;
  final Widget? child;

  const AnimatedBuilder({
    super.key,
    required this.animation,
    required this.builder,
    this.child,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder2(
      animation: animation,
      builder: builder,
      child: child,
    );
  }
}

class AnimatedBuilder2 extends AnimatedWidget {
  final Widget Function(BuildContext context, Widget? child) builder;
  final Widget? child;

  const AnimatedBuilder2({
    super.key,
    required Animation<double> animation,
    required this.builder,
    this.child,
  }) : super(listenable: animation);

  @override
  Widget build(BuildContext context) {
    return builder(context, child);
  }
}
