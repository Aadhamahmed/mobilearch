import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/api/app_mode.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/core/services/connection_service.dart';
import 'package:newmsdcarcheive/core/voice/voice_transcription_service.dart';

/// دايلوج تسجيل: بدء → إيقاف → تعديل النص → حفظ لإنزال البوكس.
class VoiceNoteRecordDialog extends StatefulWidget {
  const VoiceNoteRecordDialog({super.key});

  static Future<String?> show(BuildContext context) {
    final isOffline = !Get.isRegistered<ConnectionService>() ||
        Get.find<ConnectionService>().currentMode.value == AppMode.offline;
    if (isOffline) {
      showStatusSnackbar('الميكروفون', voiceMicOfflineMessage, isSuccess: false, isBottom: true);
      return Future.value(null);
    }
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const VoiceNoteRecordDialog(),
    );
  }

  @override
  State<VoiceNoteRecordDialog> createState() => _VoiceNoteRecordDialogState();
}

enum _VoiceNotePhase { idle, recording, uploading, review }

class _VoiceNoteRecordDialogState extends State<VoiceNoteRecordDialog>
    with SingleTickerProviderStateMixin {
  final Object _session = Object();
  final TextEditingController _textController = TextEditingController();
  late final AnimationController _pulse;
  _VoiceNotePhase _phase = _VoiceNotePhase.idle;

  VoiceTranscriptionService get _service => VoiceTranscriptionService.instance;

  bool get _isOffline =>
      !Get.isRegistered<ConnectionService>() ||
      Get.find<ConnectionService>().currentMode.value == AppMode.offline;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
  }

  @override
  void dispose() {
    if (_phase == _VoiceNotePhase.recording) {
      _service.cancelRecording();
    }
    _pulse.dispose();
    _textController.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_isOffline) {
      showStatusSnackbar(
        'الميكروفون',
        voiceMicOfflineMessage,
        isSuccess: false,
        isBottom: true,
      );
      return;
    }
    try {
      await _service.startRecording(_session);
      if (!mounted) return;
      setState(() => _phase = _VoiceNotePhase.recording);
    } on VoiceTranscriptionException catch (e) {
      if (!mounted) return;
      showStatusSnackbar('التسجيل الصوتي', e.message, isSuccess: false, isBottom: true);
    } catch (_) {
      if (!mounted) return;
      showStatusSnackbar('التسجيل الصوتي', 'تعذّر بدء التسجيل', isSuccess: false, isBottom: true);
    }
  }

  Future<void> _stop() async {
    setState(() => _phase = _VoiceNotePhase.uploading);
    try {
      final text = await _service.stopAndTranscribe();
      if (!mounted) return;
      _textController.text = text;
      setState(() => _phase = _VoiceNotePhase.review);
    } on VoiceTranscriptionException catch (e) {
      if (!mounted) return;
      setState(() => _phase = _VoiceNotePhase.idle);
      showStatusSnackbar('التحويل الصوتي', e.message, isSuccess: false, isBottom: true);
    } catch (_) {
      if (!mounted) return;
      setState(() => _phase = _VoiceNotePhase.idle);
      showStatusSnackbar(
        'التحويل الصوتي',
        'تعذّر تحويل التسجيل إلى نص',
        isSuccess: false,
        isBottom: true,
      );
    }
  }

  void _save() {
    final text = _textController.text.trim();
    if (text.isEmpty) {
      showStatusSnackbar('تنبيه', 'لا يوجد نص للحفظ', isSuccess: false, isBottom: true);
      return;
    }
    Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final recording = _phase == _VoiceNotePhase.recording;
    final reviewing = _phase == _VoiceNotePhase.review;
    final uploading = _phase == _VoiceNotePhase.uploading;

    return Dialog(
      backgroundColor: isDark ? const Color(0xFF1E3A4A) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(Icons.mic, color: VoiceNoteRecordDialogStyles.micColor),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'تأشيرة صوتية',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontWeight: FontWeight.bold,
                        fontSize: 18,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: uploading
                        ? null
                        : () {
                            if (recording) _service.cancelRecording();
                            Navigator.of(context).pop();
                          },
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 140,
                child: Center(
                  child: _MicPulse(
                    animation: _pulse,
                    recording: recording,
                    color: recording
                        ? AppColor.errorColor
                        : VoiceNoteRecordDialogStyles.micColor,
                  ),
                ),
              ),
              if (!reviewing) ...[
                const SizedBox(height: 8),
                Text(
                  uploading
                      ? 'جاري التحويل...'
                      : recording
                          ? 'جاري التسجيل — اضغط لإيقاف'
                          : 'اضغط بدء للتسجيل',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontFamily: 'Cairo'),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: uploading
                        ? null
                        : recording
                            ? _stop
                            : _start,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: recording
                          ? AppColor.errorColor
                          : VoiceNoteRecordDialogStyles.micColor,
                      foregroundColor: Colors.white,
                    ),
                    child: uploading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            recording ? 'إيقاف' : 'بدء',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                  ),
                ),
              ] else ...[
                TextField(
                  controller: _textController,
                  maxLines: 4,
                  textDirection: TextDirection.rtl,
                  decoration: const InputDecoration(
                    labelText: 'النص',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          _textController.clear();
                          setState(() => _phase = _VoiceNotePhase.idle);
                        },
                        child: const Text(
                          'إعادة التسجيل',
                          style: TextStyle(fontFamily: 'Cairo'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _save,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColor.primaryColor,
                          foregroundColor: Colors.white,
                        ),
                        child: const Text(
                          'حفظ',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class VoiceNoteRecordDialogStyles {
  static const Color micColor = Color(0xFFF57C00);
}

class _MicPulse extends StatelessWidget {
  const _MicPulse({
    required this.animation,
    required this.recording,
    required this.color,
  });

  final Animation<double> animation;
  final bool recording;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        return SizedBox(
          width: 130,
          height: 130,
          child: Stack(
            alignment: Alignment.center,
            children: [
              for (var i = 0; i < 3; i++)
                _ring(i, animation.value, color, recording),
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  recording ? Icons.mic : Icons.mic_none,
                  size: 34,
                  color: color,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _ring(int index, double t, Color color, bool recording) {
    final phase = (t + index * 0.28) % 1.0;
    final size = 54 + phase * (recording ? 76 : 58);
    final opacity = (1 - phase) * (recording ? 0.45 : 0.28);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: color.withValues(alpha: opacity.clamp(0.0, 1.0)),
          width: 2,
        ),
      ),
    );
  }
}
