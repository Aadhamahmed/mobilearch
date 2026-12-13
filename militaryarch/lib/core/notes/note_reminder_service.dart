import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:awesome_dialog/awesome_dialog.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../commitments/commitment_reminder_service.dart' show RingingBell;
import '../constant/color.dart';
import '../services/app_settings_service.dart';
import '../services/services.dart';
import 'note_reminder_plan.dart';
import 'notes_store.dart';
import 'user_note.dart';

/// منبّهات «ملاحظاتي». نفس فكرة تذكير الالتزامات:
/// - إشعار مجدول على نظام الأندرويد (AlarmManager) بصوت `calender`، فيشتغل
///   والتطبيق مقفول وبدون إنترنت وبعد إعادة تشغيل الجهاز.
/// - لو التطبيق مفتوح: نافذة بجرس بيهتز وصوت التنبيه.
/// - التكرار (يومي / أيام محددة) بيتم على مستوى النظام بمنطقة الجهاز الزمنية.
class NoteReminderService extends GetxService with WidgetsBindingObserver {
  static const _channelId = 'note_reminders_calender';
  static const _sound = RawResourceAndroidNotificationSound('calender');
  static const _idsKey = 'note_reminder_ids_v1';
  static const _shownKey = 'note_reminder_shown_v1';

  /// علامة تميّز payload المنبّهات عن payload الالتزامات.
  static const _kind = 'note';

  static bool isNotePayload(String? payload) {
    if (payload == null || payload.isEmpty) return false;
    try {
      final decoded = jsonDecode(payload);
      return decoded is Map && decoded['kind'] == _kind;
    } catch (_) {
      return false;
    }
  }

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  final AudioPlayer _player = AudioPlayer();

  Timer? _ticker;
  Timer? _nextFireTimer;
  Future<void> _chain = Future<void>.value();
  List<UserNote> _notes = const [];
  tz.Location _location = tz.UTC;
  bool _ready = false;
  bool _foreground = true;
  bool _permissionAsked = false;
  bool _exactAsked = false;
  bool _dialogOpen = false;
  bool _tzReady = false;
  String? _pendingPayload;

