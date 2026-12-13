import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/api/active_ads_store.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:shimmer/shimmer.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

/// شكل صورة الإعلان. الرسم ثابت هنا لحد ما الإعلانات تيجي من endpoint.
enum StatisticsAdArt { city, lounge, banner }

/// صورة أو فيديو داخل إعلان.
class StatisticsAdSlide {
  const StatisticsAdSlide({
    this.title = '',
    this.subtitle = '',
    this.art = StatisticsAdArt.city,
    this.actionLabel,
    this.variant = 0,
    this.imagePath,
    this.videoPath,
    this.durationSeconds,
  });

  final String title;
  final String subtitle;
  final StatisticsAdArt art;
  final String? actionLabel;
  final int variant;
  final String? imagePath;
  final String? videoPath;
  final int? durationSeconds;

  /// وصف الإعلان لو كان لينك يفتح في المتصفح بدل العرض المكبر.
  bool get opensExternalLink =>
      subtitle.trim().toLowerCase().startsWith('https://');
}

/// إعلان يحتوي على شريحة أو عدة شرائح.
class StatisticsAd {
  const StatisticsAd({
    required this.slides,
    this.tag,
    this.id,
    this.durationSeconds,
  });

  final List<StatisticsAdSlide> slides;
  final String? tag;
  final int? id;
  final int? durationSeconds;
}

/// أداة مساعدة ذكية لعرض الصور سواء كانت Asset محلي أو ملف مخزن من الـ API
Widget buildAdImage(
  String path, {
  BoxFit fit = BoxFit.cover,
  double? width,
  double? height,
  Widget Function(BuildContext, Object, StackTrace?)? errorBuilder,
}) {
  if (path.startsWith('assets/')) {
    return Image.asset(
      path,
      fit: fit,
      width: width,
      height: height,
      errorBuilder: errorBuilder,
    );
  }
  final file = File(path);
  if (file.existsSync()) {
    return Image.file(
      file,
      fit: fit,
      width: width,
      height: height,
      errorBuilder: errorBuilder,
    );
  }
  return Image.asset(
    path,
    fit: fit,
    width: width,
    height: height,
    errorBuilder: errorBuilder,
  );
}

/// يفتح وصف الإعلان في المتصفح لو كان لينك. يرجع true لو الوصف لينك.
Future<bool> launchAdDescriptionLink(
  BuildContext context,
  String description,
) async {
  final trimmed = description.trim();
  if (!trimmed.toLowerCase().startsWith('https://')) return false;

  final uri = Uri.tryParse(trimmed);
  if (uri == null) return true;

  var opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    opened = false;
  }
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'تعذر فتح الرابط',
          style: TextStyle(fontFamily: 'Cairo'),
        ),
      ),
    );
  }
  return true;
}

const kStaticStatisticsAds = <StatisticsAd>[
  // الإعلان الأول: فيديو الإعلانات
  StatisticsAd(
    tag: 'video',
    slides: [
      StatisticsAdSlide(
        title: 'فيديو تعريفي لمنظومة الأرشيف الإلكتروني',
        subtitle: 'مركز إدارة أعمال التحول الرقمي',
        videoPath: 'assets/ads/ad_video.mp4',
      ),
    ],
  ),
  // الإعلان الثاني: أكتوبر
  StatisticsAd(
    tag: 'october',
    slides: [
      StatisticsAdSlide(
        title: 'نصر أكتوبر المجيد',
        subtitle: 'ذكرى العزة والكرامة والتضحية',
        imagePath: 'assets/ads/october/9.jpg.jpeg',
      ),
      StatisticsAdSlide(
        title: 'احتفالات نصر أكتوبر',
        subtitle: 'تاريخ خالد وبطولات لا تُنسى',
        imagePath:
            'assets/ads/october/WhatsApp Image 2026-10-14 at 2.42.18 AM.jpeg',
      ),
      StatisticsAdSlide(
        title: 'يوبيل النصر',
        subtitle: 'رجال صدقوا ما عاهدوا الله عليه',
        imagePath:
            'assets/ads/october/WhatsApp Image 2026-10-14 at 2.42.33 AM.jpeg',
      ),
      StatisticsAdSlide(
        title: 'درع الوطن وسيفه',
        subtitle: 'القوات المسلحة المصرية',
        imagePath:
            'assets/ads/october/WhatsApp Image 2026-10-14 at 2.42.54 AM.jpeg',
      ),
    ],
  ),
  // الإعلان الثالث: كيان (STM)
  StatisticsAd(
    tag: 'stm',
    slides: [
      StatisticsAdSlide(
        title: 'مشروع مدينة كيان',
        subtitle: 'مجتمع سكني وخدمي متكامل',
        imagePath: 'assets/ads/stm/Kayan_City_01.png',
      ),
      StatisticsAdSlide(
        title: 'مدينة كيان - التصميم المعماري',
        subtitle: 'أحدث الطرز المعمارية والمساحات الخضراء',
        imagePath: 'assets/ads/stm/Kayan_City_02.png',
      ),
      StatisticsAdSlide(
        title: 'مدينة كيان - الخدمات والمرافق',
        subtitle: 'موقع متميز وبنية تحتية راقية',
        imagePath: 'assets/ads/stm/Kayan_City_03.png',
      ),
    ],
  ),
];

/// عمود الإعلانات على يسار الإحصائيات العامة.
class StatisticsAdsRail extends StatelessWidget {
  const StatisticsAdsRail({super.key, this.ads});

  final List<StatisticsAd>? ads;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final isLoading = ActiveAdsStore.isLoading.value && ActiveAdsStore.activeAds.isEmpty;
      final showShimmer = isLoading ||
          (!ActiveAdsStore.hasLoadedOnce.value && ActiveAdsStore.activeAds.isEmpty);
      final effectiveAds = ads ?? ActiveAdsStore.currentAds;
      final isDark = Theme.of(context).brightness == Brightness.dark;
      final panelColor =
          isDark ? const Color(0xFF0A4554) : const Color(0xFFD7F0F7);
      final panelBorder =
          isDark ? const Color(0xFF3EC6E0) : AppColor.secondaryColor;
      final titleBackground = isDark
          ? AppColor.secondaryColor.withValues(alpha: 0.42)
          : AppColor.secondaryColor;
      final titleColor = Colors.white;
      final iconColor = isDark ? const Color(0xFF38BDF8) : Colors.white;

