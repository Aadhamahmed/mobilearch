import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class TabadolContact {
  final String username;
  final String displayName;
  final String jobTitle;
  final String section;
  final String organization;
  final String description;

  const TabadolContact(
    this.username,
    this.displayName,
    this.jobTitle,
    this.section,
    this.organization,
    this.description,
  );

  factory TabadolContact.fromJson(Map<String, dynamic> value) => TabadolContact(
        value['username']?.toString() ?? '',
        value['displayName']?.toString() ?? '',
        value['jobTitle']?.toString() ?? '',
        value['section']?.toString() ?? '',
        value['organization']?.toString() ?? '',
        value['description']?.toString() ??
            value['Description']?.toString() ??
            '',
      );

  bool get hasValidUsername =>
      RegExp(r'^[a-z0-9_.-]{3,40}$').hasMatch(username);

  @override
  String toString() =>
      'TabadolContact(username: @$username, name: "$displayName", org: "$organization", job: "$jobTitle")';
}

class TabadolBridge {
  TabadolBridge._();

  static const _channel = MethodChannel('tabadol/other_app');

  static Future<List<TabadolContact>> pickContacts() async {
    final sw = Stopwatch()..start();
    debugPrint('----------------------------------------------------');
    debugPrint('[TabadolBridge] 📞 pickContacts() جاري طلب جهات الاتصال من تطبيق تبادل...');
    try {
      final raw = await _channel.invokeMethod<String>('pickContacts');
      sw.stop();
      debugPrint('[TabadolBridge] ⏱️ pickContacts استغرق: ${sw.elapsedMilliseconds} ms');
      debugPrint('[TabadolBridge] 📥 raw response: $raw');

      if (raw == null || raw.isEmpty) {
        debugPrint('[TabadolBridge] ⚠️ لم تعد أي بيانات جهات اتصال (raw is null or empty)');
        return const [];
      }
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        debugPrint('[TabadolBridge] ⚠️ البيانات المرجعة ليست قائمة JSON: $decoded');
        return const [];
      }
      final list = decoded.whereType<Map>().map((item) {
        return TabadolContact.fromJson(Map<String, dynamic>.from(item));
      }).toList();
      debugPrint('[TabadolBridge] ✅ تم استرجاع عدد ${list.length} جهة اتصال:');
      for (var i = 0; i < list.length; i++) {
        debugPrint('   [$i] ${list[i]}');
      }
      return list;
    } catch (e, st) {
      sw.stop();
      debugPrint('[TabadolBridge] ❌ خطأ أثناء pickContacts (${sw.elapsedMilliseconds} ms): $e');
      debugPrint('$st');
      rethrow;
    }
  }

  static Future<Uri> contentUriForFile(String path) async {
    final sw = Stopwatch()..start();
    debugPrint('----------------------------------------------------');
    debugPrint('[TabadolBridge] 📄 contentUriForFile() تحويل المسار إلى content:// URI: $path');
    try {
      final value = await _channel.invokeMethod<String>('contentUriForFile', {
        'path': path,
      });
      sw.stop();
      debugPrint('[TabadolBridge] ⏱️ contentUriForFile استغرق: ${sw.elapsedMilliseconds} ms');
      debugPrint('[TabadolBridge] 🔗 النتيجة: $value');
      if (value == null || value.isEmpty) {
        throw StateError('تعذر تجهيز ملف المكاتبة للمشاركة');
      }
      return Uri.parse(value);
    } catch (e, st) {
      sw.stop();
      debugPrint('[TabadolBridge] ❌ خطأ في contentUriForFile (${sw.elapsedMilliseconds} ms): $e');
      debugPrint('$st');
      rethrow;
    }
  }

  /// يبعت نص و/أو لحد 20 مرفق، ويرجع عدد اللي اتأكد إرسالهم.
  /// نفس requestId يتستخدم بس لإعادة إرسال نفس المحتوى ونفس الأشخاص.
  static Future<int> sendContent({
    required List<String> usernames,
    List<Uri> uris = const [],
    required String requestId,
    String text = '',
  }) async {
    final sw = Stopwatch()..start();
    debugPrint('----------------------------------------------------');
    debugPrint('[TabadolBridge] 🚀 sendContent() بدء استدعاء MethodChannel(send):');
    debugPrint('   - usernames (${usernames.length}): $usernames');
    debugPrint('   - uris (${uris.length}): $uris');
    debugPrint('   - requestId: $requestId');
    debugPrint('   - text length: ${text.length} chars');

    if (usernames.isEmpty ||
        usernames.length > 20 ||
        uris.length > 20 ||
        (uris.isEmpty && text.trim().isEmpty) ||
        text.length > 8000 ||
        uris.any((uri) => uri.scheme != 'content')) {
      final validationError =
          'فشل التحقق من صحة المدخلات قبل الإرسال (usernames: ${usernames.length}, uris: ${uris.length}, text: ${text.length})';
      debugPrint('[TabadolBridge] ❌ ArgumentError: $validationError');
      throw ArgumentError(validationError);
    }

    try {
      final count = await _channel.invokeMethod<int>('send', <String, dynamic>{
        'usernames': usernames,
        'text': text,
        'uris': uris.map((uri) => uri.toString()).toList(),
        'requestId': requestId,
      });
      sw.stop();
      debugPrint('[TabadolBridge] ⏱️ MethodChannel(send) استغرق: ${sw.elapsedMilliseconds} ms (${(sw.elapsedMilliseconds / 1000).toStringAsFixed(1)} ثانية)');
      debugPrint('[TabadolBridge] 📥 الرد من الـ Native code: count = $count');

      if (count == null || count < 1) {
        debugPrint('[TabadolBridge] ❌ خطأ: count أقل من 1 أو فارغ ($count)');
        throw StateError('لم يصل تأكيد من السيرفر (عدد التأكيدات: $count)');
      }
      return count;
    } on PlatformException catch (e) {
      sw.stop();
      debugPrint('[TabadolBridge] ❌ PlatformException أثناء sendContent (${sw.elapsedMilliseconds} ms):');
      debugPrint('   - Code: ${e.code}');
      debugPrint('   - Message: ${e.message}');
      debugPrint('   - Details: ${e.details}');
      rethrow;
    } catch (e, st) {
      sw.stop();
      debugPrint('[TabadolBridge] ❌ خطأ عام أثناء sendContent (${sw.elapsedMilliseconds} ms): $e');
      debugPrint('$st');
      rethrow;
    }
  }

  static String newRequestId() {
    final random = Random.secure();
    final bytes = List<int>.generate(18, (_) => random.nextInt(256));
    return base64UrlEncode(bytes).replaceAll('=', '');
  }
}
