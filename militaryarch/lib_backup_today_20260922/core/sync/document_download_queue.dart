import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../services/document_file_service.dart';
import 'file_download_status.dart';

class _DownloadTask {
  _DownloadTask({
    required this.kind,
    required this.docId,
    required this.generation,
  });

  final DocumentInboxKind kind;
  final String docId;
  final int generation;

  String get key => kind.queueKey(docId);
}

class DocumentDownloadQueue extends GetxService {
  final RxMap<String, FileDownloadStatus> statuses =
      <String, FileDownloadStatus>{}.obs;

  final Queue<_DownloadTask> _queue = Queue();
  final Set<String> _queuedKeys = {};
  final Map<String, int> _generations = {};
  final Map<String, DateTime> _statusSince = {};

  bool _workerRunning = false;
  static const int _maxConcurrent = 2;
  static const int _maxAttempts = 3;
  static const List<Duration> _retryDelays = [
    Duration(seconds: 2),
    Duration(seconds: 4),
  ];

  /// مهلة اعتبار التحميل «عالق» في الواجهة (أطول من مهلة GETFILES بقليل).
  static const Duration _stuckAfter = Duration(seconds: 100);

  int _activeDownloads = 0;

  FileDownloadStatus statusFor(DocumentInboxKind kind, String docId) {
    return statuses[kind.queueKey(docId)] ?? FileDownloadStatus.notStarted;
  }

  int _bumpGeneration(String key) {
    final next = (_generations[key] ?? 0) + 1;
    _generations[key] = next;
    return next;
  }

  bool _isCurrent(String key, int generation) =>
      (_generations[key] ?? 0) == generation;

  void _setStatus(String key, FileDownloadStatus status) {
    statuses[key] = status;
    _statusSince[key] = DateTime.now();
  }

  void _clearKeyFromQueue(String key) {
    _queuedKeys.remove(key);
    _queue.removeWhere((t) => t.key == key);
  }

  /// يُستدعى عند تسجيل الدخول — يمسح حالات الفشل العالقة في الذاكرة.
  void resetFailedStatuses() {
    final failedKeys = statuses.entries
        .where((e) => e.value == FileDownloadStatus.failed)
        .map((e) => e.key)
        .toList();

    for (final key in failedKeys) {
      statuses.remove(key);
      _statusSince.remove(key);
      _clearKeyFromQueue(key);
    }

    if (failedKeys.isNotEmpty) {
      debugPrint(
        '[DownloadQueue] reset ${failedKeys.length} failed status(es)',
      );
    }
  }

  /// بعد مسح كاش مكاتبة واحدة — رجّع أيقونة التحميل لحالة «لم يبدأ».
  void markCacheCleared(DocumentInboxKind kind, String docId) {
    if (docId.trim().isEmpty) return;
    final key = kind.queueKey(docId);
    _clearKeyFromQueue(key);
    _setStatus(key, FileDownloadStatus.notStarted);
    statuses.refresh();
  }

  /// مسح حالات التحميل لصندوق معيّن (مثلاً بعد تجديد فولدر أرشيض الوارد).
  void clearStatusesForKind(DocumentInboxKind kind) {
    final prefix = '${kind.name}:';
    final keys =
        statuses.keys.where((k) => k.startsWith(prefix)).toList(growable: false);
    for (final key in keys) {
      statuses.remove(key);
      _statusSince.remove(key);
      _generations.remove(key);
      _clearKeyFromQueue(key);
    }
    if (keys.isNotEmpty) {
      statuses.refresh();
      debugPrint(
        '[DownloadQueue] cleared ${keys.length} status(es) for ${kind.name}',
      );
    }
  }

  Future<void> refreshStatusFromDisk(
    DocumentInboxKind kind,
    String docId,
  ) async {
    final key = kind.queueKey(docId);
    final current = statuses[key];

    final hasLocal = await DocumentFileService.instance.hasLocalFile(
      docId: docId,
      filesTable: kind.filesTable,
    );

    if (hasLocal) {
      _setStatus(key, FileDownloadStatus.downloaded);
      return;
    }

    if (current == FileDownloadStatus.downloading ||
        current == FileDownloadStatus.pending) {
      final since = _statusSince[key];
      if (since != null && DateTime.now().difference(since) > _stuckAfter) {
        debugPrint('[DownloadQueue] stuck → failed: $key');
        _bumpGeneration(key);
        _clearKeyFromQueue(key);
        _setStatus(key, FileDownloadStatus.failed);
      }
      return;
    }

    _setStatus(key, FileDownloadStatus.notStarted);
  }