      return Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: panelColor,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: panelBorder,
            width: 1.4,
          ),
          boxShadow: [
            BoxShadow(
              color: AppColor.secondaryColor.withValues(
                alpha: isDark ? 0.16 : 0.18,
              ),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
              color: titleBackground,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: Row(
                    children: [
                      Icon(
                        Icons.campaign_outlined,
                        color: iconColor,
                        size: 22,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'الإعلانات',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: titleColor,
                        ),
                      ),
                      const Spacer(),
                      if (showShimmer)
                        Shimmer.fromColors(
                          baseColor: isDark
                              ? Colors.white.withValues(alpha: 0.15)
                              : Colors.white.withValues(alpha: 0.5),
                          highlightColor: isDark
                              ? const Color(0xFF3EC6E0).withValues(alpha: 0.4)
                              : Colors.white,
                          child: Container(
                            width: 26,
                            height: 18,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.12)
                                : Colors.white,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${effectiveAds.length}',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: isDark
                                  ? Colors.white
                                  : AppColor.secondaryColor,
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
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                child: showShimmer
                    ? _AdsRailShimmer(isDark: isDark)
                    : effectiveAds.isEmpty
                        ? _buildEmptyState(isDark)
                        : LayoutBuilder(
                            builder: (context, constraints) {
                              const gap = 12.0;
                              const visibleCount = 2;
                              final slots = effectiveAds.length < visibleCount
                                  ? effectiveAds.length
                                  : visibleCount;
                              final slotHeight =
                                  (constraints.maxHeight - gap * (slots - 1)) / slots;
                              return ListView.separated(
                                primary: false,
                                padding: EdgeInsets.zero,
                                physics: const ClampingScrollPhysics(),
                                itemCount: effectiveAds.length,
                                separatorBuilder: (context, index) =>
                                    const SizedBox(height: gap),
                                itemBuilder: (context, index) => _AdCarousel(
                                  allAds: effectiveAds,
                                  adIndex: index,
                                  height: slotHeight,
                                ),
                              );
                            },
                          ),
              ),
            ),
          ],
        ),
      );
    });
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.campaign_outlined,
              size: 40,
              color: isDark
                  ? Colors.white.withValues(alpha: 0.35)
                  : AppColor.secondaryColor.withValues(alpha: 0.4),
            ),
            const SizedBox(height: 10),
            Text(
              'لا توجد إعلانات نشطة حالياً',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// هيكل التحميل (Shimmer Effect) لشكل الإعلانات (فيديو بالأعلى + إعلاني صور بالأسفل)
class _AdsRailShimmer extends StatelessWidget {
  const _AdsRailShimmer({required this.isDark});

  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final baseColor =
        isDark ? const Color(0xFF133E4D) : const Color(0xFFBCE1EC);
    final highlightColor =
        isDark ? const Color(0xFF286277) : const Color(0xFFE8F6FA);

    return LayoutBuilder(
      builder: (context, constraints) {
        final totalHeight = constraints.maxHeight;
        const gap = 10.0;
        final videoHeight = (totalHeight * 0.46).clamp(110.0, 240.0);
        final remainingHeight = totalHeight - videoHeight - gap;
        final imageCardHeight = ((remainingHeight - gap) / 2).clamp(60.0, 130.0);

        return Shimmer.fromColors(
          baseColor: baseColor,
          highlightColor: highlightColor,
          period: const Duration(milliseconds: 1400),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. هيكل بطاقة فيديو الإعلانات بالأعلى
              Container(
                height: videoHeight,
                decoration: BoxDecoration(
                  color: baseColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: highlightColor.withValues(alpha: 0.3),
                    width: 1.2,
                  ),
                ),
                child: Stack(
                  children: [
                    // زر تشغيل الفيديو في المنتصف
                    Center(
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: highlightColor.withValues(alpha: 0.45),
                        ),
                        child: Icon(
                          Icons.play_arrow_rounded,
                          color: isDark ? Colors.white38 : Colors.white70,
                          size: 28,
                        ),
                      ),
                    ),
                    // شريط العنوان والمحتوى بالأسفل
                    Positioned(
                      left: 12,
                      right: 12,
                      bottom: 12,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Container(
                            height: 12,
                            width: 140,
                            decoration: BoxDecoration(
                              color: highlightColor.withValues(alpha: 0.7),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            height: 9,
                            width: 90,
                            decoration: BoxDecoration(
                              color: highlightColor.withValues(alpha: 0.5),
                              borderRadius: BorderRadius.circular(5),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: gap),
              // 2. هيكل بطاقة إعلان الصورة الأولى بالأسفل
              Expanded(
                child: Container(
                  height: imageCardHeight,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: baseColor,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: highlightColor.withValues(alpha: 0.25),
                      width: 1.0,
                    ),
                  ),
                  child: Row(
                    textDirection: TextDirection.rtl,
                    children: [
                      Container(
                        width: 50,
                        height: double.infinity,
                        decoration: BoxDecoration(
                          color: highlightColor.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.image_outlined,
                          color: isDark ? Colors.white30 : Colors.white60,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              height: 11,
                              width: double.infinity,
                              decoration: BoxDecoration(
                                color: highlightColor.withValues(alpha: 0.7),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              height: 9,
                              width: 75,
                              decoration: BoxDecoration(
                                color: highlightColor.withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(5),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: gap),
              // 3. هيكل بطاقة إعلان الصورة الثانية بالأسفل
              Expanded(
                child: Container(
                  height: imageCardHeight,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: baseColor,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: highlightColor.withValues(alpha: 0.25),
                      width: 1.0,
                    ),
                  ),
                  child: Row(
                    textDirection: TextDirection.rtl,
                    children: [
                      Container(
                        width: 50,
                        height: double.infinity,
                        decoration: BoxDecoration(
                          color: highlightColor.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.photo_outlined,
                          color: isDark ? Colors.white30 : Colors.white60,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              height: 11,
                              width: double.infinity,
                              decoration: BoxDecoration(
                                color: highlightColor.withValues(alpha: 0.7),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Container(
                              height: 9,
                              width: 90,
                              decoration: BoxDecoration(
                                color: highlightColor.withValues(alpha: 0.45),
                                borderRadius: BorderRadius.circular(5),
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
        );
      },
    );
  }
}

class _AdCarousel extends StatefulWidget {
  const _AdCarousel({
    required this.allAds,
    required this.adIndex,
    this.height,
  });

  final List<StatisticsAd> allAds;
  final int adIndex;
  final double? height;

  @override
  State<_AdCarousel> createState() => _AdCarouselState();
}

class _AdCarouselState extends State<_AdCarousel> {
  final PageController _pageController = PageController();
  int _page = 0;
  Timer? _timer;

  StatisticsAd get _ad => widget.allAds[widget.adIndex];

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    if (_ad.slides.length > 1) {
      final seconds = (_ad.durationSeconds != null && _ad.durationSeconds! > 0)
          ? _ad.durationSeconds!
          : 4;
      _timer = Timer.periodic(Duration(seconds: seconds), (_) {
        if (!mounted || !_pageController.hasClients) return;
        final next = (_page + 1) % _ad.slides.length;
        _pageController.animateToPage(
          next,
          duration: const Duration(milliseconds: 650),
          curve: Curves.easeInOutCubic,
        );
      });
    }
  }

  void _onHover(bool hovering) {
    if (hovering) {
      _timer?.cancel();
    } else {
      _startTimer();
    }
  }

  Future<void> _handleAdTap(int slideIndex) async {
    final openedLink = await launchAdDescriptionLink(
      context,
      _ad.slides[slideIndex].subtitle,
    );
    if (!openedLink) {
      await _openGalleryDialog(slideIndex);
    }
  }

  Future<void> _openGalleryDialog(int slideIndex) async {
    _timer?.cancel();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    await showDialog(
      context: context,
      barrierDismissible: true,
      barrierColor: isDark
          ? Colors.black.withValues(alpha: 0.75)
          : Colors.black.withValues(alpha: 0.40),
      builder: (ctx) => AdsGalleryDialog(
        ads: widget.allAds,
        initialAdIndex: widget.adIndex,
        initialSlideIndex: slideIndex,
      ),
    );
    if (mounted) {
      _startTimer();
    }
  }

  @override
  void didUpdateWidget(covariant _AdCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.allAds != widget.allAds ||
        oldWidget.adIndex != widget.adIndex) {
      _startTimer();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final slides = _ad.slides;
    if (slides.isEmpty) return const SizedBox.shrink();
    final multi = slides.length > 1;
    final bounded = widget.height;

    return SizedBox(
      height: bounded,
      child: MouseRegion(
        onEnter: (_) => _onHover(true),
        onExit: (_) => _onHover(false),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            fit: StackFit.expand,
            children: [
              PageView.builder(
                controller: _pageController,
                itemCount: slides.length,
                onPageChanged: (index) => setState(() => _page = index),
                itemBuilder: (context, index) => _AdCard(
                  slide: slides[index],
                  allAds: widget.allAds,
                  adIndex: widget.adIndex,
                  slideIndex: index,
                  onTap: () => _handleAdTap(index),
                ),
              ),
              if (multi)
                Positioned(
                  bottom: 8,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.40),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: _AdDots(count: slides.length, active: _page),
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

class _AdDots extends StatelessWidget {
  const _AdDots({required this.count, required this.active});

  final int count;
  final int active;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < count; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            width: i == active ? 16 : 6,
            height: 6,
            margin: const EdgeInsets.symmetric(horizontal: 2.5),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(3),
              color: i == active
                  ? Colors.white
                  : Colors.white.withValues(alpha: 0.45),
            ),
          ),
      ],
    );
  }
}

class _AdCard extends StatefulWidget {
  const _AdCard({
    required this.slide,
    required this.allAds,
    required this.adIndex,
    required this.slideIndex,
    required this.onTap,
  });

  final StatisticsAdSlide slide;
  final List<StatisticsAd> allAds;
  final int adIndex;
  final int slideIndex;
  final VoidCallback onTap;

  @override
  State<_AdCard> createState() => _AdCardState();
}

class _AdCardState extends State<_AdCard> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final slide = widget.slide;

    if (slide.videoPath != null) {
      return _AdVideoCard(
        key: ValueKey(slide.videoPath),
        videoPath: slide.videoPath!,
        allAds: widget.allAds,
        adIndex: widget.adIndex,
        slideIndex: widget.slideIndex,
        opensExternalLink: slide.opensExternalLink,
        onTap: widget.onTap,
      );
    }

    if (slide.imagePath != null) {
      return MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _isHovered = true),
        onExit: (_) => setState(() => _isHovered = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            color: const Color(0xFF0A2234),
            child: Stack(
              fit: StackFit.expand,
              children: [
                buildAdImage(
                  slide.imagePath!,
                  fit: BoxFit.cover,
                  width: double.infinity,
                  height: double.infinity,
                  errorBuilder: (context, error, stackTrace) {
                    return const Center(
                      child: Icon(
                        Icons.broken_image_rounded,
                        color: Colors.white38,
                        size: 32,
                      ),
                    );
                  },
                ),
                // Hover expand overlay
                AnimatedOpacity(
                  opacity: _isHovered ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 180),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.20),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.65),
                        ],
                      ),
                    ),
                    child: Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.75),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: const Color(0xFF0284C7),
                            width: 1.1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              slide.opensExternalLink
                                  ? Icons.open_in_new_rounded
                                  : Icons.zoom_in_rounded,
                              color: const Color(0xFF38BDF8),
                              size: 16,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              slide.opensExternalLink
                                  ? 'فتح الرابط'
                                  : 'عرض مكبّر',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final isBanner = slide.art == StatisticsAdArt.banner;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(
                painter: switch (slide.art) {
                  StatisticsAdArt.city =>
                    _CityAdPainter(variant: slide.variant),
                  StatisticsAdArt.lounge => const _LoungeAdPainter(),
                  StatisticsAdArt.banner => const _BannerAdPainter(),
                },
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(16, isBanner ? 12 : 16, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      slide.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: isBanner ? 16 : 18,
                        fontWeight: FontWeight.w800,
                        height: 1.25,
                        color: Colors.white,
                      ),
                    ),
                    if (slide.subtitle.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        slide.subtitle,
                        maxLines: isBanner ? 1 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: isBanner ? 11 : 11.5,
                          fontWeight: FontWeight.w600,
                          height: 1.3,
                          color: Colors.white.withValues(alpha: 0.88),
                        ),
                      ),
                    ],
                    if (slide.actionLabel != null) ...[
                      const SizedBox(height: 10),
                      _AdAction(label: slide.actionLabel!),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// محمل فيديو ذكي يبحث عن مسارات الملف محلياً وعلى ويندوز وأندرويد ويستخرج من assets عند اللزوم
Future<VideoPlayerController> _loadAdVideoController(String videoPath) async {
  // 1. فحص المسار المباشر كملف على القرص (سواء كان مخزن من الـ API أو محلي على أندرويد/ويندوز)
  if (!kIsWeb) {
    try {
      final file = File(videoPath);
      if (file.existsSync() && file.lengthSync() > 0) {
        final ctrl = VideoPlayerController.file(file);
        await ctrl.initialize();
        return ctrl;
      }
    } catch (_) {}
  }

  if (!kIsWeb && Platform.isWindows) {
    // 2. فحص المسارات المحلية المباشرة على ويندوز (Clean absolute file paths)
    final localCandidates = <String>[
      videoPath,
      'assets/ads/ad_video.mp4',
      'assets/ads/WhatsApp Video 2026-10-13 at 3.05.53 PM.mp4',
      '${Directory.current.path}\\${videoPath.replaceAll('/', '\\')}',
      '${Directory.current.path}\\assets\\ads\\ad_video.mp4',
      '${Directory.current.path}\\assets\\ads\\WhatsApp Video 2026-10-13 at 3.05.53 PM.mp4',
    ];

    for (final candidate in localCandidates) {
      try {
        final file = File(candidate);
        if (file.existsSync() && file.lengthSync() > 0) {
          final ctrl = VideoPlayerController.file(file.absolute);
          await ctrl.initialize();
          return ctrl;
        }
      } catch (_) {}
    }

    // 3. محاولة الاستخراج من rootBundle وحفظها كملف مؤقت نظيف بدون مسافات
    for (final assetName in [
      videoPath,
      'assets/ads/ad_video.mp4',
      'assets/ads/WhatsApp Video 2026-10-13 at 3.05.53 PM.mp4',
    ]) {
      try {
        final byteData = await rootBundle.load(assetName);
        final tempFile =
            File('${Directory.systemTemp.path}\\military_ad_video.mp4');
        if (!tempFile.existsSync() ||
            tempFile.lengthSync() != byteData.lengthInBytes) {
          await tempFile.writeAsBytes(
            byteData.buffer.asUint8List(
              byteData.offsetInBytes,
              byteData.lengthInBytes,
            ),
            flush: true,
          );
        }
        final ctrl = VideoPlayerController.file(tempFile);
        await ctrl.initialize();
        return ctrl;
      } catch (_) {}
    }
  }

  // 4. التحميل الافتراضي من asset للمنصات الأخرى (أندرويد / ويب)
  final assetCtrl = VideoPlayerController.asset(videoPath);
  await assetCtrl.initialize();
  return assetCtrl;
}

class _AdVideoCard extends StatefulWidget {
  const _AdVideoCard({
    super.key,
    required this.videoPath,
    required this.allAds,
    required this.adIndex,
    required this.slideIndex,
    required this.opensExternalLink,
    required this.onTap,
  });

  final String videoPath;
  final List<StatisticsAd> allAds;
  final int adIndex;
  final int slideIndex;
  final bool opensExternalLink;
  final VoidCallback onTap;

  @override
  State<_AdVideoCard> createState() => _AdVideoCardState();
}

class _AdVideoCardState extends State<_AdVideoCard> {
  VideoPlayerController? _controller;
  int _loadGeneration = 0;
  bool _initialized = false;
  bool _hasError = false;
  String? _errorMessage;
  bool _isMuted = true;
  bool _isHovered = false;
  bool _isPlaying = false;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  @override
  void didUpdateWidget(covariant _AdVideoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoPath != widget.videoPath) {
      _initController();
    }
  }

  Future<void> _initController() async {
    final generation = ++_loadGeneration;
    final previous = _controller;
    _controller = null;
    _initialized = false;
    if (mounted) {
      setState(() {
        _hasError = false;
        _errorMessage = null;
      });
    }
    try {
      final controller = await _loadAdVideoController(widget.videoPath);
      if (!mounted || generation != _loadGeneration) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(true);
      await controller.setVolume(_isMuted ? 0.0 : 1.0);
      await controller.play();
      controller.addListener(_onVideoStateChanged);
      if (previous != null) {
        previous.removeListener(_onVideoStateChanged);
        await previous.dispose();
      }
      if (!mounted || generation != _loadGeneration) {
        controller.removeListener(_onVideoStateChanged);
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _initialized = true;
        _isPlaying = true;
      });
    } catch (e) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _hasError = true;
        _errorMessage = e.toString();
      });
    }
  }

  void _onVideoStateChanged() {
    final controller = _controller;
    if (!mounted || controller == null) return;
    final playing = controller.value.isPlaying;
    if (playing != _isPlaying) {
      setState(() => _isPlaying = playing);
    }
  }

  void _toggleMute() {
    final controller = _controller;
    if (!_initialized || controller == null) return;
    setState(() {
      _isMuted = !_isMuted;
      controller.setVolume(_isMuted ? 0.0 : 1.0);
    });
  }

  void _togglePlayPause() {
    final controller = _controller;
    if (!_initialized || controller == null) return;
    if (controller.value.isPlaying) {
      controller.pause();
    } else {
      controller.play();
    }
  }

  Future<void> _handleTap() async {
    final controller = _controller;
    if (_initialized && controller != null && controller.value.isPlaying) {
      await controller.pause();
    }
    widget.onTap();
    if (mounted && _initialized) {
      _controller?.play();
    }
  }

  @override
  void dispose() {
    _loadGeneration++;
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      try {
        controller.removeListener(_onVideoStateChanged);
        controller.dispose().ignore();
      } catch (_) {}
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) {
      return Container(
        color: const Color(0xFF0A2234),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Tooltip(
                message: _errorMessage ?? 'تعذر تحميل الفيديو',
                child: const Icon(Icons.videocam_off_rounded,
                    color: Colors.white38, size: 30),
              ),
              const SizedBox(height: 6),
              const Text(
                'تعذر تشغيل الفيديو',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: Colors.white70,
                ),
              ),
              const SizedBox(height: 6),
              InkWell(
                onTap: _initController,
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0284C7).withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFF0284C7),
                      width: 1,
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.refresh_rounded,
                          color: Color(0xFF38BDF8), size: 14),
                      SizedBox(width: 4),
                      Text(
                        'إعادة المحاولة',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final controller = _controller;
    if (!_initialized || controller == null) {
      return Container(
        color: const Color(0xFF0A2234),
        child: const Center(
          child: SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2.2,
              color: Color(0xFF0284C7),
            ),
          ),
        ),
      );
    }

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: _handleTap,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Video Player
              FittedBox(
                fit: BoxFit.cover,
                clipBehavior: Clip.hardEdge,
                child: SizedBox(
                  width: controller.value.size.width,
                  height: controller.value.size.height,
                  child: VideoPlayer(controller),
                ),
              ),

              // Top Badges
              Positioned(
                top: 8,
                right: 8,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.videocam_rounded,
                          color: Color(0xFF38BDF8), size: 14),
                      SizedBox(width: 4),
                      Text(
                        'فيديو',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          height: 1.1,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Fullscreen button top left
              Positioned(
                top: 8,
                left: 8,
                child: Container(
                  padding: const EdgeInsets.all(5),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    widget.opensExternalLink
                        ? Icons.open_in_new_rounded
                        : Icons.fullscreen_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
              ),

              // Center hover preview badge
              AnimatedOpacity(
                opacity: _isHovered ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 180),
                child: Center(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.78),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: const Color(0xFF0284C7),
                        width: 1.2,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          widget.opensExternalLink
                              ? Icons.open_in_new_rounded
                              : Icons.play_arrow_rounded,
                          color: const Color(0xFF38BDF8),
                          size: 20,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          widget.opensExternalLink
                              ? 'فتح الرابط'
                              : 'عرض وتشغيل مكبّر',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Bottom Audio Mute/Unmute Toggle
              Positioned(
                bottom: 8,
                left: 8,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _toggleMute,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _isMuted
                            ? Icons.volume_off_rounded
                            : Icons.volume_up_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                  ),
                ),
              ),

              // Bottom Play/Pause Toggle
              Positioned(
                bottom: 8,
                right: 8,
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _togglePlayPause,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.65),
                        shape: BoxShape.circle,
                      ),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: Icon(
                          _isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                          key: ValueKey<bool>(_isPlaying),
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                    ),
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

/// عنصر المعرض المسطح للتنقل الموحد بين كل الإعلانات.
class _GalleryItem {
  const _GalleryItem({
    required this.ad,
    required this.slide,
    required this.adIndex,
    required this.slideIndex,
    required this.globalIndex,
    required this.categoryName,
    required this.categoryIcon,
    required this.title,
    required this.subtitle,
  });

  final StatisticsAd ad;
  final StatisticsAdSlide slide;
  final int adIndex;
  final int slideIndex;
  final int globalIndex;
  final String categoryName;
  final IconData categoryIcon;
  final String title;
  final String subtitle;
}

List<_GalleryItem> _flattenAds(List<StatisticsAd> ads) {
  final items = <_GalleryItem>[];
  for (var a = 0; a < ads.length; a++) {
    final ad = ads[a];

    for (var s = 0; s < ad.slides.length; s++) {
      final slide = ad.slides[s];
      final isVideo = slide.videoPath != null || ad.tag == 'video';
      final categoryName = isVideo ? 'فيديو إعلاني' : 'إعلان';
      final categoryIcon =
          isVideo ? Icons.smart_display_rounded : Icons.campaign_rounded;

      final rawTitle = slide.title.trim();
      final rawSubtitle = slide.subtitle.trim();

      final String title;
      final String subtitle;

      if (rawTitle.isNotEmpty) {
        title = rawTitle;
        subtitle = (rawSubtitle == rawTitle) ? '' : rawSubtitle;
      } else if (rawSubtitle.isNotEmpty) {
        title = rawSubtitle;
        subtitle = '';
      } else {
        title = 'إعلان ${a + 1}';
        subtitle = '';
      }

      items.add(
        _GalleryItem(
          ad: ad,
          slide: slide,
          adIndex: a,
          slideIndex: s,
          globalIndex: items.length,
          categoryName: categoryName,
          categoryIcon: categoryIcon,
          title: title,
          subtitle: subtitle,
        ),
      );
    }
  }
  return items;
}

/// نافذة منبثقة احترافية مكبرة لعرض وتصفح جميع الإعلانات والفيديو بصورة موحدة.
class AdsGalleryDialog extends StatefulWidget {
  const AdsGalleryDialog({
    super.key,
    required this.ads,
    this.initialAdIndex = 0,
    this.initialSlideIndex = 0,
  });

  final List<StatisticsAd> ads;
  final int initialAdIndex;
  final int initialSlideIndex;

  @override
  State<AdsGalleryDialog> createState() => _AdsGalleryDialogState();
}

class _AdsGalleryDialogState extends State<AdsGalleryDialog> {
  late final List<_GalleryItem> _items;
  late int _currentIndex;
  late final PageController _pageController;
  late final ScrollController _thumbScrollController;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _items = _flattenAds(widget.ads);
    var startIdx = 0;
    for (final item in _items) {
      if (item.adIndex == widget.initialAdIndex &&
          item.slideIndex == widget.initialSlideIndex) {
        startIdx = item.globalIndex;
        break;
      }
    }
    _currentIndex = _items.isEmpty ? 0 : startIdx.clamp(0, _items.length - 1);
    _pageController = PageController(initialPage: _currentIndex);
    _thumbScrollController = ScrollController();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scrollToThumbnail(_currentIndex);
    });
  }

  void _scrollToThumbnail(int index) {
    if (!_thumbScrollController.hasClients) return;
    const itemWidth = 84.0;
    final target = (index * itemWidth) - 160.0;
    final maxScroll = _thumbScrollController.position.maxScrollExtent;
    _thumbScrollController.animateTo(
      target.clamp(0.0, maxScroll),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
    );
  }

  void _goToNext() {
    if (_currentIndex < _items.length - 1) {
      _pageController.animateToPage(
        _currentIndex + 1,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  void _goToPrev() {
    if (_currentIndex > 0) {
      _pageController.animateToPage(
        _currentIndex - 1,
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _pageController.dispose();
    _thumbScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const SizedBox.shrink();
    final currentItem = _items[_currentIndex];
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final size = MediaQuery.sizeOf(context);
    final dialogWidth = min(size.width * 0.92, 1080.0);
    final dialogHeight = min(size.height * 0.90, 740.0);

    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent) {
          if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
            _goToPrev();
            return KeyEventResult.handled;
          } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
            _goToNext();
            return KeyEventResult.handled;
          } else if (event.logicalKey == LogicalKeyboardKey.escape) {
            Navigator.of(context).pop();
            return KeyEventResult.handled;
          }
        }
        return KeyEventResult.ignored;
      },
      child: Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.of(context).pop(),
          child: Center(
            child: GestureDetector(
              onTap: () {},
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: dialogWidth,
                  maxHeight: dialogHeight,
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF071826) : Colors.white,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(
                      color: isDark
                          ? const Color(0xFF0284C7).withValues(alpha: 0.38)
                          : const Color(0xFFCBD5E1),
                      width: 1.3,
                    ),
                    boxShadow: isDark
                        ? [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.75),
                              blurRadius: 40,
                              offset: const Offset(0, 16),
                            ),
                            BoxShadow(
                              color: const Color(0xFF0284C7)
                                  .withValues(alpha: 0.15),
                              blurRadius: 28,
                            ),
                          ]
                        : [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.16),
                              blurRadius: 36,
                              offset: const Offset(0, 14),
                            ),
                            BoxShadow(
                              color:
                                  AppColor.primaryColor.withValues(alpha: 0.08),
                              blurRadius: 20,
                            ),
                          ],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      // 1. Header Bar
                      _buildHeader(currentItem, isDark),

                      // 2. Stage with Navigation Arrows
                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            PageView.builder(
                              controller: _pageController,
                              itemCount: _items.length,
                              onPageChanged: (index) {
                                setState(() => _currentIndex = index);
                                _scrollToThumbnail(index);
                              },
                              itemBuilder: (context, index) {
                                return _GalleryStageItem(
                                  key: ValueKey(
                                      'gallery_${_items[index].globalIndex}'),
                                  item: _items[index],
                                  isActive: index == _currentIndex,
                                  isDark: isDark,
                                );
                              },
                            ),

                            // Navigation arrows (Previous on right, Next on left)
                            if (_currentIndex > 0)
                              Positioned(
                                right: 18,
                                top: 0,
                                bottom: 0,
                                child: Center(
                                  child: _NavArrowButton(
                                    icon: Icons.chevron_left_rounded,
                                    tooltip: 'الإعلان السابق',
                                    onPressed: _goToPrev,
                                    isDark: isDark,
                                  ),
                                ),
                              ),
                            if (_currentIndex < _items.length - 1)
                              Positioned(
                                left: 18,
                                top: 0,
                                bottom: 0,
                                child: Center(
                                  child: _NavArrowButton(
                                    icon: Icons.chevron_right_rounded,
                                    tooltip: 'الإعلان التالي',
                                    onPressed: _goToNext,
                                    isDark: isDark,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),

                      // 3. Thumbnails Strip
                      _buildThumbnailsStrip(isDark),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(_GalleryItem item, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0B2135) : const Color(0xFFF1F5F9),
        border: Border(
          bottom: BorderSide(
            color: isDark ? const Color(0xFF1E3A52) : const Color(0xFFE2E8F0),
            width: 1,
          ),
        ),
      ),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Row(
          children: [
            // Category Badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF0284C7).withValues(alpha: 0.20)
                    : AppColor.primaryColor.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF0284C7).withValues(alpha: 0.40)
                      : AppColor.primaryColor.withValues(alpha: 0.22),
                  width: 1,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    item.categoryIcon,
                    color: isDark
                        ? const Color(0xFF38BDF8)
                        : AppColor.primaryColor,
                    size: 16,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    item.categoryName,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? const Color(0xFFE0F2FE)
                          : AppColor.primaryColor,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),

            // Title & Subtitle
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: isDark ? Colors.white : const Color(0xFF0F2744),
                    ),
                  ),
                  if (item.subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      item.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w500,
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.70)
                            : const Color(0xFF475569),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            // Counter Badge
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isDark ? Colors.white12 : const Color(0xFFCBD5E1),
                  width: 1,
                ),
              ),
              child: Text(
                '${_currentIndex + 1} / ${_items.length}',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white70 : const Color(0xFF334155),
                ),
              ),
            ),
            const SizedBox(width: 12),

            // Close button
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: () => Navigator.of(context).pop(),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : const Color(0xFFE2E8F0),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.close_rounded,
                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                    size: 20,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildThumbnailsStrip(bool isDark) {
    return Container(
      height: 82,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF061421) : const Color(0xFFF1F5F9),
        border: Border(
          top: BorderSide(
            color: isDark ? const Color(0xFF1E3A52) : const Color(0xFFE2E8F0),
            width: 1,
          ),
        ),
      ),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: ListView.separated(
          controller: _thumbScrollController,
          scrollDirection: Axis.horizontal,
          itemCount: _items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, index) {
            final item = _items[index];
            final isSelected = index == _currentIndex;

            return GestureDetector(
              onTap: () {
                _pageController.animateToPage(
                  index,
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.easeInOutCubic,
                );
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                width: 76,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isSelected
                        ? (isDark
                            ? const Color(0xFF38BDF8)
                            : AppColor.primaryColor)
                        : (isDark ? Colors.white24 : const Color(0xFFCBD5E1)),
                    width: isSelected ? 2.2 : 1.0,
                  ),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: isDark
                                ? const Color(0xFF0284C7)
                                    .withValues(alpha: 0.45)
                                : AppColor.primaryColor.withValues(alpha: 0.35),
                            blurRadius: 8,
                            spreadRadius: 1,
                          ),
                        ]
                      : null,
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (item.slide.imagePath != null)
                      buildAdImage(
                        item.slide.imagePath!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Icon(
                          Icons.broken_image_rounded,
                          color:
                              isDark ? Colors.white30 : const Color(0xFF94A3B8),
                          size: 20,
                        ),
                      )
                    else if (item.slide.videoPath != null)
                      Container(
                        color: isDark
                            ? const Color(0xFF0B2538)
                            : const Color(0xFFE2E8F0),
                        child: Center(
                          child: Icon(
                            Icons.play_circle_fill_rounded,
                            color: isDark
                                ? const Color(0xFF38BDF8)
                                : AppColor.primaryColor,
                            size: 28,
                          ),
                        ),
                      )
                    else
                      Container(
                        color: isDark
                            ? const Color(0xFF0B2538)
                            : const Color(0xFFE2E8F0),
                        child: Center(
                          child: Icon(
                            Icons.campaign_rounded,
                            color: isDark
                                ? Colors.white54
                                : AppColor.primaryColor.withValues(alpha: 0.65),
                            size: 22,
                          ),
                        ),
                      ),
                    if (item.slide.videoPath != null)
                      Positioned(
                        bottom: 2,
                        right: 2,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 4, vertical: 1),
                          decoration: BoxDecoration(
                            color: Colors.black87,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'فيديو',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 8,
                              color: Color(0xFF38BDF8),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                    if (!isSelected)
                      Container(
                        color: isDark
                            ? Colors.black.withValues(alpha: 0.35)
                            : Colors.white.withValues(alpha: 0.20),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _NavArrowButton extends StatefulWidget {
  const _NavArrowButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.isDark = true,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final bool isDark;

  @override
  State<_NavArrowButton> createState() => _NavArrowButtonState();
}

class _NavArrowButtonState extends State<_NavArrowButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final Color bgColor;
    final Color borderColor;
    final Color iconColor;
    final List<BoxShadow> shadows;

    if (isDark) {
      bgColor = _hovered
          ? const Color(0xFF0284C7).withValues(alpha: 0.85)
          : Colors.black.withValues(alpha: 0.55);
      borderColor = _hovered ? Colors.white : Colors.white24;
      iconColor = Colors.white;
      shadows = [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.40),
          blurRadius: 8,
        ),
      ];
    } else {
      bgColor = _hovered
          ? AppColor.primaryColor
          : Colors.white.withValues(alpha: 0.92);
      borderColor = _hovered ? AppColor.primaryColor : const Color(0xFFCBD5E1);
      iconColor = _hovered ? Colors.white : const Color(0xFF0F2744);
      shadows = [
        BoxShadow(
          color: _hovered
              ? AppColor.primaryColor.withValues(alpha: 0.35)
              : Colors.black.withValues(alpha: 0.12),
          blurRadius: _hovered ? 10 : 8,
          offset: const Offset(0, 2),
        ),
      ];
    }

    return Tooltip(
      message: widget.tooltip,
      textStyle: const TextStyle(
        fontFamily: 'Cairo',
        fontSize: 12,
        color: Colors.white,
      ),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          onTap: widget.onPressed,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: bgColor,
              shape: BoxShape.circle,
              border: Border.all(
                color: borderColor,
                width: 1.2,
              ),
              boxShadow: shadows,
            ),
            child: Icon(
              widget.icon,
              color: iconColor,
              size: 28,
            ),
          ),
        ),
      ),
    );
  }
}

