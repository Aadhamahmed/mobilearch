import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import 'package:newmsdcarcheive/controller/inbox_controller_wared.dart';
import 'package:newmsdcarcheive/controller/inbox_controller_wared_secondary.dart';
import '../api/app_mode.dart';
import '../auth/online_reauth_service.dart';
import '../auth/remember_me_session.dart';
import '../services/connection_service.dart';
import '../services/services.dart';
import 'inbox_poll_service.dart';
import 'document_sync_orchestrator.dart';
import 'document_download_queue.dart';
import 'server_sync_status.dart';
import 'sync_after_edit.dart';
import 'sync_sader_after_edit.dart';

class PendingServerSyncResult {
  final int waredSynced;
  final int waredFailed;
  final int saderSynced;
  final int saderFailed;

  const PendingServerSyncResult({
    this.waredSynced = 0,
    this.waredFailed = 0,
    this.saderSynced = 0,
    this.saderFailed = 0,
  });

  int get totalSynced => waredSynced + saderSynced;
  int get totalFailed => waredFailed + saderFailed;
  bool get hasWork => totalSynced > 0 || totalFailed > 0;
}

/// رفع المكاتبات المعدّلة محلياً فقط عند العودة للأونلاين.
class PendingServerSyncService extends GetxService {
  final RxBool isSyncing = false.obs;
  final RxInt pendingCount = 0.obs;
  final RxInt totalInBatch = 0.obs;
  final RxInt currentBatchProgress = 0.obs;

  bool _inProgress = false;
  bool _syncCycleInProgress = false;

  Future<void> refreshPendingCount() async {
    pendingCount.value = await countPendingServerSync();
  }

  Future<PendingServerSyncResult> syncAllPending() async {
    void log(String msg) => debugPrint('[PendingServerSync] $msg');

    if (_inProgress) {
      log('تخطي — مزامنة جارية بالفعل');
      return const PendingServerSyncResult();
    }

    if (!Get.isRegistered<ConnectionService>() ||
        Get.find<ConnectionService>().currentMode.value != AppMode.online) {
      log('تخطي — غير متصل');
      return const PendingServerSyncResult();
    }

    // التأكد التام من وجود token صالح (تسجيل دخول صامت إن لزم)
    await OnlineReauthService.ensureValidOnlineToken();

    final token = Get.find<MyServices>().sharedPreferences.getString('token');
    if (token == null || token.isEmpty) {
      log('تخطي — لا يوجد token بعد محاولة التجديد الصامت');
      return const PendingServerSyncResult();
    }

    _inProgress = true;
    isSyncing.value = true;

    var waredSynced = 0;
    var waredFailed = 0;
    var saderSynced = 0;
    var saderFailed = 0;

    try {
      final waredIds = await pendingWaredDocumentIds();
      final waredNoBriefingIds = await pendingWaredNoBriefingDocumentIds();
      final saderIds = await pendingSaderDocumentIds();

      final totalItems = waredIds.length + waredNoBriefingIds.length + saderIds.length;
      totalInBatch.value = totalItems;
      currentBatchProgress.value = 0;

      log(
        'بدء الرفع — وارد: ${waredIds.length} | '
        'بدون إحاطة: ${waredNoBriefingIds.length} | صادر: ${saderIds.length}',
      );

      var recentPurged = 0;
      for (final documentId in waredIds) {
        final result = await syncAfterEdit(
          documentId,
          syncContext: 'مزامنة خلفية (وارد)',
        );
        if (result.success) {
          // syncAfterEdit يعمل purge للوارد حديثًا بعد النجاح.
          waredSynced++;
          recentPurged++;
          log('✓ وارد $documentId (تم الحذف محلياً)');
        } else {
          waredFailed++;
          log('✗ وارد $documentId — ${result.message}');
        }
        currentBatchProgress.value = waredSynced + saderSynced;
      }

      if (recentPurged > 0 && Get.isRegistered<InboxControllerWared>()) {
        await Get.find<InboxControllerWared>().applyAllFilters();
      }

      var noBriefingPurged = 0;
      for (final documentId in waredNoBriefingIds) {
        final result = await syncAfterEdit(
          documentId,
          syncContext: 'مزامنة خلفية (وارد بدون إحاطة)',
          documentsTable: 'documents_no_briefing',
          distributionsTable: 'distributionsNoBriefing',
          filesTable: 'documentFilesNoBriefing',
        );
        if (result.success) {
          waredSynced++;
          noBriefingPurged++;
          log('✓ وارد بدون إحاطة $documentId (تم الحذف محلياً)');
        } else {
          waredFailed++;
          log('✗ وارد بدون إحاطة $documentId — ${result.message}');
        }
        currentBatchProgress.value = waredSynced + saderSynced;
      }

      if (noBriefingPurged > 0 &&
          Get.isRegistered<InboxControllerWaredNoBriefing>()) {
        await Get.find<InboxControllerWaredNoBriefing>().loadDocuments();
      }

      for (final documentId in saderIds) {
        final result = await syncSaderAfterEdit(
          documentId,
          syncContext: 'مزامنة خلفية (صادر)',
        );
        if (result.success) {
          await markSaderServerSynced(documentId);
          saderSynced++;
          log('✓ صادر $documentId');
        } else {
          saderFailed++;
          log('✗ صادر $documentId — ${result.message}');
        }
        currentBatchProgress.value = waredSynced + saderSynced;
      }

      if (waredSynced + saderSynced + waredFailed + saderFailed > 0) {
        log(
          'انتهى — نجح: ${waredSynced + saderSynced} | فشل: ${waredFailed + saderFailed}',
        );
      }

      return PendingServerSyncResult(
        waredSynced: waredSynced,
        waredFailed: waredFailed,
        saderSynced: saderSynced,
        saderFailed: saderFailed,
      );
    } finally {
      _inProgress = false;
      isSyncing.value = false;
      totalInBatch.value = 0;
      currentBatchProgress.value = 0;
      await refreshPendingCount();
    }
  }

  Future<void> syncIfOnline({bool pollInboxes = true}) async {
    // يمنع تكرار دورة الرفع+الجلب لو حدثت تغييرات اتصال متقاربة
    if (_syncCycleInProgress) return;
    _syncCycleInProgress = true;
    try {
      await refreshPendingCount();

      // 1) رفع الـ pending (لو موجود)
      if (pendingCount.value > 0) {
        await syncAllPending();
      }

      // 2) جلب الوارد/الصادر (يُتخطى بعد syncAllOnLogin مباشرة)
      if (pollInboxes && RememberMeSession.hasActiveSession()) {
        if (Get.isRegistered<InboxPollService>()) {
          await Get.find<InboxPollService>().pollNow();
        } else {
          try {
            final orchestrator = Get.find<DocumentSyncOrchestrator>();
            await orchestrator.refreshInboxesFromServer();
          } on InboxSyncException catch (e) {
            debugPrint('[PendingServerSync] جلب الصناديق فشل: $e');
          }
        }
      }

      // 3) إعادة محاولة تحميل الملفات الفاشلة
      if (Get.isRegistered<DocumentDownloadQueue>()) {
        await Get.find<DocumentDownloadQueue>().retryAllFailed();
      }
    } finally {
      _syncCycleInProgress = false;
    }
  }
}
