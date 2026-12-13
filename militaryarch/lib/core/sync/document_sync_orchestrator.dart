import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../api/app_mode.dart';
import '../api/api_result.dart';
import '../api/i_api_service.dart';
import '../api/real_api_mapper.dart';
import '../auth/remember_me_session.dart';
import '../database/sader_inbox_scope.dart';
import '../database/wared_inbox_tables.dart';
import '../database/wared_inbox_scope.dart';
import '../services/connection_service.dart';
import '../services/document_file_service.dart';
import '../services/services.dart';
import '../../controller/inbox_controller_sader.dart';
import '../../controller/inbox_controller_wared.dart';
import 'document_download_queue.dart';
import 'file_download_status.dart';
import 'metadata_sync_service.dart';
import 'new_document_notifier.dart';
import 'sync_response_logger.dart';
import 'wared_synced_away.dart';

class InboxSyncException implements Exception {
  InboxSyncException(this.message);
  final String message;

  @override
  String toString() => message;
}

class DocumentSyncOrchestrator extends GetxService {
  final MetadataSyncService _metadata = MetadataSyncService.instance;

  ConnectionService get _conn => Get.find<ConnectionService>();
  MyServices get _services => Get.find<MyServices>();
  DocumentDownloadQueue get _queue => Get.find<DocumentDownloadQueue>();

  bool get _isOnline => _conn.currentMode.value != AppMode.offline;

  /// أول مزامنة بعد اللوجين — عشان الوارد متظهرش فاضية قبل ما البيانات توصل.
  final RxBool isInitialLoginSync = false.obs;

  void beginInitialLoginSync() => isInitialLoginSync.value = true;

  void endInitialLoginSync() => isInitialLoginSync.value = false;

  Future<void> _syncChain = Future.value();

