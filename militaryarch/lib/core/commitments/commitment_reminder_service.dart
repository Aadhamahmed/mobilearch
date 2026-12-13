import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:awesome_dialog/awesome_dialog.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../constant/color.dart';
import '../services/app_settings_service.dart';
import '../notes/note_reminder_service.dart';
import '../services/services.dart';
import 'commitment_reminder_plan.dart';
import 'commitments_store.dart';

/// نافذة تذكير والالتزام مفتوح، وإشعار الستارة فقط والتطبيق مش في المقدمة.
class CommitmentReminderService extends GetxService with WidgetsBindingObserver {
  static const _channelId = 'commitment_reminders_calender';
  static const _calendarSound = RawResourceAndroidNotificationSound('calender');
  static const _idsKey = 'commitment_reminder_ids_v1';
  static const _shownKey = 'commitment_reminder_shown_v1';

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final AudioPlayer _calendarPlayer = AudioPlayer();
  Timer? _timer;
  Timer? _nextFireTimer;
  Future<void> _chain = Future<void>.value();
  bool _appInForeground = true;
  bool _notificationsReady = false;
  bool _permissionRequested = false;
  bool _dialogOpen = false;
  String? _pendingPayload;
  bool _timeZonesReady = false;

  Future<CommitmentReminderService> init() async {
    WidgetsBinding.instance.addObserver(this);
    CommitmentsStore.onSaved = () {
      unawaited(rescheduleFromCache());
    };
    await _initNotifications();
    await rescheduleFromCache();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_afterSplash());
    });
    return this;
  }

  /// شاشة البداية بتقعد أربع ثواني. النافذة تتفحص بعدها عشان متنشفش مع التنقّل.
  Future<void> _afterSplash() async {
    await Future<void>.delayed(const Duration(seconds: 5));
    final role = CommitmentsStore.viewerRole();
    if (CommitmentsStore.currentOwnerId().isEmpty || (role != 1 && role != 2)) {
      return;
    }
    await _ensurePermission();
    await _checkPopups();
    _presentPending(playSound: false);
    _ensureTicker();
  }

  /// بعد تسجيل الدخول، أو عند رجوع التطبيق للأمام.
  Future<void> onSessionReady() async {
    await _ensurePermission();
    await rescheduleFromCache();
    await _checkPopups();
    _presentPending(playSound: false);
    if (CommitmentsStore.currentOwnerId().isNotEmpty &&
        CommitmentsStore.viewerRole() != null) {
      _ensureTicker();
    }
  }

  Future<void> stopForLogout() async {
    _stopTicker();
    _pendingPayload = null;
    _dialogOpen = false;
    await _cancelScheduled();
  }

  Future<void> rescheduleFromCache() {
    _chain = _chain.then((_) async {
      try {
        await _reschedule();
      } catch (error, stack) {
        debugPrint('[COMMITMENT-REMINDER] $error\n$stack');
      }
    });
    return _chain;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _appInForeground = true;
      unawaited(onSessionReady());
      return;
    }
    // سحب الستارة أو حوار النظام لسه داخل التطبيق.
    if (state == AppLifecycleState.inactive) return;
    _appInForeground = false;
    _stopTicker();
    unawaited(rescheduleFromCache());
  }

  @override
  void onClose() {
    _stopTicker();
    unawaited(_calendarPlayer.dispose());
    WidgetsBinding.instance.removeObserver(this);
    if (CommitmentsStore.onSaved != null) {
      CommitmentsStore.onSaved = null;
    }
    super.onClose();
  }

  Future<void> _reschedule() async {
    final owner = CommitmentsStore.currentOwnerId();
    final role = CommitmentsStore.viewerRole();
    if (owner.isEmpty || (role != 1 && role != 2)) {
      _stopTicker();
      await _cancelScheduled();
      return;
    }
    final items = await CommitmentsStore.load(owner);
    final planned = planCommitmentReminders(
      items: items,
      role: role,
      now: DateTime.now(),
    );
    await _replaceScheduled(owner, planned);
    if (_appInForeground) {
      unawaited(_armNextPopup());
    }
  }

  Future<void> _initNotifications() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      _ensureTimeZones();
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        ),
        onDidReceiveNotificationResponse: _onNotificationResponse,
      );
      final android = _androidPlugin;
      await android?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          'تذكير الالتزامات',
          description: 'تنبيه قبل موعد الالتزام',
          importance: Importance.max,
          playSound: true,
          sound: _calendarSound,
        ),
      );
      final launch = await _plugin.getNotificationAppLaunchDetails();
      final launchPayload = launch?.notificationResponse?.payload;
      // إشعارات منبّهات الملاحظات بتتعالج في NoteReminderService.
      if (launch?.didNotificationLaunchApp == true &&
          !NoteReminderService.isNotePayload(launchPayload)) {
        _pendingPayload = launchPayload;
      }
      _notificationsReady = true;
    } catch (error, stack) {
      debugPrint('[COMMITMENT-REMINDER] init $error\n$stack');
    }
  }

  void _onNotificationResponse(NotificationResponse response) {
    final payload = response.payload;
    if (payload == null || payload.isEmpty) return;
    if (NoteReminderService.isNotePayload(payload)) {
      if (Get.isRegistered<NoteReminderService>()) {
        Get.find<NoteReminderService>().handlePayload(payload);
      }
      return;
    }
    _pendingPayload = payload;
    _presentPending(playSound: false);
  }

  AndroidFlutterLocalNotificationsPlugin? get _androidPlugin =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  void _ensureTimeZones() {
    if (_timeZonesReady) return;
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.UTC);
    _timeZonesReady = true;
  }

  Future<void> _replaceScheduled(
    String owner,
    List<PlannedCommitmentReminder> planned,
  ) async {
    final prefs = _prefs;
    if (prefs == null) return;
    final existing = _readTracked(prefs);
    final now = DateTime.now();
    final kept = <_Tracked>[];
    final keptKeys = <String>{};

    if (_notificationsReady) {
      await _ensurePermission();
    }
    final muted = await _soundMuted();
    final mode = await _scheduleMode();

    for (final reminder in planned) {
      final key = '$owner|${reminder.key}|calender|v4|${muted ? 'off' : 'on'}';
      final at = reminder.fireAt.toIso8601String();
      final previous = existing.where((item) => item.key == key && item.at == at);
      if (previous.isNotEmpty) {
        kept.add(previous.first);
        keptKeys.add(key);
        continue;
      }
      if (!_notificationsReady) continue;
      final id = _notificationId(key);
      final scheduled = await _scheduleOne(
        id: id,
        reminder: reminder,
        muted: muted,
        mode: mode,
      );
      if (scheduled) {
        kept.add(_Tracked(id: id, key: key, at: at));
        keptKeys.add(key);
      }
    }

    for (final old in existing) {
      if (keptKeys.contains(old.key)) continue;
      final at = DateTime.tryParse(old.at);
      final stillPending = at != null && at.isAfter(now);
      final expired = at == null || now.difference(at) > const Duration(days: 3);
      if ((stillPending || expired) && _notificationsReady) {
        await _plugin.cancel(id: old.id);
      } else if (!expired) {
        kept.add(old);
      }
    }

    if (kept.isEmpty) {
      await prefs.remove(_idsKey);
      return;
    }
    await prefs.setString(
      _idsKey,
      jsonEncode([for (final item in kept) item.toJson()]),
    );
  }

  NotificationDetails _details({
    required bool muted,
    String? title,
    String? body,
  }) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        'تذكير الالتزامات',
        channelDescription: 'تنبيه قبل موعد الالتزام',
        importance: Importance.max,
        priority: Priority.high,
        category: AndroidNotificationCategory.alarm,
        visibility: NotificationVisibility.public,
        playSound: !muted,
        sound: muted ? null : _calendarSound,
        silent: muted,
        icon: '@mipmap/ic_launcher',
        styleInformation: body != null
            ? BigTextStyleInformation(
                body,
                contentTitle: title,
                htmlFormatBigText: false,
                htmlFormatContentTitle: false,
              )
            : null,
      ),
    );
  }

  Future<bool> _scheduleOne({
    required int id,
    required PlannedCommitmentReminder reminder,
    required bool muted,
    required AndroidScheduleMode mode,
  }) async {
    final title = _notificationTitle(reminder.slot);
    final expandedBody = _body(reminder);
    final collapsedBody = _collapsedBody(reminder);
    final details = _details(muted: muted, title: title, body: expandedBody);
    final when = tz.TZDateTime.from(reminder.fireAt, tz.UTC);
    final payload = jsonEncode(_payload(reminder));
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: collapsedBody,
        scheduledDate: when,
        notificationDetails: details,
        androidScheduleMode: mode,
        payload: payload,
      );
      return true;
    } catch (error) {
      debugPrint('[COMMITMENT-REMINDER] schedule $error');
      if (mode != AndroidScheduleMode.exactAllowWhileIdle) return false;
    }
    try {
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: collapsedBody,
        scheduledDate: when,
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        payload: payload,
      );
      return true;
    } catch (error, stack) {
      debugPrint('[COMMITMENT-REMINDER] fallback $error\n$stack');
      return false;
    }
  }

  Future<void> _cancelScheduled() async {
    final prefs = _prefs;
    if (prefs == null) return;
    if (_notificationsReady) {
      for (final item in _readTracked(prefs)) {
        try {
          await _plugin.cancel(id: item.id);
        } catch (error) {
          debugPrint('[COMMITMENT-REMINDER] cancel $error');
        }
      }
    }
    await prefs.remove(_idsKey);
  }

  List<_Tracked> _readTracked(SharedPreferences prefs) {
    final raw = prefs.getString(_idsKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return [
        for (final item in decoded)
          if (item is Map) _Tracked.fromJson(Map<String, dynamic>.from(item)),
      ].whereType<_Tracked>().toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> _ensurePermission() async {
    if (_permissionRequested) return;
    _permissionRequested = true;
    try {
      await _androidPlugin?.requestNotificationsPermission();
      final canExact = await _androidPlugin?.canScheduleExactNotifications();
      if (canExact == false) {
        await _androidPlugin?.requestExactAlarmsPermission();
      }
    } catch (error) {
      debugPrint('[COMMITMENT-REMINDER] permission $error');
    }
  }

  Future<AndroidScheduleMode> _scheduleMode() async {
    try {
      final can = await _androidPlugin?.canScheduleExactNotifications();
      if (can == false) return AndroidScheduleMode.inexactAllowWhileIdle;
    } catch (_) {}
    return AndroidScheduleMode.exactAllowWhileIdle;
  }

  Future<bool> _soundMuted() async {
    if (!Get.isRegistered<AppSettingsService>()) return false;
    return Get.find<AppSettingsService>().isCommitmentSoundMuted();
  }

  /// يمسح إشعار الستارة للتنبيهات التي حان وقتها الآن ويتم عرضها في نافذة حوار التطبيق
  void _dismissDeliveredFromShade(
    String owner,
    List<PlannedCommitmentReminder> reminders,
  ) {
    if (!_notificationsReady) return;
    for (final reminder in reminders) {
      for (final state in const ['on', 'off']) {
        final key = '$owner|${reminder.key}|calender|v4|$state';
        final id = _notificationId(key);
        try {
          _plugin.cancel(id: id);
        } catch (_) {}
      }
    }
  }

  Future<void> _checkPopups() async {
    if (_dialogOpen) return;
    final owner = CommitmentsStore.currentOwnerId();
    final role = CommitmentsStore.viewerRole();
    if (owner.isEmpty || (role != 1 && role != 2)) return;
    final items = await CommitmentsStore.load(owner);
    final shown = await _shownKeys(owner);
    final due = dueCommitmentPopups(
      items: items,
      role: role,
      now: DateTime.now(),
      alreadyShown: shown,
    );
    if (due.isEmpty || _dialogOpen || Get.key.currentState?.overlay == null) {
      return;
    }
    await _rememberShown(owner, due);
    _dismissDeliveredFromShade(owner, due);
    _showNotices(
      [for (final reminder in due) _noticeFromPlan(reminder)],
      playSound: true,
    );
  }

  void _presentPending({required bool playSound}) {
    final payload = _pendingPayload;
    if (payload == null || payload.isEmpty || _dialogOpen) return;
    if (Get.key.currentState?.overlay == null) return;
    final notice = _noticeFromPayload(payload);
    _pendingPayload = null;
    if (notice == null) return;
    _showNotices([notice], playSound: playSound);
  }

  Future<void> _playCalendarSound() async {
    try {
      if (Get.isRegistered<AppSettingsService>()) {
        final muted =
            await Get.find<AppSettingsService>().isCommitmentSoundMuted();
        if (muted) return;
      }
      await _calendarPlayer.stop();
      await _calendarPlayer.setReleaseMode(ReleaseMode.stop);
      await _calendarPlayer.setVolume(1);
      unawaited(_calendarPlayer.play(AssetSource('sounds/calender.mp3')));
    } catch (_) {}
  }

  void _stopCalendarSound() {
    unawaited(() async {
      try {
        await _calendarPlayer.stop();
      } catch (_) {}
    }());
  }

  void _showNotices(List<_Notice> notices, {required bool playSound}) {
    if (notices.isEmpty || _dialogOpen) return;
    final context = Get.overlayContext ?? Get.context;
    if (context == null || !context.mounted) return;
    _dialogOpen = true;
    if (playSound) unawaited(_playCalendarSound());
    final width = Get.width;
    unawaited(
      AwesomeDialog(
        context: context,
        width: width > 700 ? 640 : width * 0.86,
        dialogType: DialogType.noHeader,
        customHeader: const RingingBell(),
        animType: AnimType.bottomSlide,
        dismissOnTouchOutside: false,
        body: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'تذكير بالالتزام',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppColor.primaryColor,
              ),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: Get.height * 0.38),
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(
                  children: [
                    for (var i = 0; i < notices.length; i++) ...[
                      if (i > 0) const SizedBox(height: 10),
                      _NoticeCard(notice: notices[i]),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
        btnOkText: 'تم',
        btnOkColor: AppColor.primaryColor,
        buttonsTextStyle: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: 16,
        ),
        btnOkOnPress: _stopCalendarSound,
        onDismissCallback: (_) => _stopCalendarSound(),
      ).show().whenComplete(() {
        _dialogOpen = false;
        _presentPending(playSound: false);
      }),
    );
  }

  Future<Set<String>> _shownKeys(String owner) async {
    final prefs = _prefs;
    if (prefs == null) return {};
    final rows = _readShown(prefs);
    final now = DateTime.now();
    final kept = <Map<String, String>>[];
    final keys = <String>{};
    final prefix = '$owner|';
    for (final row in rows) {
      final at = DateTime.tryParse(row['at'] ?? '');
      if (at == null || now.difference(at) > const Duration(days: 3)) continue;
      kept.add(row);
      final key = row['k'] ?? '';
      if (key.startsWith(prefix)) keys.add(key.substring(prefix.length));
    }
    if (kept.length != rows.length) await _writeShown(prefs, kept);
    return keys;
  }

  Future<void> _rememberShown(
    String owner,
    List<PlannedCommitmentReminder> due,
  ) async {
    final prefs = _prefs;
    if (prefs == null) return;
    final rows = _readShown(prefs);
    for (final reminder in due) {
      rows.add({
        'k': '$owner|${reminder.key}',
        'at': reminder.fireAt.toIso8601String(),
      });
    }
    await _writeShown(prefs, rows);
  }

  List<Map<String, String>> _readShown(SharedPreferences prefs) {
    final raw = prefs.getString(_shownKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return [
        for (final item in decoded)
          if (item is Map)
            {
              'k': item['k']?.toString() ?? '',
              'at': item['at']?.toString() ?? '',
            },
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> _writeShown(
    SharedPreferences prefs,
    List<Map<String, String>> rows,
  ) {
    return prefs.setString(_shownKey, jsonEncode(rows));
  }

  SharedPreferences? get _prefs => Get.isRegistered<MyServices>()
      ? Get.find<MyServices>().sharedPreferences
      : null;

  void _ensureTicker() {
    _timer ??= Timer.periodic(const Duration(seconds: 15), (_) {
      unawaited(_onForegroundTick());
    });
    unawaited(_armNextPopup());
  }

  Future<void> _onForegroundTick() async {
    if (!_appInForeground) return;
    await _checkPopups();
    await _armNextPopup();
  }

  /// يطلق النافذة في لحظة التذكير بدل ما يستنى دورة الفحص.
  Future<void> _armNextPopup() async {
    _nextFireTimer?.cancel();
    _nextFireTimer = null;
    if (!_appInForeground) return;
    final owner = CommitmentsStore.currentOwnerId();
    final role = CommitmentsStore.viewerRole();
    if (owner.isEmpty || (role != 1 && role != 2)) return;
    final items = await CommitmentsStore.load(owner);
    final planned = planCommitmentReminders(
      items: items,
      role: role,
      now: DateTime.now(),
    );
    if (planned.isEmpty) return;
    final delay = planned.first.fireAt.difference(DateTime.now());
    if (delay <= Duration.zero) return;
    _nextFireTimer = Timer(delay, () {
      unawaited(_onForegroundTick());
    });
  }

  void _stopTicker() {
    _timer?.cancel();
    _timer = null;
    _nextFireTimer?.cancel();
    _nextFireTimer = null;
  }

  static int _notificationId(String key) {
    var hash = 0x811c9dc5;
    for (final unit in key.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash == 0 ? 1 : hash;
  }

  static String _notificationTitle(CommitmentReminderSlot slot) =>
      commitmentNotificationTitle(slot);

  static String _headline(CommitmentReminderSlot slot) {
    return switch (slot) {
      CommitmentReminderSlot.dayBefore => 'قبل الموعد بـ 24 ساعة',
      CommitmentReminderSlot.twoHoursBefore => 'قبل الموعد بساعتين',
    };
  }

  static String _body(PlannedCommitmentReminder reminder) =>
      commitmentNotificationBody(reminder);

  static String _collapsedBody(PlannedCommitmentReminder reminder) =>
      commitmentNotificationCollapsedBody(reminder);

  static Map<String, String> _payload(PlannedCommitmentReminder reminder) {
    final day = reminder.commitment.day;
    return {
      'slot': reminder.slot.name,
      'title': _clip(reminder.commitment.title, 180),
      'time': reminder.commitment.commitmentTime.trim(),
      'location': _clip(reminder.commitment.location, 80),
      'dress': _clip(reminder.commitment.dressCode, 80),
      'day':
          '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}',
    };
  }

  static _Notice _noticeFromPlan(PlannedCommitmentReminder reminder) {
    final day = reminder.commitment.day;
    return _Notice(
      headline: _headline(reminder.slot),
      soon: reminder.slot == CommitmentReminderSlot.twoHoursBefore,
      title: reminder.commitment.title.trim(),
      time: reminder.commitment.commitmentTime.trim(),
      location: reminder.commitment.location.trim(),
      dressCode: reminder.commitment.dressCode.trim(),
      dayLabel:
          '${day.day.toString().padLeft(2, '0')}/${day.month.toString().padLeft(2, '0')}/${day.year}',
    );
  }

  static _Notice? _noticeFromPayload(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final slot = CommitmentReminderSlot.values.firstWhere(
        (value) => value.name == decoded['slot'],
        orElse: () => CommitmentReminderSlot.dayBefore,
      );
      final day = decoded['day']?.toString() ?? '';
      final parts = day.split('-');
      final dayLabel = parts.length == 3 ? '${parts[2]}/${parts[1]}/${parts[0]}' : day;
      return _Notice(
        headline: _headline(slot),
        soon: slot == CommitmentReminderSlot.twoHoursBefore,
        title: decoded['title']?.toString().trim() ?? '',
        time: decoded['time']?.toString().trim() ?? '',
        location: decoded['location']?.toString().trim() ?? '',
        dressCode: decoded['dress']?.toString().trim() ?? '',
        dayLabel: dayLabel,
      );
    } catch (_) {
      return null;
    }
  }

  static String _clip(String value, int max) {
    final text = value.replaceAll('\n', ' ').trim();
    if (text.length <= max) return text;
    return text.substring(0, max);
  }
}

class _Tracked {
  const _Tracked({required this.id, required this.key, required this.at});

  final int id;
  final String key;
  final String at;

  Map<String, dynamic> toJson() => {'id': id, 'key': key, 'at': at};

  static _Tracked? fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final key = json['key']?.toString() ?? '';
    final at = json['at']?.toString() ?? '';
    final parsed = id is int ? id : int.tryParse('$id');
    if (parsed == null || key.isEmpty || at.isEmpty) return null;
    return _Tracked(id: parsed, key: key, at: at);
  }
}

class _Notice {
  const _Notice({
    required this.headline,
    required this.soon,
    required this.title,
    required this.time,
    required this.location,
    required this.dressCode,
    required this.dayLabel,
  });

  final String headline;
  final bool soon;
  final String title;
  final String time;
  final String location;
  final String dressCode;
  final String dayLabel;

  String get clockLabel {
    final match = RegExp(r'(\d{1,2})\s*:\s*(\d{2})').firstMatch(time.trim());
    if (match == null) return time.trim();
    var hour = int.parse(match.group(1)!);
    final minute = int.parse(match.group(2)!);
    if (minute > 59 || hour > 23) return time.trim();
    if (time.contains('م') && hour < 12) hour += 12;
    if (time.contains('ص') && hour == 12) hour = 0;
    if (hour > 23) return time.trim();
    final isAm = hour < 12;
    final hour12 = hour % 12 == 0 ? 12 : hour % 12;
    final minuteText = minute.toString().padLeft(2, '0');
    return '${isAm ? 'ص' : 'م'} ${hour12.toString().padLeft(2, '0')}:$minuteText';
  }
}

/// جرس بيهتز — بيستخدمه كمان منبّه الملاحظات.
class RingingBell extends StatefulWidget {
  const RingingBell({super.key});

  @override
  State<RingingBell> createState() => _RingingBellState();
}

class _RingingBellState extends State<RingingBell>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _angle;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat();
    _angle = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0, end: -0.32)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 12,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: -0.32, end: 0.28)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 16,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.28, end: -0.18)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 14,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: -0.18, end: 0.08)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 12,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.08, end: 0)
            .chain(CurveTween(curve: Curves.easeIn)),
        weight: 10,
      ),
      TweenSequenceItem(tween: ConstantTween<double>(0), weight: 36),
    ]).animate(_controller);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _angle,
      builder: (context, child) {
        return Transform.rotate(
          angle: _angle.value,
          alignment: const Alignment(0, -0.85),
          child: child,
        );
      },
      child: Container(
        width: 84,
        height: 84,
        alignment: Alignment.center,
        decoration: const BoxDecoration(
          color: AppColor.primaryColor,
          shape: BoxShape.circle,
        ),
        child: const Icon(
          Icons.notifications_active_rounded,
          color: Colors.white,
          size: 44,
        ),
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.notice});

  final _Notice notice;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = notice.soon ? AppColor.warningColor : AppColor.primaryColor;
    final muted = isDark ? const Color(0xFFB7C6D4) : const Color(0xFF5C6B7A);
    final titleColor = isDark ? Colors.white : const Color(0xFF122033);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0C2C42) : const Color(0xFFF4F7FB),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 132,
            alignment: Alignment.center,
            padding: const EdgeInsets.fromLTRB(8, 18, 8, 18),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF12384F) : Colors.white,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  notice.clockLabel,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: accent,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
                if (notice.dayLabel.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    notice.dayLabel,
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    notice.headline,
                    style: TextStyle(
                      color: accent,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (notice.title.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    notice.title,
                    style: TextStyle(
                      color: titleColor,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                    ),
                  ),
                ],
                if (notice.location.isNotEmpty)
                  _NoticeMeta(
                    icon: Icons.location_on_outlined,
                    label: notice.location,
                    color: muted,
                  ),
                if (notice.dressCode.isNotEmpty)
                  _NoticeMeta(
                    icon: Icons.checkroom_outlined,
                    label: notice.dressCode,
                    color: muted,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NoticeMeta extends StatelessWidget {
  const _NoticeMeta({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: color, fontSize: 13, height: 1.3),
            ),
          ),
        ],
      ),
    );
  }
}
