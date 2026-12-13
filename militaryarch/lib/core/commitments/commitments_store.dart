import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:get/get.dart';

import '../api/real_api_mapper.dart';
import '../services/services.dart';
import 'commitment.dart';

/// نتيجة تحديث من السيرفر. الحفظ يتم قبل أي تحديث للشاشة.
class CommitmentsRefreshOutcome {
  const CommitmentsRefreshOutcome({
    required this.saved,
    this.error,
    this.items,
  });

  final bool saved;
  final String? error;
  final List<Commitment>? items;
}

/// آخر وضع للالتزامات. المفتاح لا يُمسح عند تسجيل الخروج.
class CommitmentsStore {
  CommitmentsStore._();

  static const _prefsKey = 'commitments_calendar_cache_v2';
  static final Map<String, Future<CommitmentsRefreshOutcome>> _inFlight = {};
  static final Set<void Function(String ownerId)> _listeners = {};

  static void addListener(void Function(String ownerId) listener) {
    _listeners.add(listener);
  }

  static void removeListener(void Function(String ownerId) listener) {
    _listeners.remove(listener);
  }

  static bool isRefreshing(String ownerId) => _inFlight.containsKey(ownerId);

  /// طلب واحد لكل مستخدم. يكمل ويُحفظ حتى لو الشاشة اتقفلت.
  static Future<CommitmentsRefreshOutcome> track(
    String ownerId,
    Future<CommitmentsRefreshOutcome> Function() run,
  ) {
    if (ownerId.isEmpty) {
      return Future.value(
        const CommitmentsRefreshOutcome(saved: false, error: 'context'),
      );
    }
    final existing = _inFlight[ownerId];
    if (existing != null) return existing;

    final gate = Completer<CommitmentsRefreshOutcome>();
    _inFlight[ownerId] = gate.future;
    unawaited(() async {
      var outcome = const CommitmentsRefreshOutcome(
        saved: false,
        error: 'حدث خطأ أثناء الاتصال بالخادم',
      );
      try {
        outcome = await run();
      } catch (_) {}
      if (identical(_inFlight[ownerId], gate.future)) {
        _inFlight.remove(ownerId);
      }
      if (!gate.isCompleted) gate.complete(outcome);
      _notify(ownerId);
    }());
    return gate.future;
  }

  static void _notify(String ownerId) {
    for (final listener in List<void Function(String)>.of(_listeners)) {
      try {
        listener(ownerId);
      } catch (_) {}
    }
  }

  static Future<bool> hasSaved(String ownerId) async {
    if (ownerId.isEmpty) return false;
    final bucket = _readAll()[ownerId];
    return bucket is Map && bucket['items'] is List;
  }

  static Map<String, dynamic> _readAll() {
    final raw = Get.find<MyServices>().sharedPreferences.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return {};
  }

  static Future<List<Commitment>> load(String ownerId) async {
    if (ownerId.isEmpty) return const [];
    final raw = Get.find<MyServices>().sharedPreferences.getString(_prefsKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return const [];
      final bucket = decoded[ownerId];
      if (bucket is! Map) return const [];
      final items = bucket['items'];
      if (items is! List) return const [];
      return Commitment.decodeList(jsonEncode(items));
    } catch (_) {
      return const [];
    }
  }

  static final ValueNotifier<int> todayCount = ValueNotifier<int>(0);

  /// يُستدعى بعد حفظ نسخة جديدة، لجدولة تذكيرات الالتزام.
  static void Function()? onSaved;

  /// عدّاد تاب الالتزامات يتبع دور المستخدم: المدير يرى التزاماته، والنائب التزاماته.
  static int? viewerRole() {
    final prefs = Get.find<MyServices>().sharedPreferences;
    for (final key in ['login_user', 'user_data']) {
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) continue;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! Map) continue;
        final level = int.tryParse(
          RealApiMapper.normalizeNumericId(
            decoded['mgr_level'] ?? decoded['MGR_LEVEL'],
          ),
        );
        if (level == 1 || level == 2) return level;
      } catch (_) {}
    }
    final stored = int.tryParse(
      RealApiMapper.normalizeNumericId(prefs.getString('mgr_level')),
    );
    if (stored == 1 || stored == 2) return stored;
    return null;
  }

  static int countToday(Iterable<Commitment> items, {int? role}) {
    final now = DateTime.now();
    var count = 0;
    for (final item in items) {
      if (role != null && item.roleLevel != role) continue;
      if (item.day.year == now.year &&
          item.day.month == now.month &&
          item.day.day == now.day) {
        count++;
      }
    }
    return count;
  }

  static void publish(List<Commitment> items) {
    final next = countToday(items, role: viewerRole());
    if (todayCount.value != next) todayCount.value = next;
  }

  static String currentOwnerId() {
    final prefs = Get.find<MyServices>().sharedPreferences;
    for (final key in ['login_user', 'user_data']) {
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) continue;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! Map) continue;
        final nid = RealApiMapper.normalizeNumericId(decoded['nid']);
        if (nid.isNotEmpty) return nid;
        final username = decoded['username']?.toString().trim() ?? '';
        if (username.isNotEmpty) return username;
      } catch (_) {}
    }
    return '';
  }

  static Future<void> refreshTodayCount() async {
    publish(await load(currentOwnerId()));
  }

  static Future<void> save(String ownerId, List<Commitment> items) async {
    if (ownerId.isEmpty) return;
    final prefs = Get.find<MyServices>().sharedPreferences;
    final all = _readAll();
    all[ownerId] = {
      'savedAt': DateTime.now().toIso8601String(),
      'items': [for (final item in items) item.toJson()],
    };
    await prefs.setString(_prefsKey, jsonEncode(all));
    publish(items);
    onSaved?.call();
  }
}