  Future<T> _enqueueSync<T>(Future<T> Function() action) {
    final next = _syncChain.then((_) => action());
    _syncChain = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<List<NewDocumentInfo>> syncAllOnLogin() {
    return _enqueueSync(() async {
      if (!_isOnline) return <NewDocumentInfo>[];

      _queue.resetFailedStatuses();
      // محاذاة كاملة مع السيرفر بعد اللوجين.
      WaredSyncedAway.clear();

      final wared = await _syncInboxIgnoringFailure(
        () => _syncWared(
          notify: false,
          honorSyncedAway: false,
          refreshUi: false,
        ),
      );
      final sader = await _syncInboxIgnoringFailure(
        () => _syncSader(notify: false, refreshUi: false),
      );

      await _refreshInboxes();
      await _queue.retryAllFailed();

      return [...wared, ...sader];
    });
  }

  Future<List<NewDocumentInfo>> pollForNewDocuments() {
    return _enqueueSync(() async {
      if (!_isOnline || !RememberMeSession.hasActiveSession()) {
        return <NewDocumentInfo>[];
      }

      // كل دقيقة: محاذاة العدد مع السيرفر (مش تخطّي synced-away).
      WaredSyncedAway.clear();

      final wared = await _syncInboxIgnoringFailure(
        () => _syncWared(
          notify: false,
          honorSyncedAway: false,
          refreshUi: false,
          alertSoundOnNew: true,
        ),
      );
      await _refreshInboxes();

      final sader = await _syncInboxIgnoringFailure(
        () => _syncSader(
          notify: false,
          refreshUi: false,
          alertSoundOnNew: wared.isEmpty,
        ),
      );
      if (sader.isNotEmpty) {
        await _refreshInboxes();
      }

      final all = [...wared, ...sader];
      if (all.isNotEmpty && RememberMeSession.hasActiveSession()) {
        NewDocumentNotifier.showSnackbarOnly(all);
      }

      return all;
    });
  }

  Future<List<NewDocumentInfo>> _syncInboxIgnoringFailure(
    Future<List<NewDocumentInfo>> Function() action,
  ) async {
    try {
      return await action();
    } on InboxSyncException catch (e) {
      debugPrint('[INBOX-SYNC] $e');
      return <NewDocumentInfo>[];
    }
  }

  /// جلب الوارد والصادر من السيرفر فورًا (بدون إشعارات).
  /// يرمي [InboxSyncException] لو السيرفر رفض أو تعذّر الاتصال.
  /// [honorSyncedAway]: عند تفعيله (مثل الريفرش بعد الحفظ/الإرسال للمدير)،
  /// لا يتم مسح قائمة [WaredSyncedAway] حتى لا تُعاد المكاتبة المحذوفة محلياً.
  Future<void> refreshInboxesFromServer({
    String? fromDate,
    String? toDate,
    bool honorSyncedAway = false,
  }) {
    return _enqueueSync(() async {
      if (!_isOnline) {
        throw InboxSyncException('لا يمكن التحديث في الوضع غير متصل');
      }
      if (!honorSyncedAway) {
        // تحديث يدوي / إعادة اتصال: محاذاة كاملة مع السيرفر.
        WaredSyncedAway.clear();
      }
      Object? firstError;
      try {
        await _syncWared(
          fromDate: fromDate,
          toDate: toDate,
          notify: false,
          honorSyncedAway: honorSyncedAway,
          refreshUi: false,
        );
      } catch (e) {
        firstError = e;
      }
      try {
        await _syncSader(
          fromDate: fromDate,
          toDate: toDate,
          notify: false,
          refreshUi: false,
        );
      } catch (e) {
        firstError ??= e;
      }
      await _refreshInboxes();
      await _queue.retryAllFailed();
      if (firstError != null) {
        if (firstError is InboxSyncException) throw firstError;
        throw InboxSyncException(firstError.toString());
      }
    });
  }

  ({DateTime from, DateTime to}) _resolveRange({
    required String? fromDate,
    required String? toDate,
    required ({String from, String to}) Function(
            {String? fromDate, String? toDate})
        resolver,
  }) {
    final range = resolver(fromDate: fromDate, toDate: toDate);
    return (
      from: RealApiMapper.parsePathDate(
        range.from,
        RealApiMapper.defaultSyncFromDate(),
      ),
      to: RealApiMapper.parsePathDate(
        range.to,
        RealApiMapper.defaultSyncToDate(),
      ),
    );
  }

  Future<List<NewDocumentInfo>> syncWared({
    String? fromDate,
    String? toDate,
    bool notify = false,
  }) {
    return _enqueueSync(
      () => _syncWared(fromDate: fromDate, toDate: toDate, notify: notify),
    );
  }

  Future<List<NewDocumentInfo>> syncSader({
    String? fromDate,
    String? toDate,
    bool notify = false,
  }) {
    return _enqueueSync(
      () => _syncSader(fromDate: fromDate, toDate: toDate, notify: notify),
    );
  }

  /// جلب وارد لجدول معزول (بدون إحاطة / أرشيف) — replaceAll يستبدل كل الصفوف.
  Future<bool> syncWaredIsolatedInbox({
    required String tableName,
    String? fromDate,
    String? toDate,
    required bool replaceAll,
  }) {
    return _enqueueSync(
      () => _syncWaredIsolatedInbox(
        tableName: tableName,
        fromDate: fromDate,
        toDate: toDate,
        replaceAll: replaceAll,
      ),
    );
  }

  Future<bool> _syncWaredIsolatedInbox({
    required String tableName,
    String? fromDate,
    String? toDate,
    required bool replaceAll,
  }) async {
    if (!_isOnline) return false;

    final token = _services.sharedPreferences.getString('token') ?? '';
    if (token.isEmpty) return false;

    final api = Get.find<IApiService>();
    final ApiResult<Map<String, dynamic>> result;
    if (tableName == WaredInboxTables.noBriefing) {
      result = await api.getWaredNoBriefingDocuments(
        token,
        fromDate: fromDate,
        toDate: toDate,
      );
    } else if (tableName == WaredInboxTables.noBriefingAmana) {
      result = await api.getWaredNoBriefingAmanaDocuments(
        token,
        fromDate: fromDate,
        toDate: toDate,
      );
    } else if (tableName == WaredInboxTables.archive) {
      result = await api.getWaredArchiveDocuments(
        token,
        fromDate: fromDate,
        toDate: toDate,
      );
    } else if (tableName == WaredInboxTables.directionBranch) {
      result = await api.getWaredDirectionBranchDocuments(
        token,
        fromDate: fromDate,
        toDate: toDate,
      );
    } else {
      result = await api.getWaredDocuments(
        token,
        fromDate: fromDate,
        toDate: toDate,
      );
    }

    if (!result.isSuccess || result.data == null) {
      debugPrint('[WARED-ISOLATED-API] فشل جلب $tableName: ${result.error}');
      return false;
    }

    final syncResult = await _metadata.syncWaredIsolatedInbox(
      result.data!,
      tableName: tableName,
      replaceAll: replaceAll,
    );

    final scope = WaredInboxScope.fromDocumentsTable(tableName);
    if (scope != null) {
      // تحميل PDF مباشرة لمسار الصندوق المعزول (أرشيف/بدون إحاطة) لما تم تخزينه فقط.
      await _queue.enqueueMissing(
        scope.inboxKind,
        syncResult.newDocumentIds,
      );
    }
    return true;
  }

  /// جلب صادر لجدول معزول (أرشيف الصادر) — replaceAll يستبدل كل الصفوف.
  Future<bool> syncSaderIsolatedInbox({
    required SaderInboxScope scope,
    String? fromDate,
    String? toDate,
    required bool replaceAll,
  }) {
    return _enqueueSync(
      () => _syncSaderIsolatedInbox(
        scope: scope,
        fromDate: fromDate,
        toDate: toDate,
        replaceAll: replaceAll,
      ),
    );
  }

  Future<bool> _syncSaderIsolatedInbox({
    required SaderInboxScope scope,
    String? fromDate,
    String? toDate,
    required bool replaceAll,
  }) async {
    if (!_isOnline) return false;

    final token = _services.sharedPreferences.getString('token') ?? '';
    if (token.isEmpty) return false;

    final api = Get.find<IApiService>();
    final apiSw = Stopwatch()..start();
    final result = await api.getSaderArchiveDocuments(
      token,
      fromDate: fromDate,
      toDate: toDate,
    );
    debugPrint(
      '[SADER-ISOLATED-API] response ${apiSw.elapsedMilliseconds}ms '
      'ok=${result.isSuccess}',
    );

    if (!result.isSuccess || result.data == null) {
      debugPrint(
        '[SADER-ISOLATED-API] فشل جلب ${scope.documentsTable}: ${result.error}',
      );
      return false;
    }

    final dbSw = Stopwatch()..start();
    final syncResult = await _metadata.syncSaderIsolatedInbox(
      result.data!,
      scope: scope,
      replaceAll: replaceAll,
    );
    debugPrint(
      '[SADER-ISOLATED-API] db ${dbSw.elapsedMilliseconds}ms '
      'stored=${syncResult.newDocuments.length}',
    );

    final docIds = syncResult.newDocumentIds;
    if (replaceAll) {
      try {
        await DocumentFileService.instance.clearScopeFileCache(
          filesTable: scope.filesTable,
          storagePrefKey: scope.storagePrefKey,
        );
        _queue.clearStatusesForKind(scope.inboxKind);
      } catch (e, st) {
        debugPrint('[SADER-ISOLATED] file cache clear failed: $e\n$st');
      }
    }
    unawaited(
      _queue.enqueueMissing(
        scope.inboxKind,
        docIds,
        retryFailed: replaceAll,
      ),
    );
    return true;
  }

  Future<List<NewDocumentInfo>> _syncWared({
    String? fromDate,
    String? toDate,
    bool notify = false,
    bool honorSyncedAway = true,
    bool refreshUi = true,
    bool alertSoundOnNew = false,
  }) async {
    if (!_isOnline) {
      throw InboxSyncException('لا يمكن التحديث في الوضع غير متصل');
    }

    final token = _services.sharedPreferences.getString('token') ?? '';
    if (token.isEmpty) {
      throw InboxSyncException('تعذّر التحديث — لا توجد جلسة صالحة');
    }

    final api = Get.find<IApiService>();
    final result = await api.getWaredDocuments(
      token,
      fromDate: fromDate,
      toDate: toDate,
    );

    if (!result.isSuccess || result.data == null) {
      debugPrint('[WARED-API] فشل جلب الوارد: ${result.error}');
      throw InboxSyncException(
        result.error?.toString().trim().isNotEmpty == true
            ? result.error.toString()
            : 'تعذّر الاتصال بالسيرفر — فشل جلب الوارد',
      );
    }

    SyncResponseLogger.logDocumentsResponse('WARED-API', result.data!);
    final mirrorRange = _resolveRange(
      fromDate: fromDate,
      toDate: toDate,
      resolver: RealApiMapper.resolveWaredDateRange,
    );
    final syncResult = await _metadata.syncWaredDelta(
      result.data!,
      rangeFrom: mirrorRange.from,
      rangeTo: mirrorRange.to,
      honorSyncedAway: honorSyncedAway,
    );
    final newDocs = syncResult.newDocuments
        .map(
          (d) => NewDocumentInfo(
            kind: DocumentInboxKind.wared,
            documentId: d.documentId,
            title: d.title,
          ),
        )
        .toList();

    // قبل _afterWaredSync (بيحدّث الواجهة) حتى الصوت ما يتأخرش عن الظهور.
    if ((notify || alertSoundOnNew) && newDocs.isNotEmpty) {
      NewDocumentNotifier.alertSoundSoon();
    }

    await _afterWaredSync(syncResult.newDocumentIds);
    if (refreshUi) {
      await _refreshInboxes();
    }
    if (notify && newDocs.isNotEmpty) {
      NewDocumentNotifier.showSnackbarOnly(newDocs);
    }

    return newDocs;
  }

  Future<List<NewDocumentInfo>> _syncSader({
    String? fromDate,
    String? toDate,
    bool notify = false,
    bool refreshUi = true,
    bool alertSoundOnNew = false,
  }) async {
    if (!_isOnline) {
      throw InboxSyncException('لا يمكن التحديث في الوضع غير متصل');
    }

    final token = _services.sharedPreferences.getString('token') ?? '';
    if (token.isEmpty) {
      throw InboxSyncException('تعذّر التحديث — لا توجد جلسة صالحة');
    }

    final api = Get.find<IApiService>();
    final result = await api.getSaderDocuments(
      token,
      fromDate: fromDate,
      toDate: toDate,
    );

    if (!result.isSuccess || result.data == null) {
      debugPrint('[SADER-API] فشل جلب الصادر: ${result.error}');
      throw InboxSyncException(
        result.error?.toString().trim().isNotEmpty == true
            ? result.error.toString()
            : 'تعذّر الاتصال بالسيرفر — فشل جلب الصادر',
      );
    }

    SyncResponseLogger.logDocumentsResponse('SADER-API', result.data!);
    final mirrorRange = _resolveRange(
      fromDate: fromDate,
      toDate: toDate,
      resolver: RealApiMapper.resolveSaderDateRange,
    );
    final syncResult = await _metadata.syncSaderDelta(
      result.data!,
      rangeFrom: mirrorRange.from,
      rangeTo: mirrorRange.to,
    );
    final newDocs = syncResult.newDocuments
        .map(
          (d) => NewDocumentInfo(
            kind: DocumentInboxKind.sader,
            documentId: d.documentId,
            title: d.title,
          ),
        )
        .toList();

    if ((notify || alertSoundOnNew) && newDocs.isNotEmpty) {
      NewDocumentNotifier.alertSoundSoon();
    }

    await _afterSaderSync(syncResult.newDocumentIds);
    if (refreshUi) {
      await _refreshInboxes();
    }
    if (notify && newDocs.isNotEmpty) {
      NewDocumentNotifier.showSnackbarOnly(newDocs);
    }

    return newDocs;
  }

  Future<void> _afterWaredSync(List<String> newDocIds) async {
    final docIds = <String>{...newDocIds};
    if (Get.isRegistered<InboxControllerWared>()) {
      final inbox = Get.find<InboxControllerWared>();
      await inbox.reloadFromDbAfterSync();
      docIds.addAll(inbox.documents.map((d) => d.documentId));
    }
    if (docIds.isNotEmpty) {
      await _queue.enqueueMissing(
        DocumentInboxKind.wared,
        docIds,
        prioritize: true,
      );
    }
  }

  Future<void> _afterSaderSync(List<String> newDocIds) async {
    final docIds = <String>{...newDocIds};
    if (Get.isRegistered<InboxControllerSader>()) {
      final inbox = Get.find<InboxControllerSader>();
      await inbox.reloadFromDbAfterSync();
      docIds.addAll(inbox.documents.map((d) => d.documentId));
    }
    if (docIds.isNotEmpty) {
      await _queue.enqueueMissing(
        DocumentInboxKind.sader,
        docIds,
        prioritize: true,
      );
    }
  }

  Future<void> _refreshInboxes() async {
    if (Get.isRegistered<InboxControllerWared>()) {
      await Get.find<InboxControllerWared>().reloadFromDbAfterSync();
    }
    if (Get.isRegistered<InboxControllerSader>()) {
      await Get.find<InboxControllerSader>().reloadFromDbAfterSync();
    }
  }
}