  Future<NoteReminderService> init() async {
    WidgetsBinding.instance.addObserver(this);
    NotesStore.onChanged = () => unawaited(reschedule());
    await _initNotifications();
    await reschedule();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_afterSplash());
    });
    return this;
  }

  /// شاشة البداية بتاخد أربع ثواني؛ بنستنى بعدها قبل ما نعرض أي نافذة.
  Future<void> _afterSplash() async {
    await Future<void>.delayed(const Duration(seconds: 5));
    await onSessionReady();
  }

  /// بعد تسجيل الدخول، أو عند رجوع التطبيق للأمام.
  Future<void> onSessionReady() async {
    await reschedule();
    await _checkPopups();
    await _presentPending();
    _ensureTicker();
  }

  Future<void> stopForLogout() async {
    _stopTimers();
    _pendingPayload = null;
    _dialogOpen = false;
    _notes = const [];
    await _chain;
    await _cancelAll();
  }

  /// يعيد جدولة منبّهات المستخدم الحالي من قاعدة البيانات.
  Future<void> reschedule() {
    _chain = _chain.then((_) async {
      try {
        await _reschedule();
      } catch (error, stack) {
        debugPrint('[NOTE-REMINDER] $error\n$stack');
      }
    });
    return _chain;
  }

  /// يستقبل الضغط على إشعار منبّه (من خدمة الالتزامات اللي بتهيّئ البلجن).
  void handlePayload(String payload) {
    _pendingPayload = payload;
    unawaited(_presentPending());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _foreground = true;
      unawaited(onSessionReady());
      return;
    }
    if (state == AppLifecycleState.inactive) return;
    _foreground = false;
    _stopTimers();
    unawaited(reschedule());
  }

  @override
  void onClose() {
    _stopTimers();
    unawaited(_player.dispose());
    WidgetsBinding.instance.removeObserver(this);
    if (NotesStore.onChanged != null) NotesStore.onChanged = null;
    super.onClose();
  }

  // ---------------------------------------------------------------------
  // الإعداد
  // ---------------------------------------------------------------------

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  SharedPreferences? get _prefs => Get.isRegistered<MyServices>()
      ? Get.find<MyServices>().sharedPreferences
      : null;

  /// البلجن بتتهيّأ مرة واحدة في خدمة الالتزامات (callback واحد للضغط على
  /// الإشعارات)؛ هنا بنعمل قناتنا بس ونقرا لو التطبيق اتفتح من إشعار منبّه.
  Future<void> _initNotifications() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _android?.createNotificationChannel(
        const AndroidNotificationChannel(
          _channelId,
          'منبّهات الملاحظات',
          description: 'تنبيه في موعد منبّه الملاحظة',
          importance: Importance.max,
          playSound: true,
          sound: _sound,
        ),
      );
      final launch = await _plugin.getNotificationAppLaunchDetails();
      final payload = launch?.notificationResponse?.payload;
      if (launch?.didNotificationLaunchApp == true && isNotePayload(payload)) {
        _pendingPayload = payload;
      }
      _ready = true;
    } catch (error, stack) {
      debugPrint('[NOTE-REMINDER] init $error\n$stack');
    }
  }

  Future<void> _ensureTimeZone() async {
    if (!_tzReady) {
      tzdata.initializeTimeZones();
      _tzReady = true;
    }
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      _location = tz.getLocation(info.identifier);
    } catch (_) {
      try {
        _location = tz.getLocation('Africa/Cairo');
      } catch (_) {
        _location = tz.UTC;
      }
    }
  }

  Future<void> _ensurePermission() async {
    if (_permissionAsked) return;
    _permissionAsked = true;
    try {
      await _android?.requestNotificationsPermission();
    } catch (error) {
      debugPrint('[NOTE-REMINDER] permission $error');
    }
  }

  Future<AndroidScheduleMode> _scheduleMode({required bool ask}) async {
    try {
      final can = await _android?.canScheduleExactNotifications();
      if (can == false) {
        if (ask && !_exactAsked) {
          _exactAsked = true;
          await _android?.requestExactAlarmsPermission();
        }
        return AndroidScheduleMode.inexactAllowWhileIdle;
      }
    } catch (_) {}
    return AndroidScheduleMode.exactAllowWhileIdle;
  }

  Future<bool> _soundMuted() async {
    if (!Get.isRegistered<AppSettingsService>()) return false;
    return Get.find<AppSettingsService>().isNoteReminderSoundMuted();
  }

  // ---------------------------------------------------------------------
  // الجدولة
  // ---------------------------------------------------------------------

  Future<void> _reschedule() async {
    final owner = NotesStore.currentOwnerId();
    if (owner.isEmpty) {
      _notes = const [];
      _stopTimers();
      await _cancelAll();
      return;
    }
    final notes = await NotesStore.list(owner);
    _notes = [
      for (final n in notes)
        if (n.reminder != null) n,
    ];
    // +3 ثواني: عشان موعد لسه بيتنفذ في الواجهة ما يتجدولش تاني.
    final planned = planNoteAlarms(
      _notes,
      DateTime.now().add(const Duration(seconds: 3)),
    );
    await _replaceScheduled(owner, planned);
    if (_foreground) {
      _ensureTicker();
      _armNextPopup();
    }
  }

  Future<void> _replaceScheduled(
    String owner,
    List<PlannedNoteAlarm> planned,
  ) async {
    final prefs = _prefs;
    if (prefs == null) return;
    final existing = _readTracked(prefs);
    final now = DateTime.now();
    final kept = <_Tracked>[];
    final keptKeys = <String>{};

    if (_ready && planned.isNotEmpty) {
      await _ensureTimeZone();
      await _ensurePermission();
    }
    final muted = await _soundMuted();
    final mode = await _scheduleMode(ask: planned.isNotEmpty);

    for (final alarm in planned) {
      final key = '${alarm.key}|${_signature(alarm, muted)}';
      final previous = existing.where((e) => e.key == key);
      if (previous.isNotEmpty) {
        kept.add(previous.first);
        keptKeys.add(key);
        continue;
      }
      if (!_ready) continue;
      final id = _notificationId(key);
      if (await _scheduleOne(id, alarm, muted, mode)) {
        kept.add(_Tracked(
          id: id,
          key: key,
          at: alarm.fireAt.toIso8601String(),
          repeating: alarm.repeating,
        ));
        keptKeys.add(key);
      }
    }

    for (final old in existing) {
      if (keptKeys.contains(old.key)) continue;
      final at = DateTime.tryParse(old.at);
      final delivered = !old.repeating && at != null && !at.isAfter(now);
      final expired =
          at == null || now.difference(at) > const Duration(days: 3);
      if (delivered && !expired) {
        // إشعار اتسلّم قريب: نسيبه في الستارة ونفضل متتبّعينه لحد ما يقدم.
        kept.add(old);
        continue;
      }
      if (_ready) {
        try {
          await _plugin.cancel(id: old.id);
        } catch (error) {
          debugPrint('[NOTE-REMINDER] cancel $error');
        }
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

  String _signature(PlannedNoteAlarm alarm, bool muted) {
    final raw = '${alarm.note.reminder?.signature}|${alarm.note.displayTitle}|'
        '${noteAlarmBody(alarm.note)}|$muted|${_location.name}';
    return _hash(raw).toRadixString(16);
  }

  NotificationDetails _details({
    required bool muted,
    required String title,
    required String body,
  }) {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        'منبّهات الملاحظات',
        channelDescription: 'تنبيه في موعد منبّه الملاحظة',
        importance: Importance.max,
        priority: Priority.high,
        category: AndroidNotificationCategory.alarm,
        visibility: NotificationVisibility.public,
        playSound: !muted,
        sound: muted ? null : _sound,
        silent: muted,
        icon: '@mipmap/ic_launcher',
        styleInformation: body.isEmpty
            ? null
            : BigTextStyleInformation(
                body,
                contentTitle: title,
                htmlFormatBigText: false,
                htmlFormatContentTitle: false,
              ),
      ),
    );
  }

  Future<bool> _scheduleOne(
    int id,
    PlannedNoteAlarm alarm,
    bool muted,
    AndroidScheduleMode mode,
  ) async {
    final title = noteAlarmTitle(alarm.note);
    final body = noteAlarmBody(alarm.note);
    final details = _details(muted: muted, title: title, body: body);
    final when = tz.TZDateTime.from(alarm.fireAt, _location);
    final match = switch (alarm.match) {
      NoteAlarmMatch.none => null,
      NoteAlarmMatch.time => DateTimeComponents.time,
      NoteAlarmMatch.weekdayAndTime => DateTimeComponents.dayOfWeekAndTime,
    };
    final payload = jsonEncode({
      'kind': _kind,
      'id': alarm.note.id,
      'title': title,
      'body': body,
      'time': alarm.note.reminder?.timeLabel ?? '',
    });
    for (final m in <AndroidScheduleMode>{
      mode,
      AndroidScheduleMode.inexactAllowWhileIdle,
    }) {
      try {
        await _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body.isEmpty ? null : body,
          scheduledDate: when,
          notificationDetails: details,
          androidScheduleMode: m,
          matchDateTimeComponents: match,
          payload: payload,
        );
        return true;
      } catch (error) {
        debugPrint('[NOTE-REMINDER] schedule($m) $error');
      }
    }
    return false;
  }

  Future<void> _cancelAll() async {
    final prefs = _prefs;
    if (prefs == null) return;
    if (_ready) {
      for (final item in _readTracked(prefs)) {
        try {
          await _plugin.cancel(id: item.id);
        } catch (error) {
          debugPrint('[NOTE-REMINDER] cancel $error');
        }
      }
    }
    await prefs.remove(_idsKey);
  }

  /// يمسح إشعار الستارة بتاع ملاحظة اتعرضت في نافذة، ويعيد الجدولة (عشان
  /// المنبّهات المتكررة ترجع تتجدول للموعد اللي بعده).
  Future<void> _dismissFromShade(String owner, Iterable<String> noteIds) async {
    final prefs = _prefs;
    if (prefs == null || !_ready) return;
    final tracked = _readTracked(prefs);
    final remaining = <_Tracked>[];
    for (final item in tracked) {
      final hit = noteIds.any((id) => item.key.startsWith('$owner|$id|'));
      if (!hit) {
        remaining.add(item);
        continue;
      }
      try {
        await _plugin.cancel(id: item.id);
      } catch (_) {}
    }
    if (remaining.length == tracked.length) return;
    if (remaining.isEmpty) {
      await prefs.remove(_idsKey);
    } else {
      await prefs.setString(
        _idsKey,
        jsonEncode([for (final item in remaining) item.toJson()]),
      );
    }
    unawaited(reschedule());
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

  // ---------------------------------------------------------------------
  // النافذة داخل التطبيق
  // ---------------------------------------------------------------------

  void _ensureTicker() {
    _ticker ??= Timer.periodic(const Duration(seconds: 15), (_) {
      unawaited(_onTick());
    });
    _armNextPopup();
  }

  void _stopTimers() {
    _ticker?.cancel();
    _ticker = null;
    _nextFireTimer?.cancel();
    _nextFireTimer = null;
  }

  Future<void> _onTick() async {
    if (!_foreground) return;
    await _checkPopups();
    _armNextPopup();
  }

  /// يطلق النافذة في لحظة المنبّه بدل ما يستنى دورة الفحص.
  void _armNextPopup() {
    _nextFireTimer?.cancel();
    _nextFireTimer = null;
    if (!_foreground) return;
    final now = DateTime.now();
    DateTime? soonest;
    for (final note in _notes) {
      final at = note.reminder?.nextFire(now);
      if (at != null && (soonest == null || at.isBefore(soonest))) soonest = at;
    }
    if (soonest == null) return;
    final delay = soonest.difference(now);
    if (delay <= Duration.zero) return;
    _nextFireTimer = Timer(delay, () => unawaited(_onTick()));
  }

  Future<void> _checkPopups() async {
    if (_dialogOpen || _notes.isEmpty) return;
    final owner = NotesStore.currentOwnerId();
    if (owner.isEmpty) return;
    final now = DateTime.now();
    final shown = _shownKeys();
    final due = <UserNote>[];
    final dueKeys = <String>[];
    for (final note in _notes) {
      final fire = note.reminder?.latestFire(
        now,
        within: const Duration(minutes: 5),
      );
      if (fire == null) continue;
      final key = '$owner|${note.id}|${fire.toIso8601String()}';
      if (shown.contains(key)) continue;
      due.add(note);
      dueKeys.add(key);
    }
    if (due.isEmpty || Get.key.currentState?.overlay == null) return;
    await _rememberShown(dueKeys);
    unawaited(_dismissFromShade(owner, [for (final n in due) n.id]));
    _showNotices(
      [for (final n in due) _Notice.fromNote(n)],
      playSound: true,
    );
  }

  Future<void> _presentPending() async {
    final payload = _pendingPayload;
    if (payload == null || payload.isEmpty || _dialogOpen) return;
    if (Get.key.currentState?.overlay == null) return;
    _pendingPayload = null;
    Map<String, dynamic> map;
    try {
      map = Map<String, dynamic>.from(jsonDecode(payload) as Map);
    } catch (_) {
      return;
    }
    final owner = NotesStore.currentOwnerId();
    final id = map['id']?.toString() ?? '';
    UserNote? note;
    if (owner.isNotEmpty && id.isNotEmpty) {
      for (final n in await NotesStore.list(owner)) {
        if (n.id == id) note = n;
      }
    }
    if (note != null) {
      final fire = note.reminder?.latestFire(
        DateTime.now(),
        within: const Duration(minutes: 30),
      );
      if (fire != null) {
        await _rememberShown(['$owner|${note.id}|${fire.toIso8601String()}']);
      }
      unawaited(_dismissFromShade(owner, [note.id]));
    }
    _showNotices(
      [
        note != null
            ? _Notice.fromNote(note)
            : _Notice(
                title: map['title']?.toString() ?? '',
                timeLabel: map['time']?.toString() ?? '',
              ),
      ],
      playSound: false,
    );
  }

  Future<void> _playSound() async {
    try {
      if (await _soundMuted()) return;
      await _player.stop();
      await _player.setReleaseMode(ReleaseMode.stop);
      await _player.setVolume(1);
      unawaited(_player.play(AssetSource('sounds/calender.mp3')));
    } catch (_) {}
  }

  void _stopSound() {
    unawaited(() async {
      try {
        await _player.stop();
      } catch (_) {}
    }());
  }

  void _showNotices(List<_Notice> notices, {required bool playSound}) {
    if (notices.isEmpty || _dialogOpen) return;
    final context = Get.overlayContext ?? Get.context;
    if (context == null || !context.mounted) return;
    _dialogOpen = true;
    if (playSound) unawaited(_playSound());
    final width = Get.width;
    unawaited(
      AwesomeDialog(
        context: context,
        width: width > 700 ? 560 : width * 0.86,
        dialogType: DialogType.noHeader,
        customHeader: const RingingBell(),
        animType: AnimType.bottomSlide,
        dismissOnTouchOutside: false,
        body: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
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
        btnOkOnPress: _stopSound,
        onDismissCallback: (_) => _stopSound(),
      ).show().whenComplete(() {
        _dialogOpen = false;
        unawaited(_presentPending());
      }),
    );
  }

  // ---------------------------------------------------------------------
  // ما اتعرضش قبل كده
  // ---------------------------------------------------------------------

  Set<String> _shownKeys() {
    final prefs = _prefs;
    if (prefs == null) return {};
    final now = DateTime.now();
    final keys = <String>{};
    for (final row in _readShown(prefs)) {
      final at = DateTime.tryParse(row['at'] ?? '');
      if (at == null || now.difference(at) > const Duration(days: 3)) continue;
      keys.add(row['k'] ?? '');
    }
    return keys;
  }

  Future<void> _rememberShown(List<String> keys) async {
    final prefs = _prefs;
    if (prefs == null) return;
    final now = DateTime.now();
    final rows = [
      for (final row in _readShown(prefs))
        if (DateTime.tryParse(row['at'] ?? '') case final at?
            when now.difference(at) <= const Duration(days: 3))
          row,
      for (final k in keys) {'k': k, 'at': now.toIso8601String()},
    ];
    await prefs.setString(_shownKey, jsonEncode(rows));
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

  static int _hash(String value) {
    var hash = 0x811c9dc5;
    for (final unit in value.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0x7fffffff;
    }
    return hash;
  }

  static int _notificationId(String key) {
    final hash = _hash(key);
    return hash == 0 ? 1 : hash;
  }
}

class _Tracked {
  const _Tracked({
    required this.id,
    required this.key,
    required this.at,
    required this.repeating,
  });

  final int id;
  final String key;
  final String at;
  final bool repeating;

  Map<String, dynamic> toJson() =>
      {'id': id, 'key': key, 'at': at, 'rep': repeating ? 1 : 0};

  static _Tracked? fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final key = json['key']?.toString() ?? '';
    final at = json['at']?.toString() ?? '';
    final parsed = id is int ? id : int.tryParse('$id');
    if (parsed == null || key.isEmpty || at.isEmpty) return null;
    return _Tracked(
      id: parsed,
      key: key,
      at: at,
      repeating: json['rep'] == 1,
    );
  }
}

class _Notice {
  const _Notice({
    required this.title,
    required this.timeLabel,
  });

  /// النافذة بتعرض عنوان الملاحظة بس (من غير نص إضافي).
  factory _Notice.fromNote(UserNote note) => _Notice(
        title: noteAlarmTitle(note),
        timeLabel: note.reminder?.timeLabel ?? '',
      );

  final String title;
  final String timeLabel;
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.notice});

  final _Notice notice;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = isDark ? Colors.white : const Color(0xFF122033);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0C2C42) : const Color(0xFFF4F7FB),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: AppColor.primaryColor.withValues(alpha: 0.28),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          if (notice.timeLabel.isNotEmpty) ...[
            Container(
              width: 104,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 6),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF12384F) : Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                notice.timeLabel,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: AppColor.primaryColor,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  notice.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: titleColor,
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