  Future<void> enqueueMissing(
    DocumentInboxKind kind,
    Iterable<String> docIds, {
    bool background = true,
  }) async {
    for (final docId in docIds) {
      if (docId.trim().isEmpty) continue;
      await refreshStatusFromDisk(kind, docId);
      final key = kind.queueKey(docId);
      final status = statuses[key] ?? FileDownloadStatus.notStarted;
      if (status == FileDownloadStatus.downloaded ||
          status == FileDownloadStatus.downloading ||
          status == FileDownloadStatus.pending) {
        continue;
      }
      final gen = _bumpGeneration(key);
      _enqueue(
        _DownloadTask(kind: kind, docId: docId, generation: gen),
      );
    }
  }

  /// إعادة محاولة كل الملفات الفاشلة المسجّلة في الذاكرة.
  Future<void> retryAllFailed() async {
    final tasks = <_DownloadTask>[];
    for (final entry in statuses.entries) {
      if (entry.value != FileDownloadStatus.failed) continue;
      final task = _taskFromKey(entry.key);
      if (task != null) tasks.add(task);
    }

    if (tasks.isEmpty) return;

    debugPrint('[DownloadQueue] retry ${tasks.length} failed download(s)');
    resetFailedStatuses();

    for (final task in tasks) {
      await refreshStatusFromDisk(task.kind, task.docId);
      final status = statuses[task.key] ?? FileDownloadStatus.notStarted;
      if (status == FileDownloadStatus.downloaded ||
          status == FileDownloadStatus.downloading ||
          status == FileDownloadStatus.pending) {
        continue;
      }
      final gen = _bumpGeneration(task.key);
      _enqueue(
        _DownloadTask(
          kind: task.kind,
          docId: task.docId,
          generation: gen,
        ),
      );
    }
  }

  _DownloadTask? _taskFromKey(String key) {
    final sep = key.indexOf(':');
    if (sep <= 0 || sep >= key.length - 1) return null;

    final kindName = key.substring(0, sep);
    final docId = key.substring(sep + 1);
    DocumentInboxKind? kind;
    for (final k in DocumentInboxKind.values) {
      if (k.name == kindName) {
        kind = k;
        break;
      }
    }
    if (kind == null || docId.trim().isEmpty) return null;
    return _DownloadTask(
      kind: kind,
      docId: docId,
      generation: _generations[key] ?? 0,
    );
  }

