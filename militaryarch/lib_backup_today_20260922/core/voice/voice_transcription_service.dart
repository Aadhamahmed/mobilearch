import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:http_parser/http_parser.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';

import 'package:get/get.dart' hide FormData, MultipartFile, Response;

import '../api/app_config.dart';
import '../api/app_mode.dart';
import '../api/ssl_config.dart';
import '../services/connection_service.dart';

const String voiceMicOfflineMessage =
    'لا يمكن استخدام ميزة الميكروفون في الوضع غير متصل';

class VoiceTranscriptionException implements Exception {
  VoiceTranscriptionException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// يسجّل WAV ويرفعه على خدمة VTT الداخلية ويجمع `segment.text` من الستريم.
class VoiceTranscriptionService {
  VoiceTranscriptionService._();
  static final VoiceTranscriptionService instance = VoiceTranscriptionService._();

  final AudioRecorder _recorder = AudioRecorder();
  Dio? _dio;
  bool _isRecording = false;
  String? _recordingPath;
  DateTime? _startedAt;
  Object? _activeSession;

  bool get isRecording => _isRecording;
  Object? get activeSession => _activeSession;

  Future<Dio> _client() async {
    final existing = _dio;
    if (existing != null) return existing;

    final dio = Dio(
      BaseOptions(
        connectTimeout: AppConfig.connectTimeout,
        sendTimeout: AppConfig.vttSendTimeout,
        receiveTimeout: AppConfig.vttReceiveTimeout,
      ),
    );
    if (!kIsWeb) {
      dio.httpClientAdapter = await SslConfig.createAdapter();
    }
    _dio = dio;
    return dio;
  }

  Future<bool> ensureMicrophonePermission() async {
    if (kIsWeb) return false;
    if (Platform.isAndroid || Platform.isIOS) {
      final status = await Permission.microphone.request();
      return status.isGranted || status.isLimited;
    }
    return _recorder.hasPermission();
  }

  Future<void> startRecording(Object session) async {
    if (_isRecording) {
      await cancelRecording();
    }

    final permitted = await ensureMicrophonePermission();
    if (!permitted) {
      throw VoiceTranscriptionException(
        'يلزم السماح بالميكروفون لتسجيل الصوت',
      );
    }

    final dir = await getTemporaryDirectory();
    final path =
        '${dir.path}${Platform.pathSeparator}vtt_${DateTime.now().millisecondsSinceEpoch}.wav';

    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.wav,
        sampleRate: 16000,
        numChannels: 1,
        bitRate: 256000,
      ),
      path: path,
    );