class _GalleryStageItem extends StatelessWidget {
  const _GalleryStageItem({
    super.key,
    required this.item,
    required this.isActive,
    this.isDark = true,
  });

  final _GalleryItem item;
  final bool isActive;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    if (item.slide.videoPath != null) {
      return _GalleryVideoView(
        videoPath: item.slide.videoPath!,
        isActive: isActive,
        isDark: isDark,
      );
    }

    if (item.slide.imagePath != null) {
      return _GalleryImageView(
        imagePath: item.slide.imagePath!,
        isDark: isDark,
        externalLink:
            item.slide.opensExternalLink ? item.slide.subtitle.trim() : null,
      );
    }

    return _GalleryArtView(
      slide: item.slide,
      isDark: isDark,
    );
  }
}

class _GalleryVideoView extends StatefulWidget {
  const _GalleryVideoView({
    required this.videoPath,
    required this.isActive,
    this.isDark = true,
  });

  final String videoPath;
  final bool isActive;
  final bool isDark;

  @override
  State<_GalleryVideoView> createState() => _GalleryVideoViewState();
}

class _GalleryVideoViewState extends State<_GalleryVideoView> {
  late VideoPlayerController _controller;
  bool _initialized = false;
  bool _hasError = false;
  bool _isPlaying = true;
  bool _isMuted = false;
  bool _showControls = true;
  Timer? _hideControlsTimer;
  double _playbackSpeed = 1.0;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  Future<void> _initController() async {
    setState(() {
      _hasError = false;
    });
    try {
      _controller = await _loadAdVideoController(widget.videoPath);
      await _controller.setLooping(true);
      await _controller.setVolume(1.0);
      if (widget.isActive) {
        await _controller.play();
      }
      _controller.addListener(_videoListener);
      if (mounted) {
        setState(() {
          _initialized = true;
          _isPlaying = widget.isActive;
          _duration = _controller.value.duration;
        });
        _resetHideControlsTimer();
      }
    } catch (_) {
      if (mounted) {
        setState(() => _hasError = true);
      }
    }
  }