  /// فتح المكاتبة / تحميل يدوي بأولوية (لا ينتظر الطابور الخلفي).
  ///
  /// افتراضيًا: لو الملف صالح محليًا يرجّع فورًا بدون GETFILES.
  /// [forceRefresh]: إعادة جلب من السيرفر حتى مع وجود كاش
  /// (مسار الضغط المطوّل يمسح الكاش ثم يستدعي هنا).
  Future<bool> downloadNow(
    DocumentInboxKind kind,
    String docId, {
    bool forceRefresh = false,
  }) async {
    if (docId.trim().isEmpty) return false;

    final key = kind.queueKey(docId);

    await DocumentFileService.instance.purgeInvalidMainFiles(
      docId: docId,
      filesTable: kind.filesTable,
    );

    if (!forceRefresh) {
      final hasLocal = await DocumentFileService.instance.hasLocalFile(
        docId: docId,
        filesTable: kind.filesTable,
      );
      if (hasLocal) {
        _setStatus(key, FileDownloadStatus.downloaded);
        debugPrint('[DownloadQueue] downloadNow من الكاش المحلي: $key');
        return true;
      }
    }

    // يلغي نتيجة أي تحميل خلفي جاري لنفس المكاتبة
    final gen = _bumpGeneration(key);
    _clearKeyFromQueue(key);
    _setStatus(key, FileDownloadStatus.downloading);

    debugPrint(
      '[DownloadQueue] downloadNow (GETFILES'
      '${forceRefresh ? " forceRefresh" : ""}): $key',
    );

    try {
      final ok = await DocumentFileService.instance.ensureDocumentFile(
        docId: docId,
        filesTable: kind.filesTable,
        storagePrefKey: kind.storagePrefKey,
        forceRefresh: forceRefresh,
      );

      if (!_isCurrent(key, gen)) {
        return DocumentFileService.instance.hasLocalFile(
          docId: docId,
          filesTable: kind.filesTable,
        );
      }

      final hasLocal = await DocumentFileService.instance.hasLocalFile(
        docId: docId,
        filesTable: kind.filesTable,
      );

      if (ok || hasLocal) {
        _setStatus(key, FileDownloadStatus.downloaded);
        return true;
      }

      _setStatus(key, FileDownloadStatus.failed);
      return false;
    } catch (e) {
      debugPrint('[DownloadQueue] downloadNow error $docId: $e');
      if (_isCurrent(key, gen)) {
        final hasLocal = await DocumentFileService.instance.hasLocalFile(
          docId: docId,
          filesTable: kind.filesTable,
        );
        if (hasLocal) {
          _setStatus(key, FileDownloadStatus.downloaded);
          return true;
        }
        _setStatus(key, FileDownloadStatus.failed);
      }
      return false;
    }
  }

  void _enqueue(_DownloadTask task) {
    if (_queuedKeys.contains(task.key)) return;

    _setStatus(task.key, FileDownloadStatus.pending);
    _queuedKeys.add(task.key);
    _queue.add(task);
    _ensureWorker();
  }

  void _ensureWorker() {
    if (_workerRunning) return;
    _workerRunning = true;
    unawaited(_runWorker());
  }

  Future<void> _runWorker() async {
    while (_queue.isNotEmpty || _activeDownloads > 0) {
      while (_activeDownloads < _maxConcurrent && _queue.isNotEmpty) {
        final task = _queue.removeFirst();
        _queuedKeys.remove(task.key);
        if (!_isCurrent(task.key, task.generation)) {
          continue;
        }
        _activeDownloads++;
        unawaited(_processTask(task));
      }
      await Future.delayed(const Duration(milliseconds: 100));
    }
    _workerRunning = false;
  }

  Future<void> _processTask(_DownloadTask task) async {
    final key = task.key;
    final gen = task.generation;

    try {
      if (!_isCurrent(key, gen)) return;

      for (var attempt = 1; attempt <= _maxAttempts; attempt++) {
        if (!_isCurrent(key, gen)) return;

        if (attempt > 1) {
          _setStatus(key, FileDownloadStatus.pending);
          await Future.delayed(_retryDelays[attempt - 2]);
          if (!_isCurrent(key, gen)) return;
        }

        _setStatus(key, FileDownloadStatus.downloading);

        final ok = await DocumentFileService.instance.ensureDocumentFile(
          docId: task.docId,
          filesTable: task.kind.filesTable,
          storagePrefKey: task.kind.storagePrefKey,
        );

        if (!_isCurrent(key, gen)) return;

        if (ok) {
          _setStatus(key, FileDownloadStatus.downloaded);
          return;
        }

        if (await DocumentFileService.instance.hasLocalFile(
          docId: task.docId,
          filesTable: task.kind.filesTable,
        )) {
          if (!_isCurrent(key, gen)) return;
          _setStatus(key, FileDownloadStatus.downloaded);
          return;
        }

        if (attempt < _maxAttempts) {
          debugPrint(
            '[DownloadQueue] retry $attempt/$_maxAttempts for ${task.docId}',
          );
        }
      }

      if (!_isCurrent(key, gen)) return;
      _setStatus(key, FileDownloadStatus.failed);
      debugPrint(
        '[DownloadQueue] failed after $_maxAttempts attempts: ${task.docId}',
      );
    } catch (e) {
      if (_isCurrent(key, gen)) {
        _setStatus(key, FileDownloadStatus.failed);
      }
      debugPrint('[DownloadQueue] error ${task.docId}: $e');
    } finally {
      _activeDownloads--;
    }
  }
}
