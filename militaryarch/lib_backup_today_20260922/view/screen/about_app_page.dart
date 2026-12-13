import 'package:flutter/material.dart';
import 'package:newmsdcarcheive/core/constant/app_version.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';

/// شاشة «حول التطبيق» — عرض رقم الإصدار وقائمة المميزات والإصلاحات.
class AboutAppPage extends StatefulWidget {
  const AboutAppPage({super.key});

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
      title: 'التأشيرة بالقلم',
      description:
          'عند كتابة القائد تأشيرة بالقلم على الجهاز، يتم إرسال كلمة «تأشيرة» في قرار القائد.',
      icon: Icons.draw_rounded,
    ),
    _ChangelogEntry(
      type: _EntryType.feature,
      title: 'الدليل الإرشادي',
      description:
          'جولة تعليمية ترشد المستخدم خطوة بخطوة داخل شاشات الوارد والصادر وتفاصيل المكاتبة للتعرف على كامل الأدوات والوظائف، مع زر مخصص لتشغيل الدليل في أي وقت.',
      icon: Icons.tour_rounded,
    ),
    _ChangelogEntry(
      type: _EntryType.feature,
      title: 'تذكرني',
      description:
          'عند تسجيل الخروج يتم حفظ اسم المستخدم وكلمة المرور تلقائياً، بحيث لا يحتاج لإعادة كتابتهما عند تسجيل الدخول مرة أخرى.',
      icon: Icons.lock_person_rounded,
    ),
    _ChangelogEntry(
      type: _EntryType.improvement,
      title: 'شريط حالة الاتصال',
      description:
          'تم نقل مؤشر حالة الاتصال (متصل / غير متصل) إلى شريط علوي واضح وبارز ليسهل على المستخدم معرفة حالة الاتصال في أي وقت.',
      icon: Icons.wifi_tethering_rounded,
    ),
    _ChangelogEntry(
      type: _EntryType.feature,
      title: 'بيانات المستخدم في القائمة الجانبية',
      description:
          'إضافة اسم ورتبة ووظيفة المستخدم الحالي مع صورته ومؤشر الاتصال داخل القائمة الجانبية.',
      icon: Icons.person_pin_rounded,
    ),
    _ChangelogEntry(
      type: _EntryType.feature,
      title: 'تطوير شاشة التوقيعات',
      description:
          'إعادة تصميم شاشة التوقيعات  مع تقسيم أفقي (توقيعات محفوظة + لوحة رسم)، وإضافة خيار إرفاق تاريخ اليوم داخل لوحة الرسم ونافذة تأكيد حذف محسّنة.',
      icon: Icons.gesture_rounded,
    ),
    _ChangelogEntry(
      type: _EntryType.feature,
      title: 'هيكل التحميل التفاعلي',
      description:
          'استبدال مؤشر التحميل التقليدي بهيكل جدول تفاعلي نابض بتأثير ضوئي (Shimmer) متجاوب مع الاتجاه العربي والوضعين الفاتح والداكن.',
      icon: Icons.view_timeline_rounded,
    ),
    _ChangelogEntry(
      type: _EntryType.improvement,
      title: 'توزيع مساحات الأعمدة',
      description:
          'إعادة ضبط وتوزيع مساحات وعناوين جدول المكاتبات بمرونة، وتكييف حجم الخط تلقائياً لمنع أي اقتطاع للأسماء حتى عند تفعيل الحد الأقصى (8 أعمدة).',
      icon: Icons.table_chart_rounded,
    ),
    _ChangelogEntry(
      type: _EntryType.improvement,
      title: 'فلاتر وضع عدم الاتصال',
      description:
          'دمج فلاتر الأوفلاين المتعددة في قائمة منسدلة مدمجة وأنيقة لشاشتي الوارد والصادر لتوفير مساحة مريحة لشريط الأدوات.',
      icon: Icons.filter_list_rounded,
    ),
    _ChangelogEntry(
      type: _EntryType.improvement,
      title: 'التحديث التلقائي لموقف التوزيع والتصديق',
      description:
          'إظهار عمود التوزيع في الوارد والتصديق في الصادر فورياً وتلقائياً بمجرد التحويل لوضع عدم الاتصال (Offline) دون الحاجة لتحديث يدوي.',
      icon: Icons.sync_alt_rounded,
    ),
    _ChangelogEntry(
      type: _EntryType.improvement,
      title: 'التحديث بالسحب للأسفل',
      description:
          'أصبح تحديث قائمة المكاتبات يتم بسحب الشاشة للأسفل (Pull to Refresh) بدلاً من الضغط على زر التحديث.',
      icon: Icons.swipe_down_alt_rounded,
    ),
    _ChangelogEntry(
      type: _EntryType.improvement,
      title: 'زر التكبير في الأدوات',
      description:
          'تم نقل زر تكبير الوضع الرأسي لمعاينة المكاتبة إلى شريط الأدوات ليكون في متناول اليد.',
      icon: Icons.fullscreen_rounded,
    ),
    _ChangelogEntry(
      type: _EntryType.improvement,
      title: 'الإنتقال بين الصفحات',
      description:
          'أصبح التقليب بين صفحات المكاتبة متاحاً من شريط الأدوات مع مؤشر رقم الصفحة الحالية والإجمالية لتجربة تصفح أكثر سلاسة.',
      icon: Icons.swap_horiz_rounded,
    ),
    _ChangelogEntry(
      type: _EntryType.improvement,
      title: 'نظام التنبيهات',
      description:
          'نقل رسائل التنبيه والتوستر لأسفل الشاشة مع تكيف كامل لألوانها وتصميمها تلقائياً وفورياً مع الوضع الداكن أو الفاتح.',
      icon: Icons.notifications_active_rounded,
    ),
    _ChangelogEntry(
      type: _EntryType.fix,
      title: 'تقييد العناصر داخل حدود المستند',
      description:
          'منع خروج التأشيرات أو التوقيعات أو التوزيعات خارج حدود ورقة الـ PDF أثناء السحب والتحريك لضمان ثبات التنسيق ومنع التداخل مع الأدوات.',
      icon: Icons.crop_free_rounded,
    ),
    _ChangelogEntry(
      type: _EntryType.fix,
      title: 'تحسينات عامة واستقرار الأداء',
      description:
          'معالجة مشاكل الـ Overflow وتوافق الشاشات، وإتاحة الميكروفون مع تنبيه عند عدم الاتصال، وإمكانية إغلاق نافذة التوقيع بالنقر خارجها.',
      icon: Icons.auto_fix_high_rounded,
    ),
  ];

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
    _listController = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: 400 + (_changelog.length * 80)),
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

  Animation<double> _itemAnimation(int index) {
    final step = _changelog.isEmpty ? 0.1 : (0.75 / _changelog.length);
    final start = (index * step).clamp(0.0, 0.85);
    final end = (start + 0.25).clamp(0.0, 1.0);
    return CurvedAnimation(
      parent: _listController,
      curve: Interval(start, end, curve: Curves.easeOutCubic),
    );
  }

  @override
  Widget build(BuildContext context) {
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
                  child: Row(
                    children: [
                      // Right side: text
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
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
                            _VersionBadge(version: AppVersion.display),
                          ],
                        ),
                      ),

                      // Left side: icon/logo
                      Container(
                        width: 80,
                        height: 80,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.3),
                            width: 2,
                          ),
                        ),
                        child: const Icon(
                          Icons.info_outline_rounded,
                          color: Colors.white,
                          size: 40,
                        ),
                      ),
                    ],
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
                    Text(
                      'ما الجديد في هذا الإصدار',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: primaryText,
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
                itemCount: _changelog.length,
                itemBuilder: (context, index) {
                  final entry = _changelog[index];
                  final anim = _itemAnimation(index);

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

class _ChangelogEntry {
  final _EntryType type;
  final String title;
  final String description;
  final IconData icon;

  const _ChangelogEntry({
    required this.type,
    required this.title,
    required this.description,
    required this.icon,
  });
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
          Text(
            'الإصدار $version',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Colors.white,
              letterSpacing: 0.3,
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
                color: tagColor.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                entry.icon,
                color: tagColor,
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