  void _videoListener() {
    if (!mounted || !_initialized) return;
    setState(() {
      _position = _controller.value.position;
      _duration = _controller.value.duration;
      _isPlaying = _controller.value.isPlaying;
    });
  }

  void _resetHideControlsTimer() {
    _hideControlsTimer?.cancel();
    if (!_showControls) {
      setState(() => _showControls = true);
    }
    if (_isPlaying) {
      _hideControlsTimer = Timer(const Duration(seconds: 3), () {
        if (mounted && _isPlaying) {
          setState(() => _showControls = false);
        }
      });
    }
  }

  void _togglePlayPause() {
    if (!_initialized) return;
    if (_controller.value.isPlaying) {
      _controller.pause();
      setState(() => _isPlaying = false);
    } else {
      _controller.play();
      setState(() => _isPlaying = true);
    }
    _resetHideControlsTimer();
  }

  void _seekBy(Duration offset) {
    if (!_initialized) return;
    final current = _controller.value.position;
    final target = current + offset;
    final clamped = target < Duration.zero
        ? Duration.zero
        : target > _duration
            ? _duration
            : target;
    _controller.seekTo(clamped);
    _resetHideControlsTimer();
  }

  void _toggleMute() {
    if (!_initialized) return;
    setState(() {
      _isMuted = !_isMuted;
      _controller.setVolume(_isMuted ? 0.0 : 1.0);
    });
    _resetHideControlsTimer();
  }

