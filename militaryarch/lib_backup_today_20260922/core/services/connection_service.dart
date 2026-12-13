import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import '../api/app_mode.dart';
import '../api/definition_cache.dart';
import '../database/definition_local_backup.dart';
import '../api/i_api_service.dart';
import '../api/real_api_service.dart';
import '../sync/pending_server_sync_service.dart';
import '../sync/document_download_queue.dart';
import '../sync/inbox_poll_service.dart';
import '../auth/remember_me_session.dart';
import '../auth/online_reauth_service.dart';

/// يُدير حالة الاتصال بالشبكة ويختار الـ API المناسب تلقائياً
/// يعمل بشكل reactive — أي تغيير في النت يُحدّث الـ UI فوراً
class ConnectionService extends GetxService {
  final Rx<AppMode> currentMode = AppMode.offline.obs;
  final RxBool isRechecking = false.obs;

  /// true = في نت — false = لا نت (SQLite)
  bool get isOnline => currentMode.value == AppMode.online;

  /// true = يعمل بالـ API الحقيقي
  bool get isApiMode => currentMode.value == AppMode.online;

  Future<ConnectionService> init() async {
    // فحص أولي عند فتح التطبيق
    await _detectAndRegister();

    // مراقبة مستمرة لأي تغيير في حالة النت
    Connectivity().onConnectivityChanged.listen((_) async {
      await _detectAndRegister();
    });

    return this;
  }

  /// إعادة فحص الاتصال يدوياً (مثلاً عند الضغط على مؤشر الحالة).
  Future<bool> recheckConnection({bool syncAfter = true}) async {
    if (isRechecking.value) return isOnline;
    isRechecking.value = true;
    try {
      await _detectAndRegister();

      if (syncAfter && currentMode.value == AppMode.online) {
        await OnlineReauthService.ensureValidOnlineToken();
        if (Get.isRegistered<PendingServerSyncService>()) {
          await Get.find<PendingServerSyncService>().syncIfOnline();
        }
      }

      return isOnline;
    } finally {
      isRechecking.value = false;
    }
  }

  Future<void> _detectAndRegister() async {
    final result = await Connectivity().checkConnectivity();
    final hasInternet = result.first != ConnectivityResult.none;

    final AppMode previousMode = currentMode.value;
    final AppMode newMode = hasInternet ? AppMode.online : AppMode.offline;

    if (newMode != previousMode) {
      debugPrint('📡 [ConnectionService] Network changed: $previousMode → $newMode');
    }

    // تسجيل أو إعادة تسجيل الـ IApiService عند الاتصال
    if (newMode == AppMode.online) {
      _registerApiService();
    }

    // عند الانتقال لوضع offline: مسح الـ cache + محاولة استعادة بيانات محلية
    if (newMode == AppMode.offline) {
      DefinitionCache.instance.clear();
      await DefinitionLocalBackup.tryRecoverIfPolluted();
    }

    // تحديث الـ mode (يُحدّث الـ UI تلقائياً)
    currentMode.value = newMode;

    if (newMode == AppMode.online) {
      _schedulePendingServerSync(previousMode);
      _scheduleFailedDownloadRetry();
    }
  }

  void _scheduleFailedDownloadRetry() {
    if (!Get.isRegistered<DocumentDownloadQueue>()) return;

    Future<void>.delayed(const Duration(milliseconds: 1500), () async {
      if (currentMode.value != AppMode.online) return;
      await OnlineReauthService.ensureValidOnlineToken();
      final queue = Get.find<DocumentDownloadQueue>();
      await queue.retryAllFailed();
    });
  }

  void _schedulePendingServerSync(AppMode previousMode) {
    if (!Get.isRegistered<PendingServerSyncService>()) return;

    // أولوية عند الرجوع من أوفلاين — رفع المعدّلة فورًا
    final fromOffline = previousMode == AppMode.offline;
    Future<void>.delayed(
      Duration(milliseconds: fromOffline ? 400 : 800),
      () async {
        if (currentMode.value != AppMode.online) return;
        await OnlineReauthService.ensureValidOnlineToken();
        if (Get.isRegistered<PendingServerSyncService>()) {
          Get.find<PendingServerSyncService>().syncIfOnline();
        }
      },
    );
  }

  void _registerApiService() {
    final IApiService service = RealApiService();

    // إعادة التسجيل إن وُجد مسبقاً
    if (Get.isRegistered<IApiService>()) {
      Get.replace<IApiService>(service);
    } else {
      Get.put<IApiService>(service, permanent: true);
    }
  }

  /// وصف نصي للوضع الحالي (للـ tooltip)
  String get modeLabel {
    switch (currentMode.value) {
      case AppMode.offline:
        return 'غير متصل — وضع محلي';
      case AppMode.online:
        return 'متصل — سيرفر حقيقي';
    }
  }
}
