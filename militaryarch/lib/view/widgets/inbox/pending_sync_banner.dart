import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../../core/constant/color.dart';
import '../../../core/services/connection_service.dart';
import '../../../core/sync/pending_server_sync_service.dart';

/// شريط تفاعلي يُعرض أعلى صناديق الوارد والصادر لإظهار حالة المزامنة التلقائية
/// وعدد المكاتبات المعلقة ونسبة التقدم أثناء الرفع للسيرفر بالخلفية.
class PendingSyncBanner extends StatelessWidget {
  const PendingSyncBanner({super.key});

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<PendingServerSyncService>()) {
      return const SizedBox.shrink();
    }

    final syncService = Get.find<PendingServerSyncService>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Obx(() {
      final pendingCount = syncService.pendingCount.value;
      final isSyncing = syncService.isSyncing.value;
      final progress = syncService.currentBatchProgress.value;
      final total = syncService.totalInBatch.value;
      final isOnline = Get.isRegistered<ConnectionService>() &&
          Get.find<ConnectionService>().isOnline;

      // إخفاء الشريط بالكامل إذا لم توجد أي مكاتبات معلقة ولم تكن هناك مزامنة جارية
      if (pendingCount == 0 && !isSyncing) {
        return const SizedBox.shrink();
      }

      final effectiveTotal = total > 0 ? total : pendingCount;
      final double progressRatio = effectiveTotal > 0
          ? (progress / effectiveTotal).clamp(0.0, 1.0)
          : 0.0;

      final bgColor = isDark
          ? (isSyncing
              ? const Color(0xFF1B384A)
              : const Color(0xFF2C3539))
          : (isSyncing
              ? const Color(0xFFE8F4FD)
              : const Color(0xFFFFF8E7));

      final borderColor = isDark
          ? (isSyncing ? Colors.blueAccent.withValues(alpha: 0.4) : Colors.orangeAccent.withValues(alpha: 0.3))
          : (isSyncing ? Colors.blue.withValues(alpha: 0.3) : Colors.orange.withValues(alpha: 0.3));

      final primaryTextColor = isDark ? Colors.white : const Color(0xFF1E293B);
      final secondaryTextColor =
          isDark ? Colors.white70 : const Color(0xFF64748B);

      return AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
        margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: borderColor, width: 1.2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (isSyncing) ...[
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        AppColor.primaryColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'جاري المزامنة التلقائية مع السيرفر: $progress من $effectiveTotal مكاتبة',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: primaryTextColor,
                            fontFamily: 'Cairo',
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'يتم رفع الإجراءات والتوقيعات في الخلفية تلقائياً...',
                          style: TextStyle(
                            fontSize: 11,
                            color: secondaryTextColor,
                            fontFamily: 'Cairo',
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '${(progressRatio * 100).toInt()}%',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColor.primaryColor,
                      fontFamily: 'Cairo',
                    ),
                  ),
                ] else ...[
                  Icon(
                    Icons.cloud_upload_outlined,
                    color: isOnline ? Colors.blue : Colors.orange,
                    size: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'يوجد $pendingCount مكاتبة بانتظار المزامنة مع السيرفر',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: primaryTextColor,
                            fontFamily: 'Cairo',
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isOnline
                              ? 'سيبدأ الرفع التلقائي في الخلفية في لحظات...'
                              : 'تم حفظ كافة الإجراءات محلياً وسيتم الرفع تلقائياً عند الاتصال بالشبكة',
                          style: TextStyle(
                            fontSize: 11,
                            color: secondaryTextColor,
                            fontFamily: 'Cairo',
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isOnline)
                    InkWell(
                      onTap: () => syncService.syncAllPending(),
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColor.primaryColor,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.sync, size: 14, color: Colors.white),
                            SizedBox(width: 4),
                            Text(
                              'مزامنة الآن',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                fontFamily: 'Cairo',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ],
            ),
            if (isSyncing && effectiveTotal > 0) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: progressRatio,
                  minHeight: 5,
                  backgroundColor: isDark
                      ? Colors.white12
                      : Colors.blue.withValues(alpha: 0.15),
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    AppColor.primaryColor,
                  ),
                ),
              ),
            ],
          ],
        ),
      );
    });
  }
}