  void _setSpeed(double speed) {
    if (!_initialized) return;
    setState(() => _playbackSpeed = speed);
    _controller.setPlaybackSpeed(speed);
    _resetHideControlsTimer();
  }

  @override
  void didUpdateWidget(covariant _GalleryVideoView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isActive && !widget.isActive) {
      if (_initialized && _controller.value.isPlaying) {
        _controller.pause();
      }
    } else if (!oldWidget.isActive && widget.isActive) {
      if (_initialized && !_controller.value.isPlaying) {
        _controller.play();
      }
    }
  }

  @override
  void dispose() {
    _hideControlsTimer?.cancel();
    if (_initialized) {
      try {
        _controller.removeListener(_videoListener);
        _controller.dispose().ignore();
      } catch (_) {}
    }
    super.dispose();
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (d.inHours > 0) {
      final hours = d.inHours.toString().padLeft(2, '0');
      return '$hours:$minutes:$seconds';
    }
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) {
      final isDark = widget.isDark;
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.videocam_off_rounded,
              color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
              size: 52,
            ),
            const SizedBox(height: 12),
            Text(
              'تعذر تشغيل هذا الفيديو',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 14,
                color: isDark ? Colors.white70 : const Color(0xFF475569),
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _initController,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text(
                'إعادة المحاولة',
                style: TextStyle(fontFamily: 'Cairo'),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF0284C7),
                foregroundColor: Colors.white,
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              ),
            ),
          ],
        ),
      );
    }

    if (!_initialized) {
      return const Center(
        child: SizedBox(
          width: 36,
          height: 36,
          child: CircularProgressIndicator(
            color: Color(0xFF0284C7),
            strokeWidth: 2.8,
          ),
        ),
      );
    }

    return MouseRegion(
      onHover: (_) => _resetHideControlsTimer(),
      child: GestureDetector(
        onTap: _togglePlayPause,
        child: Container(
          color: Colors.black,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Video Player
              Center(
                child: AspectRatio(
                  aspectRatio: _controller.value.aspectRatio,
                  child: VideoPlayer(_controller),
                ),
              ),

              // Big Center Play Button
              AnimatedOpacity(
                opacity: (!_isPlaying || _showControls) ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 200),
                child: GestureDetector(
                  onTap: _togglePlayPause,
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.60),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF0284C7).withValues(alpha: 0.50),
                        width: 1.5,
                      ),
                    ),
                    child: Icon(
                      _isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 48,
                    ),
                  ),
                ),
              ),

              // Bottom Control Bar
              AnimatedPositioned(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                bottom: _showControls || !_isPlaying ? 0 : -70,
                left: 0,
                right: 0,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withValues(alpha: 0.65),
                        Colors.black.withValues(alpha: 0.90),
                      ],
                    ),
                  ),
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Row(
                      children: [
                        // Play/Pause button
                        IconButton(
                          icon: Icon(
                            _isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 26,
                          ),
                          onPressed: _togglePlayPause,
                          tooltip: _isPlaying ? 'إيقاف مؤقت' : 'تشغيل',
                        ),

                        // Replay from start
                        IconButton(
                          icon: const Icon(
                            Icons.replay_rounded,
                            color: Colors.white70,
                            size: 22,
                          ),
                          onPressed: () {
                            _controller.seekTo(Duration.zero);
                            _resetHideControlsTimer();
                          },
                          tooltip: 'إعادة من البداية',
                        ),

                        // -10s
                        IconButton(
                          icon: const Icon(
                            Icons.replay_10_rounded,
                            color: Colors.white70,
                            size: 22,
                          ),
                          onPressed: () =>
                              _seekBy(const Duration(seconds: -10)),
                          tooltip: 'رجوع 10 ثوانٍ',
                        ),

                        // +10s
                        IconButton(
                          icon: const Icon(
                            Icons.forward_10_rounded,
                            color: Colors.white70,
                            size: 22,
                          ),
                          onPressed: () => _seekBy(const Duration(seconds: 10)),
                          tooltip: 'تقديم 10 ثوانٍ',
                        ),

                        const SizedBox(width: 6),

                        // Current / Total Time
                        Text(
                          '${_formatDuration(_position)} / ${_formatDuration(_duration)}',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.white70,
                          ),
                        ),

                        const SizedBox(width: 14),

                        // Scrubber Progress Indicator
                        Expanded(
                          child: VideoProgressIndicator(
                            _controller,
                            allowScrubbing: true,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            colors: const VideoProgressColors(
                              playedColor: Color(0xFF0284C7),
                              bufferedColor: Colors.white24,
                              backgroundColor: Colors.white12,
                            ),
                          ),
                        ),

                        const SizedBox(width: 14),

                        // Speed menu
                        PopupMenuButton<double>(
                          tooltip: 'سرعة التشغيل',
                          initialValue: _playbackSpeed,
                          onSelected: _setSpeed,
                          color: widget.isDark
                              ? const Color(0xFF0B2135)
                              : Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: BorderSide(
                              color: widget.isDark
                                  ? const Color(0xFF1E3A52)
                                  : const Color(0xFFCBD5E1),
                              width: 1,
                            ),
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.10),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              '${_playbackSpeed}x',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          itemBuilder: (context) => [
                            for (final s in [0.5, 0.75, 1.0, 1.25, 1.5, 2.0])
                              PopupMenuItem(
                                value: s,
                                child: Text(
                                  '${s}x',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    color: s == _playbackSpeed
                                        ? (widget.isDark
                                            ? const Color(0xFF38BDF8)
                                            : AppColor.primaryColor)
                                        : (widget.isDark
                                            ? Colors.white
                                            : const Color(0xFF1E293B)),
                                    fontWeight: s == _playbackSpeed
                                        ? FontWeight.bold
                                        : FontWeight.normal,
                                  ),
                                ),
                              ),
                          ],
                        ),

                        const SizedBox(width: 8),

                        // Mute/Unmute
                        IconButton(
                          icon: Icon(
                            _isMuted
                                ? Icons.volume_off_rounded
                                : Icons.volume_up_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                          onPressed: _toggleMute,
                          tooltip: _isMuted ? 'تشغيل الصوت' : 'كتم الصوت',
                        ),
                      ],
                    ),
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

