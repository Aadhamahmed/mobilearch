import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../api/app_mode.dart';
import '../auth/remember_me_session.dart';
import '../services/connection_service.dart';
import 'document_sync_orchestrator.dart';

class InboxPollService extends GetxService {
  static const Duration pollInterval = Duration(minutes: 1);

  Timer? _timer;
  bool _pollInProgress = false;
  bool _enabled = false;

  ConnectionService get _conn => Get.find<ConnectionService>();
  DocumentSyncOrchestrator get _orchestrator =>
      Get.find<DocumentSyncOrchestrator>();

  bool get _canPoll =>
      _enabled &&
      RememberMeSession.hasActiveSession() &&
      _conn.isOnline;

  @override
  void onInit() {
    super.onInit();
    if (RememberMeSession.hasActiveSession()) {
      start();
    }
  }

  void start() {
    stop();
    _enabled = true;
    _pollOnce();
    _timer = Timer.periodic(pollInterval, (_) => _pollOnce());
  }

  void stop() {
    _enabled = false;
    _timer?.cancel();
    _timer = null;
  }

  Future<void> pollNow() => _pollOnce();

  Future<void> _pollOnce() async {
    if (_pollInProgress || !_canPoll) return;

    _pollInProgress = true;
    try {
      await _orchestrator.pollForNewDocuments();
    } on InboxSyncException catch (e) {
      debugPrint('[InboxPoll] $e');
    } catch (e) {
      debugPrint('[InboxPoll] خطأ غير متوقع: $e');
    } finally {
      _pollInProgress = false;
    }
  }

  @override
  void onClose() {
    stop();
    super.onClose();
  }
}