    _isRecording = true;
    _recordingPath = path;
    _startedAt = DateTime.now();
    _activeSession = session;
  }

  Future<void> cancelRecording() async {
    try {
      if (await _recorder.isRecording()) {
        await _recorder.stop();
      }
    } catch (_) {}
    _deleteFile(_recordingPath);
    _isRecording = false;
    _recordingPath = null;
    _startedAt = null;
    _activeSession = null;
  }

  /// يوقف التسجيل ويرفع الملف. يرجّع النص المجمّع من كل قطع الستريم.
  Future<String> stopAndTranscribe() async {
    final path = _recordingPath;
    final startedAt = _startedAt;
    _isRecording = false;
    _recordingPath = null;
    _startedAt = null;
    _activeSession = null;

    if (path == null) {
      throw VoiceTranscriptionException('لا يوجد تسجيل لإرساله');
    }

    try {
      final stoppedPath = await _recorder.stop();
      final filePath = (stoppedPath != null && stoppedPath.isNotEmpty)
          ? stoppedPath
          : path;
      final file = File(filePath);
      if (!await file.exists()) {
        throw VoiceTranscriptionException('تعذّر حفظ ملف التسجيل');
      }

      final elapsed = startedAt == null
          ? Duration.zero
          : DateTime.now().difference(startedAt);
      final bytes = await file.length();
      if (elapsed < const Duration(milliseconds: 400) || bytes < 128) {
        throw VoiceTranscriptionException('التسجيل قصير جدًا — أعد المحاولة');
      }

      return await transcribeWavFile(filePath);
    } finally {
      _deleteFile(path);
    }
  }

  static bool get _isOffline =>
      !Get.isRegistered<ConnectionService>() ||
      Get.find<ConnectionService>().currentMode.value == AppMode.offline;

  Future<String> transcribeWavFile(String filePath) async {
    if (_isOffline) {
      throw VoiceTranscriptionException(voiceMicOfflineMessage);
    }
    final dio = await _client();
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(
        filePath,
        filename: 'file.wav',
        contentType: MediaType('audio', 'wav'),
      ),
    });

    late final Response<ResponseBody> response;
    try {
      response = await dio.post<ResponseBody>(
        AppConfig.vttTranscribeUrl,
        data: formData,
        options: Options(
          responseType: ResponseType.stream,
          sendTimeout: AppConfig.vttSendTimeout,
          receiveTimeout: AppConfig.vttReceiveTimeout,
          headers: const {
            'Accept': 'application/json, text/event-stream, text/plain, */*',
          },
          validateStatus: (code) => code != null && code < 600,
        ),
      );
    } on DioException catch (e) {
      throw VoiceTranscriptionException(_dioErrorMessage(e));
    }

    final body = response.data;
    if (body == null) {
      throw VoiceTranscriptionException('خدمة التحويل لم تُرجع بيانات');
    }

    final raw = await _readUtf8(body.stream);
    if (response.statusCode != 200) {
      if (kDebugMode) {
        print('⚠️ [VTT] HTTP ${response.statusCode} body=$raw');
      }
      throw VoiceTranscriptionException(
        'خدمة التحويل رفضت الطلب (${response.statusCode})',
      );
    }

    final text = VoiceTranscriptParser.extract(raw);
    if (text.trim().isEmpty) {
      throw VoiceTranscriptionException('لم يُستخرج نص من التسجيل');
    }
    return text.trim();
  }

  static Future<String> _readUtf8(Stream<Uint8List> stream) async {
    final buffer = StringBuffer();
    await for (final chunk in stream) {
      buffer.write(utf8.decode(chunk, allowMalformed: true));
    }
    return buffer.toString();
  }

  static String _dioErrorMessage(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'انتهت مهلة الاتصال بخدمة التحويل الصوتي';
      case DioExceptionType.connectionError:
      case DioExceptionType.unknown:
        final details = '${e.message ?? ''} ${e.error ?? ''}'.toLowerCase();
        if (details.contains('certificate') ||
            details.contains('handshake') ||
            details.contains('ssl')) {
          return 'فشل التحقق من شهادة خدمة التحويل الصوتي';
        }
        return 'تعذّر الاتصال بخدمة التحويل الصوتي';
      default:
        return e.error?.toString() ??
            e.message ??
            'تعذّر التحويل الصوتي';
    }
  }

  static void _deleteFile(String? path) {
    if (path == null || path.isEmpty) return;
    try {
      final file = File(path);
      if (file.existsSync()) file.deleteSync();
    } catch (_) {}
  }
}

/// يفك JSON/NDJSON/SSE ويستخرج النص من `segment.text` أو الحقول المكافئة.
class VoiceTranscriptParser {
  static String extract(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';

    final fromSse = _fromSse(trimmed);
    if (fromSse.isNotEmpty) return merge(fromSse);

    try {
      final decoded = jsonDecode(trimmed);
      final direct = textFromJson(decoded);
      if (direct != null && direct.isNotEmpty) return direct;
    } catch (_) {}

    final linePieces = <String>[];
    for (final line in trimmed.split(RegExp(r'\r?\n'))) {
      var s = line.trim();
      if (s.startsWith('data:')) s = s.substring(5).trim();
      if (s.isEmpty || s == '[DONE]') continue;
      try {
        final decoded = jsonDecode(s);
        final text = textFromJson(decoded);
        if (text != null && text.isNotEmpty) linePieces.add(text);
      } catch (_) {}
    }
    if (linePieces.isNotEmpty) return merge(linePieces);

    final objects = _fromConcatenatedObjects(trimmed);
    if (objects.isNotEmpty) return merge(objects);

    if (!trimmed.startsWith('{') && !trimmed.startsWith('[')) {
      return trimmed;
    }
    return '';
  }

