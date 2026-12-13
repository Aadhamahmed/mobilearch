import 'package:flutter/foundation.dart';

/// نظام تنقية سجلات الـ Console وإبراز الأخطاء والاستثناءات
/// يقوم بكتم الرسائل المتكررة وغير المفيدة وإبراز أي Exception بشكل واضح جداً
class ConsoleFilter {
  ConsoleFilter._();

  /// قائمة بالكلمات والأنماط التي تسبب إزعاجاً مستمراً في الـ console
  static final List<String> _noisyPatterns = [
    '──── DIO REQUEST ────',
    '──── DIO RESPONSE ────',
    '[PDF-ROTATION]',
    'saveDrawingLinesTemporarily called',
    'signatureLines.isNotEmpty',
    'signatureLines count',
    '_saveSignatureTemporarily called',
    '_saveTextTemporarily called',
    '_loadTemporarySignature called',
    'Current scroll offset',
    'Scroll controller not ready',
    'Stored scroll offset',
    'No signature to save temporarily',
    'No text to save temporarily',
    'No saved signature JSON found',
    'Drawing data size:',
    'Cleared temporary drawing',
    'Cleared temporary signature',
    'Cleared temporary text',
    'Saved text temporarily',
    'Saved drawing lines temporarily',
    'Loaded temporary signature',
    '[OFFLINE-SAVE-BURN]',
    '[ConnectionService] connectivity=',
    '[ConnectionService] → newMode=',
    'D/DecorView',
    'I/ViewRootImpl',
    'V/InputMethodManager',
  ];

  /// التحقق مما إذا كان السطر يمثل ضوضاء غير مفيدة
  static bool shouldSuppress(String line) {
    // لا تقم مطلقاً بكتم أي خطأ أو استثناء أو Stack Trace
    final lower = line.toLowerCase();
    if (lower.contains('error') ||
        lower.contains('exception') ||
        lower.contains('fail') ||
        lower.contains('crash') ||
        lower.contains('خطأ') ||
        lower.contains('فشل') ||
        lower.contains('❌') ||
        lower.contains('🚨') ||
        lower.contains('⚠️') ||
        lower.contains('stacktrace') ||
        lower.contains('unhandled') ||
        line.trim().startsWith('#') || // أسطر الـ StackTrace مثل #0, #1
        lower.contains('dio error')) {
      return false;
    }

    for (final pattern in _noisyPatterns) {
      if (line.contains(pattern)) {
        return true;
      }
    }
    return false;
  }

  /// تهيئة ملتقطات الأخطاء العامة
  static void init() {
    // 1. التقاط وعرض أخطاء إطار عمل Flutter
    FlutterError.onError = (FlutterErrorDetails details) {
      logException(
        title: 'FLUTTER FRAMEWORK EXCEPTION',
        error: details.exception,
        stack: details.stack,
        context: details.context?.toString(),
        informationCollector: details.informationCollector,
      );
    };

    // 2. التقاط وعرض الأخطاء غير المعالجة في Dart Async Engine
    PlatformDispatcher.instance.onError = (error, stack) {
      logException(
        title: 'UNHANDLED ASYNC EXCEPTION',
        error: error,
        stack: stack,
      );
      return true; // تم التعامل مع الخطأ وتوثيقه
    };
  }

  /// معالجة أخطاء الـ Zone المحيطة بـ main
  static void handleZoneError(Object error, StackTrace stack) {
    logException(
      title: 'ZONE ROOT EXCEPTION',
      error: error,
      stack: stack,
    );
  }

  /// طباعة الاستثناء في الـ Console بإطار بصري بارز لا يمكن إغفاله
  static void logException({
    required String title,
    required Object error,
    StackTrace? stack,
    String? context,
    Iterable<DiagnosticsNode> Function()? informationCollector,
  }) {
    final buffer = StringBuffer();
    buffer.writeln('');
    buffer.writeln('╔══════════════════════════════════════════════════════════════════════════════');
    buffer.writeln('║ ❌ [$title]');
    if (context != null && context.trim().isNotEmpty) {
      buffer.writeln('║ 📌 السياق: $context');
    }
    buffer.writeln('║ ⚠️ الخطأ: $error');
    if (informationCollector != null) {
      try {
        final info = informationCollector().map((n) => n.toString()).join('\n║   ');
        if (info.isNotEmpty) {
          buffer.writeln('║ ℹ️ معلومات إضافية: $info');
        }
      } catch (_) {}
    }
    if (stack != null) {
      buffer.writeln('║ ─────────────── مسار الاستدعاء (Stack Trace) ───────────────');
      final lines = stack.toString().split('\n').take(12);
      for (final line in lines) {
        if (line.trim().isNotEmpty) {
          buffer.writeln('║   $line');
        }
      }
    }
    buffer.writeln('╚══════════════════════════════════════════════════════════════════════════════');
    buffer.writeln('');

    debugPrintSynchronously(buffer.toString());
  }
}
