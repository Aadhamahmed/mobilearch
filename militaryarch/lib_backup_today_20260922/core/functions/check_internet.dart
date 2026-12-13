import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';

import 'package:newmsdcarcheive/controller/theme_controller.dart';
import 'package:newmsdcarcheive/core/api/app_mode.dart';
import 'package:newmsdcarcheive/core/services/connection_service.dart';

/// مفتاح عام لـ ScaffoldMessenger — يشتغل عبر التنقّل بعد الحفظ.
final GlobalKey<ScaffoldMessengerState> rootScaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

OverlayEntry? _statusBannerEntry;

/// رسالة نجاح الحفظ حسب وضع الاتصال.
/// لا تدّعي نجاح المزامنة — الرفع يتم لاحقًا ويُبلَّغ عند الفشل.
String saveSuccessMessage({bool isLastInList = false}) {
  final isOffline = !Get.isRegistered<ConnectionService>() ||
      Get.find<ConnectionService>().currentMode.value == AppMode.offline;
  final base = isOffline
      ? 'تم حفظ المكاتبة محليًا — هتتزامن عند الاتصال'
      : 'تم حفظ المكاتبة محليًا';
  if (isLastInList) {
    return '$base. هذه آخر مكاتبة في القائمة';
  }
  return base;
}

void dismissStatusSnackbar() {
  _statusBannerEntry?.remove();
  _statusBannerEntry = null;
  rootScaffoldMessengerKey.currentState?.clearSnackBars();
}

/// إشعار حالة من أسفل الشاشة بشكل افتراضي (أو أعلى الشاشة إن لزم) (موثوق بعد Navigator.pop/push).
void showStatusSnackbar(
  String title,
  String message, {
  bool isSuccess = true,
  bool isBottom = true,
}) {
  final displayMessage = message.isEmpty
      ? (isSuccess ? 'تمت العملية بنجاح' : 'حدث خطأ في العملية')
      : message;

  void present({int attempt = 0}) {
    final overlay = Get.key.currentState?.overlay ??
        (Get.overlayContext != null
            ? Overlay.maybeOf(Get.overlayContext!)
            : null);

    if (overlay == null) {
      final messenger = rootScaffoldMessengerKey.currentState;
      if (messenger != null) {
        _showViaMessenger(
          messenger,
          title,
          displayMessage,
          isSuccess,
          isBottom: isBottom,
        );
        return;
      }
      if (attempt < 3) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => present(attempt: attempt + 1),
        );
        WidgetsBinding.instance.scheduleFrame();
        return;
      }
      debugPrint('[STATUS-SNACK] فشل العرض — مفيش Overlay');
      return;
    }

    _statusBannerEntry?.remove();
    _statusBannerEntry = null;

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (context) {
        final topInset = MediaQuery.paddingOf(context).top + 16;
        final bottomInset = MediaQuery.paddingOf(context).bottom + 20;

        return Positioned(
          top: isBottom ? null : topInset,
          bottom: isBottom ? bottomInset : null,
          left: 16,
          right: 16,
          child: Material(
            color: Colors.transparent,
            child: _StatusBannerCard(
              title: title,
              message: displayMessage,
              isSuccess: isSuccess,
              isBottom: isBottom,
              onDismiss: () {
                entry.remove();
                if (_statusBannerEntry == entry) {
                  _statusBannerEntry = null;
                }
              },
            ),
          ),
        );
      },
    );

    _statusBannerEntry = entry;
    overlay.insert(entry);
    WidgetsBinding.instance.scheduleFrame();
    debugPrint('[STATUS-SNACK] ظهر من ${isBottom ? "تحت" : "فوق"}: $title');

    Future.delayed(const Duration(seconds: 2), () {
      if (_statusBannerEntry == entry) {
        entry.remove();
        _statusBannerEntry = null;
      }
    });
  }

  // إذا كنا داخل دورة بناء الـ Widgets، ننتظر نهاية الفريم مع جدولته
  // أما في الأحداث والتفاعلات العادية (مثل نقر زر)، نعرض فوراً بدون أي تأخير
  if (WidgetsBinding.instance.schedulerPhase ==
      SchedulerPhase.persistentCallbacks) {
    WidgetsBinding.instance.addPostFrameCallback((_) => present());
    WidgetsBinding.instance.scheduleFrame();
  } else {
    present();
  }
}

