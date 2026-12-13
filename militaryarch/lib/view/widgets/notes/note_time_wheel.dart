import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// يبني نقرة قصيرة (ترس/ratchet) كملف WAV في الذاكرة — مفيش ملف صوت إضافي.
Uint8List buildTickWav({int sampleRate = 22050, int millis = 40}) {
  final samples = sampleRate * millis ~/ 1000;
  final data = ByteData(44 + samples * 2);
  void ascii(int offset, String s) {
    for (var i = 0; i < s.length; i++) {
      data.setUint8(offset + i, s.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  data.setUint32(4, 36 + samples * 2, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  data.setUint32(16, 16, Endian.little);
  data.setUint16(20, 1, Endian.little); // PCM
  data.setUint16(22, 1, Endian.little); // mono
  data.setUint32(24, sampleRate, Endian.little);
  data.setUint32(28, sampleRate * 2, Endian.little);
  data.setUint16(32, 2, Endian.little);
  data.setUint16(34, 16, Endian.little);
  ascii(36, 'data');
  data.setUint32(40, samples * 2, Endian.little);

  var seed = 12345;
  for (var i = 0; i < samples; i++) {
    final t = i / sampleRate;
    seed = (seed * 1103515245 + 12345) & 0x7fffffff;
    final noise = (seed / 0x3fffffff) - 1; // -1..1
    // نقرة حادة سريعة الخفوت + «طَقّة» خشبية منخفضة.
    final click = math.exp(-t / 0.0025) * (0.55 * noise);
    final knock = math.exp(-t / 0.009) * 0.5 * math.sin(2 * math.pi * 1150 * t);
    final v = ((click + knock) * 0.9).clamp(-1.0, 1.0);
    data.setInt16(44 + i * 2, (v * 32767).round(), Endian.little);
  }
  return data.buffer.asUint8List();
}

/// صوت «تك» الترس أثناء لف البكرة + اهتزاز خفيف.
class WheelTickSound {
  WheelTickSound._();

  static final WheelTickSound instance = WheelTickSound._();

  static bool get _supported =>
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android &&
      !Platform.environment.containsKey('FLUTTER_TEST');

  final List<AudioPlayer> _players = [];
  Future<void>? _loading;
  int _next = 0;

  Future<void> _load() async {
    final bytes = buildTickWav();
    for (var i = 0; i < 3; i++) {
      final player = AudioPlayer();
      await player.setReleaseMode(ReleaseMode.stop);
      await player.setVolume(0.8);
      await player.setSource(BytesSource(bytes));
      _players.add(player);
    }
  }

  void tick() {
    HapticFeedback.selectionClick();
    if (!_supported) return;
    unawaited(_play());
  }

  Future<void> _play() async {
    try {
      await (_loading ??= _load());
      if (_players.isEmpty) return;
      final player = _players[_next++ % _players.length];
      await player.seek(Duration.zero);
      await player.resume();
    } catch (_) {
      // الصوت تحسين فقط؛ لو فشل منكمّلش.
    }
  }

  void release() {
    final players = List<AudioPlayer>.of(_players);
    _players.clear();
    _loading = null;
    for (final p in players) {
      unawaited(p.dispose());
    }
  }
}

/// بكرات اختيار الوقت (ساعة : دقيقة + ص/م) زي منبّه الموبايل، مع صوت ترس.
class NoteTimeWheel extends StatefulWidget {
  const NoteTimeWheel({
    super.key,
    required this.initial,
    required this.onChanged,
  });

  final TimeOfDay initial;
  final ValueChanged<TimeOfDay> onChanged;

  @override
  State<NoteTimeWheel> createState() => _NoteTimeWheelState();
}

class _NoteTimeWheelState extends State<NoteTimeWheel> {
  static const _accent = Color(0xFF0D91E8);
  static const _itemExtent = 46.0;

  late final FixedExtentScrollController _hours;
  late final FixedExtentScrollController _minutes;
  late final FixedExtentScrollController _period;
  late int _hour12; // 1..12
  late int _minute;
  late bool _pm;

  @override
  void initState() {
    super.initState();
    final h = widget.initial.hour;
    _hour12 = h % 12 == 0 ? 12 : h % 12;
    _minute = widget.initial.minute;
    _pm = h >= 12;
    _hours = FixedExtentScrollController(initialItem: _hour12 - 1);
    _minutes = FixedExtentScrollController(initialItem: _minute);
    _period = FixedExtentScrollController(initialItem: _pm ? 1 : 0);
  }

  @override
  void dispose() {
    _hours.dispose();
    _minutes.dispose();
    _period.dispose();
    WheelTickSound.instance.release();
    super.dispose();
  }

  void _emit() {
    widget.onChanged(
      TimeOfDay(hour: (_hour12 % 12) + (_pm ? 12 : 0), minute: _minute),
    );
  }

  Widget _wheel({
    required FixedExtentScrollController controller,
    required int count,
    required String Function(int) label,
    required ValueChanged<int> onSelected,
    required String keyName,
    bool loop = true,
    double width = 76,
  }) {
    final children = [
      for (var i = 0; i < count; i++)
        Center(
          child: Text(
            label(i),
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
          ),
        ),
    ];
    return SizedBox(
      width: width,
      child: ListWheelScrollView.useDelegate(
        key: ValueKey(keyName),
        controller: controller,
        itemExtent: _itemExtent,
        diameterRatio: 1.7,
        perspective: 0.004,
        squeeze: 1.1,
        useMagnifier: true,
        magnification: 1.18,
        overAndUnderCenterOpacity: 0.32,
        physics: const FixedExtentScrollPhysics(),
        onSelectedItemChanged: (index) {
          WheelTickSound.instance.tick();
          onSelected(index % count);
          _emit();
        },
        childDelegate: loop
            ? ListWheelChildLoopingListDelegate(children: children)
            : ListWheelChildListDelegate(children: children),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final band = isDark ? const Color(0xFF123B52) : const Color(0xFFE8F2FB);
    // الأرقام والعقارب LTR دايماً (ساعة : دقيقة).
    return Directionality(
      textDirection: TextDirection.ltr,
      child: SizedBox(
        height: _itemExtent * 3.4,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              height: _itemExtent,
              margin: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                color: band,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _accent.withValues(alpha: 0.35)),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _wheel(
                  keyName: 'wheel-hour',
                  controller: _hours,
                  count: 12,
                  label: (i) => '${i + 1}'.padLeft(2, '0'),
                  onSelected: (i) => _hour12 = i + 1,
                ),
                const Text(
                  ':',
                  style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                ),
                _wheel(
                  keyName: 'wheel-minute',
                  controller: _minutes,
                  count: 60,
                  label: (i) => '$i'.padLeft(2, '0'),
                  onSelected: (i) => _minute = i,
                ),
                const SizedBox(width: 8),
                _wheel(
                  keyName: 'wheel-period',
                  controller: _period,
                  count: 2,
                  loop: false,
                  width: 64,
                  label: (i) => i == 0 ? 'ص' : 'م',
                  onSelected: (i) => _pm = i == 1,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