class _GalleryImageView extends StatefulWidget {
  const _GalleryImageView({
    required this.imagePath,
    this.isDark = true,
    this.externalLink,
  });

  final String imagePath;
  final bool isDark;
  final String? externalLink;

  @override
  State<_GalleryImageView> createState() => _GalleryImageViewState();
}

class _GalleryImageViewState extends State<_GalleryImageView> {
  final TransformationController _transformController =
      TransformationController();

  void _resetZoom() {
    _transformController.value = Matrix4.identity();
  }

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  Widget _buildImage(bool isDark) {
    return buildAdImage(
      widget.imagePath,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.broken_image_rounded,
                color: isDark ? Colors.white30 : const Color(0xFF94A3B8),
                size: 48,
              ),
              const SizedBox(height: 10),
              Text(
                'تعذر تحميل الصورة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  color: isDark ? Colors.white60 : const Color(0xFF475569),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final link = widget.externalLink;
    final background =
        isDark ? const Color(0xFF040E17) : const Color(0xFFF8FAFC);

    if (link != null) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => launchAdDescriptionLink(context, link),
        child: ColoredBox(
          color: background,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Center(child: _buildImage(isDark)),
              const Positioned(
                left: 0,
                right: 0,
                bottom: 18,
                child: Center(
                  child: _GalleryLinkBadge(),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return GestureDetector(
      onDoubleTap: _resetZoom,
      child: ColoredBox(
        color: background,
        child: InteractiveViewer(
          transformationController: _transformController,
          minScale: 0.8,
          maxScale: 4.5,
          child: Center(child: _buildImage(isDark)),
        ),
      ),
    );
  }
}

class _GalleryLinkBadge extends StatelessWidget {
  const _GalleryLinkBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFF0284C7),
          width: 1.2,
        ),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.open_in_new_rounded, color: Color(0xFF38BDF8), size: 18),
          SizedBox(width: 6),
          Text(
            'فتح الرابط',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _GalleryArtView extends StatelessWidget {
  const _GalleryArtView({
    required this.slide,
    this.isDark = true,
  });

  final StatisticsAdSlide slide;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: isDark ? const Color(0xFF040E17) : const Color(0xFFF8FAFC),
      child: Center(
        child: AspectRatio(
          aspectRatio: 16 / 9,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              fit: StackFit.expand,
              children: [
                CustomPaint(
                  painter: switch (slide.art) {
                    StatisticsAdArt.city =>
                      _CityAdPainter(variant: slide.variant),
                    StatisticsAdArt.lounge => const _LoungeAdPainter(),
                    StatisticsAdArt.banner => const _BannerAdPainter(),
                  },
                ),
                Padding(
                  padding: const EdgeInsets.all(28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        slide.title,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                      if (slide.subtitle.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          slide.subtitle,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: Colors.white.withValues(alpha: 0.90),
                          ),
                        ),
                      ],
                      if (slide.actionLabel != null) ...[
                        const SizedBox(height: 20),
                        _AdAction(label: slide.actionLabel!),
                      ],
                    ],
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

class _AdAction extends StatelessWidget {
  const _AdAction({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF0B2545).withValues(alpha: 0.78),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}

class _CityAdPainter extends CustomPainter {
  const _CityAdPainter({this.variant = 0});

  final int variant;

  static const _palettes = <List<Color>>[
    [
      Color(0xFF2E6CB5),
      Color(0xFF1A4E92),
      Color(0xFF0C2C5C),
      Color(0xFF071833),
    ],
    [
      Color(0xFF6E7EB8),
      Color(0xFF3E568F),
      Color(0xFF243860),
      Color(0xFF141E38),
    ],
    [
      Color(0xFF8EC0EA),
      Color(0xFF4E86C0),
      Color(0xFF2A568E),
      Color(0xFF163056),
    ],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final colors = _palettes[variant.clamp(0, _palettes.length - 1)];
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: colors,
          stops: const [0, 0.28, 0.62, 1],
        ).createShader(rect),
    );

    final moon = Paint()..color = const Color(0xFFE7F0FF);
    canvas.drawCircle(
      Offset(size.width * 0.22, size.height * 0.16),
      size.shortestSide * 0.055,
      moon,
    );

    final star = Paint()..color = Colors.white.withValues(alpha: 0.85);
    const stars = <Offset>[
      Offset(0.42, 0.08),
      Offset(0.58, 0.14),
      Offset(0.72, 0.07),
      Offset(0.84, 0.18),
      Offset(0.36, 0.2),
      Offset(0.66, 0.24),
    ];
    for (final p in stars) {
      canvas.drawCircle(
          Offset(p.dx * size.width, p.dy * size.height), 1.3, star);
    }

    _tower(canvas, size, 0.02, 0.13, 0.46, const Color(0xFF14386C));
    _tower(canvas, size, 0.14, 0.11, 0.34, const Color(0xFF1C4A86));
    _tower(canvas, size, 0.24, 0.15, 0.52, const Color(0xFF102E58));
    _tower(canvas, size, 0.38, 0.12, 0.4, const Color(0xFF1A4680));
    _tower(canvas, size, 0.49, 0.16, 0.58, const Color(0xFF0E2A50));
    _tower(canvas, size, 0.64, 0.12, 0.36, const Color(0xFF184278));
    _tower(canvas, size, 0.75, 0.14, 0.5, const Color(0xFF12325E));
    _tower(canvas, size, 0.88, 0.12, 0.32, const Color(0xFF1B4C8C));
  }

  void _tower(
    Canvas canvas,
    Size size,
    double left,
    double width,
    double heightFactor,
    Color color,
  ) {
    final h = size.height * heightFactor;
    final top = size.height - h;
    final w = size.width * width;
    final x = size.width * left;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x, top, w, h + 4),
        const Radius.circular(3),
      ),
      Paint()..color = color,
    );

    final window = Paint()
      ..color = const Color(0xFF8FD4FF).withValues(alpha: 0.55);
    final gapX = w / 4;
    final gapY = 11.0;
    for (var row = top + 10; row < size.height - 8; row += gapY) {
      for (var col = 0; col < 2; col++) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(x + gapX * (col + 0.55), row, 4, 5),
            const Radius.circular(1),
          ),
          window,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _CityAdPainter oldDelegate) =>
      oldDelegate.variant != variant;
}

class _LoungeAdPainter extends CustomPainter {
  const _LoungeAdPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF1AA08C), Color(0xFF12897A), Color(0xFF0C6E64)],
        ).createShader(rect),
    );

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width / 2, size.height * 0.86),
        width: size.width * 0.78,
        height: size.height * 0.34,
      ),
      Paint()..color = const Color(0xFF3ED1BE).withValues(alpha: 0.28),
    );

    final tv = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(size.width / 2, size.height * 0.62),
        width: size.width * 0.46,
        height: size.height * 0.32,
      ),
      const Radius.circular(8),
    );
    canvas.drawRRect(tv, Paint()..color = const Color(0xFF083833));
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        tv.outerRect.deflate(size.shortestSide * 0.018),
        const Radius.circular(4),
      ),
      Paint()..color = const Color(0xFF12584F),
    );

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(size.width / 2, size.height * 0.84),
          width: size.width * 0.52,
          height: size.height * 0.14,
        ),
        const Radius.circular(12),
      ),
      Paint()..color = const Color(0xFF0A4C45),
    );

    _plant(canvas, Offset(size.width * 0.14, size.height * 0.78),
        size.shortestSide);
    _plant(canvas, Offset(size.width * 0.86, size.height * 0.78),
        size.shortestSide);
  }

  void _plant(Canvas canvas, Offset base, double scale) {
    final trunk = Paint()
      ..color = const Color(0xFF08332E)
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(base, base.translate(0, -scale * 0.12), trunk);
    final leaf = Paint()..color = const Color(0xFF08332E);
    canvas.drawOval(
      Rect.fromCenter(
        center: base.translate(-scale * 0.04, -scale * 0.13),
        width: scale * 0.09,
        height: scale * 0.035,
      ),
      leaf,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: base.translate(scale * 0.04, -scale * 0.14),
        width: scale * 0.09,
        height: scale * 0.035,
      ),
      leaf,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _BannerAdPainter extends CustomPainter {
  const _BannerAdPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.centerRight,
          end: Alignment.centerLeft,
          colors: [Color(0xFF16345A), Color(0xFF0E2340)],
        ).createShader(rect),
    );

    canvas.drawCircle(
      Offset(size.width * 0.14, size.height * 0.72),
      size.shortestSide * 0.07,
      Paint()..color = const Color(0xFFD7E4F5).withValues(alpha: 0.9),
    );
    canvas.drawCircle(
      Offset(size.width * 0.86, size.height * 0.2),
      size.shortestSide * 0.16,
      Paint()..color = Colors.white.withValues(alpha: 0.04),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