void _showViaMessenger(
  ScaffoldMessengerState messenger,
  String title,
  String message,
  bool isSuccess, {
  bool isBottom = true,
}) {
  messenger.clearSnackBars();
  final ctx = rootScaffoldMessengerKey.currentContext;
  final screenH = ctx != null ? MediaQuery.sizeOf(ctx).height : 800.0;
  final topPad = ctx != null ? MediaQuery.paddingOf(ctx).top : 0.0;
  final margin = isBottom
      ? const EdgeInsets.fromLTRB(16, 0, 16, 20)
      : EdgeInsets.fromLTRB(16, 0, 16, screenH - topPad - 110);
  final isDark = Get.isRegistered<ThemeController>()
      ? Get.find<ThemeController>().themeMode.value == ThemeMode.dark
      : false;
  final bgColor = isDark ? const Color(0xFF1E3A4A) : Colors.white;

  messenger.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: bgColor,
      elevation: 6,
      duration: const Duration(seconds: 2),
      margin: margin,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: isDark
            ? const BorderSide(color: Colors.white24, width: 1)
            : BorderSide(color: Colors.grey.shade300, width: 1),
      ),
      content: _StatusBannerContent(
        title: title,
        message: message,
        isSuccess: isSuccess,
        isDark: isDark,
      ),
    ),
  );
  debugPrint('[STATUS-SNACK] ظهر عبر ScaffoldMessenger: $title');
}

class _StatusBannerContent extends StatelessWidget {
  const _StatusBannerContent({
    required this.title,
    required this.message,
    required this.isSuccess,
    this.isDark = false,
  });

  final String title;
  final String message;
  final bool isSuccess;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final effectiveIsDark = isDark ||
        (Get.isRegistered<ThemeController>()
            ? Get.find<ThemeController>().themeMode.value == ThemeMode.dark
            : Theme.of(context).brightness == Brightness.dark);

    final titleColor = isSuccess
        ? (effectiveIsDark ? const Color(0xFF4ADE80) : Colors.green.shade700)
        : (effectiveIsDark ? const Color(0xFFF87171) : Colors.red.shade700);

    final msgColor = effectiveIsDark ? Colors.white : Colors.black87;

    return Row(
      children: [
        Icon(
          isSuccess ? Icons.check_circle : Icons.error,
          color: titleColor,
          size: 26,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: titleColor,
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                ),
              ),
              if (message.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  message,
                  style: TextStyle(
                    color: msgColor,
                    fontSize: 14,
                    height: 1.3,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _StatusBannerCard extends StatelessWidget {
  const _StatusBannerCard({
    required this.title,
    required this.message,
    required this.isSuccess,
    required this.onDismiss,
    this.isBottom = true,
  });

  final String title;
  final String message;
  final bool isSuccess;
  final VoidCallback onDismiss;
  final bool isBottom;

  @override
  Widget build(BuildContext context) {
    final isDark = Get.isRegistered<ThemeController>()
        ? Get.find<ThemeController>().themeMode.value == ThemeMode.dark
        : Theme.of(context).brightness == Brightness.dark;

    final bgColor = isDark ? const Color(0xFF1E3A4A) : Colors.white;
    final shadowColor = isDark ? Colors.black54 : Colors.black26;

    return Dismissible(
      key: ValueKey('status-banner-$title-$message'),
      direction: isBottom ? DismissDirection.down : DismissDirection.up,
      onDismissed: (_) => onDismiss(),
      child: Material(
        color: bgColor,
        elevation: 8,
        shadowColor: shadowColor,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isDark ? Colors.white24 : Colors.grey.shade300,
              width: 1,
            ),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: _StatusBannerContent(
            title: title,
            message: message,
            isSuccess: isSuccess,
            isDark: isDark,
          ),
        ),
      ),
    );
  }
}
