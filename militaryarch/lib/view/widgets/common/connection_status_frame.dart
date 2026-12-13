import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../core/api/app_mode.dart';
import '../../../core/services/connection_service.dart';

/// شريط علوي ثابت يعرض حالة الشبكة (متصل / غير متصل) باللون الأخضر أو الأحمر
/// في كامل صفحات التطبيق مع نص أبيض واضح.
class ConnectionStatusFrame extends StatelessWidget {
  const ConnectionStatusFrame({super.key, required this.child});

  final Widget child;

  static const Color onlineBgColor = Color(0xFF16A34A); // أخضر ناصع متصل
  static const Color offlineBgColor = Color(0xFFDC2626); // أحمر واضح غير متصل

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<ConnectionService>()) {
      return child;
    }

    final conn = Get.find<ConnectionService>();

    return Material(
      color: Colors.transparent,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Column(
          children: [
            _TopConnectionStatusBar(conn: conn),
            Expanded(
              child: MediaQuery.removePadding(
                context: context,
                removeTop: true,
                child: child,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopConnectionStatusBar extends StatelessWidget {
  const _TopConnectionStatusBar({required this.conn});

  final ConnectionService conn;

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final isOnline = conn.currentMode.value == AppMode.online;
      final isRechecking = conn.isRechecking.value;
      final bgColor = isOnline
          ? ConnectionStatusFrame.onlineBgColor
          : ConnectionStatusFrame.offlineBgColor;

      String text;
      IconData icon;

      if (isRechecking) {
        text = 'جارٍ فحص الاتصال...';
        icon = Icons.sync;
      } else if (isOnline) {
        text = 'متصل';
        icon = Icons.wifi;
      } else {
        text = 'غير متصل';
        icon = Icons.wifi_off;
      }

      return AnimatedContainer(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
        width: double.infinity,
        color: bgColor,
        child: SafeArea(
          bottom: false,
          top: true,
          child: InkWell(
            onTap: isRechecking ? null : () => conn.recheckConnection(),
            child: Container(
              height: 14,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                child: Row(
                  key: ValueKey('$isOnline-$isRechecking'),
                  mainAxisAlignment: MainAxisAlignment.center,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isRechecking)
                      const SizedBox(
                        width: 10,
                        height: 10,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.5,
                          color: Colors.white,
                        ),
                      )
                    else
                      Icon(
                        icon,
                        color: Colors.white,
                        size: 11,
                      ),
                    const SizedBox(width: 5),
                    Text(
                      text,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        height: 1.1,
                        letterSpacing: 0.3,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    });
  }
}
