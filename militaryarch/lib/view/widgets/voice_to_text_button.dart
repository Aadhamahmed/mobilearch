import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:newmsdcarcheive/core/api/app_mode.dart';
import 'package:newmsdcarcheive/core/constant/color.dart';
import 'package:newmsdcarcheive/core/functions/check_internet.dart';
import 'package:newmsdcarcheive/core/services/connection_service.dart';
import 'package:newmsdcarcheive/core/voice/voice_transcription_service.dart';

void appendVoiceTranscript(TextEditingController controller, String transcript) {
  final incoming = transcript.trim();
  if (incoming.isEmpty) return;
  final current = controller.text;
  final spacer = current.isEmpty ||
          current.endsWith(' ') ||
          current.endsWith('\n')
      ? ''
      : ' ';
  final next = '$current$spacer$incoming';
  controller.value = TextEditingValue(
    text: next,
    selection: TextSelection.collapsed(offset: next.length),
  );
}

/// زر مايك: تسجيل WAV → رفع على VTT → كتابة النص في الحقل المرتبط.
class VoiceToTextButton extends StatefulWidget {
  const VoiceToTextButton({
    super.key,
    required this.onTranscript,
    this.enabled = true,
    this.compact = false,
    this.showLabel = true,
  });

  final ValueChanged<String> onTranscript;
  final bool enabled;
  final bool compact;
  final bool showLabel;

  static const Color micColor = Color(0xFFF57C00);

  @override
  State<VoiceToTextButton> createState() => _VoiceToTextButtonState();
}

enum _VoiceButtonPhase { idle, recording, uploading }

class _VoiceToTextButtonState extends State<VoiceToTextButton> {
  final Object _session = Object();
  _VoiceButtonPhase _phase = _VoiceButtonPhase.idle;

  VoiceTranscriptionService get _service => VoiceTranscriptionService.instance;

  bool get _isOffline =>
      !Get.isRegistered<ConnectionService>() ||
      Get.find<ConnectionService>().currentMode.value == AppMode.offline;

  Future<void> _toggle() async {
    if (_phase == _VoiceButtonPhase.uploading) return;

    if (_isOffline) {
      if (_phase == _VoiceButtonPhase.recording) {
        await _service.cancelRecording();
        if (mounted) setState(() => _phase = _VoiceButtonPhase.idle);
      }
      showStatusSnackbar(
        'الميكروفون',
        voiceMicOfflineMessage,
        isSuccess: false,
        isBottom: true,
      );
      return;
    }

    if (!widget.enabled) return;

    if (_phase == _VoiceButtonPhase.recording) {
      await _stopAndFill();
      return;
    }

    if (_service.isRecording && _service.activeSession != _session) {
      showStatusSnackbar(
        'التسجيل الصوتي',
        'أوقف التسجيل الحالي أولًا',
        isSuccess: false,
        isBottom: true,
      );
      return;
    }

    try {
      await _service.startRecording(_session);
      if (!mounted) return;
      setState(() => _phase = _VoiceButtonPhase.recording);
    } on VoiceTranscriptionException catch (e) {
      if (!mounted) return;
      showStatusSnackbar('التسجيل الصوتي', e.message, isSuccess: false, isBottom: true);
    } catch (_) {
      if (!mounted) return;
      showStatusSnackbar(
        'التسجيل الصوتي',
        'تعذّر بدء التسجيل',
        isSuccess: false,
        isBottom: true,
      );
    }
  }

  Future<void> _stopAndFill() async {
    setState(() => _phase = _VoiceButtonPhase.uploading);
    try {
      final text = await _service.stopAndTranscribe();
      if (!mounted) return;
      widget.onTranscript(text);
    } on VoiceTranscriptionException catch (e) {
      if (!mounted) return;
      showStatusSnackbar('التحويل الصوتي', e.message, isSuccess: false, isBottom: true);
    } catch (_) {
      if (!mounted) return;
      showStatusSnackbar(
        'التحويل الصوتي',
        'تعذّر تحويل التسجيل إلى نص',
        isSuccess: false,
        isBottom: true,
      );
    } finally {
      if (mounted) setState(() => _phase = _VoiceButtonPhase.idle);
    }
  }

  @override
  void dispose() {
    if (_phase == _VoiceButtonPhase.recording &&
        _service.activeSession == _session) {
      _service.cancelRecording();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final connectionService = Get.isRegistered<ConnectionService>()
        ? Get.find<ConnectionService>()
        : null;

    Widget buildContent(bool isOffline) {
      final compact = widget.compact;
      final recording = _phase == _VoiceButtonPhase.recording;
      final uploading = _phase == _VoiceButtonPhase.uploading;
      final baseColor = recording
          ? AppColor.errorColor
          : (widget.enabled ? VoiceToTextButton.micColor : Colors.grey);
      final color = isOffline ? Colors.grey : baseColor;
      final iconSize = compact ? 30.0 : 40.0;
      final caption = isOffline
          ? 'الميكروفون غير متاح'
          : (uploading
              ? 'جاري التحويل...'
              : recording
                  ? 'إيقاف التسجيل'
                  : 'استخدام الميكروفون');

      final content = InkWell(
        onTap: !uploading ? _toggle : null,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 2 : 4,
            vertical: compact ? 2 : 4,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              uploading
                  ? SizedBox(
                      width: iconSize,
                      height: iconSize,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: color,
                      ),
                    )
                  : Icon(
                      recording ? Icons.stop_circle : Icons.mic,
                      size: iconSize,
                      color: color,
                    ),
              if (widget.showLabel) ...[
                SizedBox(height: compact ? 2 : 4),
                SizedBox(
                  width: compact ? 72 : 88,
                  child: Text(
                    caption,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: compact ? 9 : 11,
                      fontWeight: FontWeight.w700,
                      color: color,
                      height: 1.15,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );

      final tooltipMessage = isOffline ? voiceMicOfflineMessage : caption;

      return Tooltip(
        message: tooltipMessage,
        child: isOffline
            ? Opacity(
                opacity: 0.4,
                child: content,
              )
            : content,
      );
    }

    if (connectionService == null) {
      return buildContent(true);
    }

    return Obx(() {
      final isOffline = connectionService.currentMode.value == AppMode.offline;
      return buildContent(isOffline);
    });
  }
}