  static String? textFromJson(dynamic decoded) {
    if (decoded is String) {
      final t = decoded.trim();
      return t.isEmpty ? null : t;
    }
    if (decoded is List) {
      final parts = <String>[];
      for (final item in decoded) {
        final text = textFromJson(item);
        if (text != null && text.isNotEmpty) parts.add(text);
      }
      return parts.isEmpty ? null : merge(parts);
    }
    if (decoded is! Map) return null;

    final map = Map<String, dynamic>.from(decoded);
    final segment = map['segment'];
    if (segment is Map && segment['text'] != null) {
      final t = segment['text'].toString().trim();
      if (t.isNotEmpty) return t;
    }

    for (final key in const [
      'text',
      'Text',
      'transcript',
      'transcription',
      'result',
    ]) {
      final value = map[key];
      if (value is String) {
        final t = value.trim();
        if (t.isNotEmpty) return t;
      } else if (value != null) {
        final nested = textFromJson(value);
        if (nested != null && nested.isNotEmpty) return nested;
      }
    }
    return null;
  }

  static String merge(List<String> pieces) {
    var acc = '';
    for (final raw in pieces) {
      final text = raw.trim();
      if (text.isEmpty) continue;
      if (acc.isEmpty) {
        acc = text;
      } else if (text.startsWith(acc)) {
        acc = text;
      } else if (acc.contains(text)) {
        continue;
      } else {
        acc = '$acc $text';
      }
    }
    return acc.trim();
  }

  static List<String> _fromSse(String raw) {
    if (!raw.contains('data:')) return const [];
    final pieces = <String>[];
    for (final block in raw.split(RegExp(r'\n\n|\r\n\r\n'))) {
      final lines = <String>[];
      for (final line in block.split(RegExp(r'\r?\n'))) {
        if (line.startsWith('data:')) {
          lines.add(line.substring(5).trim());
        }
      }
      if (lines.isEmpty) continue;
      final payload = lines.join('\n');
      if (payload.isEmpty || payload == '[DONE]') continue;
      try {
        final decoded = jsonDecode(payload);
        final text = textFromJson(decoded);
        if (text != null && text.isNotEmpty) pieces.add(text);
      } catch (_) {}
    }
    return pieces;
  }

  static List<String> _fromConcatenatedObjects(String raw) {
    final pieces = <String>[];
    var i = 0;
    while (i < raw.length) {
      while (i < raw.length && raw[i] != '{') {
        i++;
      }
      if (i >= raw.length) break;
      final start = i;
      var depth = 0;
      var inString = false;
      var escaped = false;
      while (i < raw.length) {
        final ch = raw[i];
        if (inString) {
          if (escaped) {
            escaped = false;
          } else if (ch == '\\') {
            escaped = true;
          } else if (ch == '"') {
            inString = false;
          }
        } else {
          if (ch == '"') {
            inString = true;
          } else if (ch == '{') {
            depth++;
          } else if (ch == '}') {
            depth--;
            if (depth == 0) {
              final slice = raw.substring(start, i + 1);
              try {
                final decoded = jsonDecode(slice);
                final text = textFromJson(decoded);
                if (text != null && text.isNotEmpty) pieces.add(text);
              } catch (_) {}
              i++;
              break;
            }
          }
        }
        i++;
      }
      if (depth != 0) break;
    }
    return pieces;
  }
}
