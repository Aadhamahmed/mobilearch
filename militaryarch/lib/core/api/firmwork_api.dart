import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart' hide Response;
import 'package:newmsdcarcheive/core/api/real_api_mapper.dart';
import 'package:newmsdcarcheive/core/services/services.dart';
import 'package:newmsdcarcheive/model/unit_tamam.dart';

class FirmworkException implements Exception {
  FirmworkException(this.message);
  final String message;

  @override
  String toString() => message;
}

class FirmworkAuthException extends FirmworkException {
  FirmworkAuthException(super.message);
}

class FirmworkTransportException extends FirmworkException {
  FirmworkTransportException(super.message);
}

/// دخول خدمة التمام اليومي ثم جلب القوى بكود الـ calc للمستخدم الحالي.
class FirmworkApi {
  FirmworkApi._();

  static final FirmworkApi instance = FirmworkApi._();

  static const _host = 'firmworkapi.sc.gov.eg';
  static const _baseUrl = 'https://$_host';

  /// حساب الخدمة ثابت لكل من يدخل التطبيق: مدير أو نائب أو أي وحدة.
  static const _username = 'archive_app';
  static const _password = 'P@ssw0rd87P@ssw0rd';

  String? _token;
  Dio? _dio;

  Dio get _client {
    final existing = _dio;
    if (existing != null) return existing;
    final dio = Dio(
      BaseOptions(
        baseUrl: _baseUrl,
        connectTimeout: const Duration(seconds: 20),
        receiveTimeout: const Duration(seconds: 60),
        responseType: ResponseType.bytes,
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
        },
      ),
    );
    if (!kIsWeb) {
      dio.httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () {
          final client = HttpClient();
          client.badCertificateCallback =
              (cert, host, port) => host == _host || host == '10.2.92.30';
          return client;
        },
      );
    }
    _dio = dio;
    return dio;
  }

  /// كود الوحدة (calc) المخزّن بعد دخول الأرشيف.
  static String? loggedInFirmCode() {
    if (!Get.isRegistered<MyServices>()) return null;
    final prefs = Get.find<MyServices>().sharedPreferences;
    for (final key in ['login_user', 'user_data']) {
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty) continue;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! Map) continue;
        final user = Map<String, dynamic>.from(decoded);
        var calc = RealApiMapper.normalizeNumericId(
          user['calc_tnz_unit_code'] ?? user['CALC_TNZ_UNIT_CODE'],
        );
        if (calc.isEmpty) {
          calc = RealApiMapper.normalizeNumericId(
            user['hia_unit_code'] ?? user['HIA_UNIT_CODE'],
          );
        }
        if (calc.isNotEmpty) return calc;
      } catch (_) {}
    }
    return null;
  }

  /// دخول خدمة التمام بحساب الخدمة الثابت، مستقل عن مستخدم الأرشيف.
  Future<void> ensureServiceLogin() async {
    if (_token != null && _token!.isNotEmpty) return;
    _token = await _login();
  }

  Future<void>? _dashboardLogin;

  /// دخول جديد كل مرة تُفتح فيها لوحة المعلومات، حتى لو التوكن القديم لسه موجود.
  Future<void> loginOnDashboardOpen() {
    _token = null;
    final run = _login().then((token) {
      _token = token;
    });
    _dashboardLogin = run.whenComplete(() {
      if (identical(_dashboardLogin, run)) _dashboardLogin = null;
    });
    return run;
  }

  Future<UnitTamam> fetchUnitTamam(String firmCode) async {
    final code = firmCode.trim();
    if (code.isEmpty) {
      throw FirmworkException('لا يوجد كود الوحدة (calc) للمستخدم الحالي');
    }
    final pendingLogin = _dashboardLogin;
    if (pendingLogin != null) {
      try {
        await pendingLogin;
      } catch (_) {}
    }
    var token = _token;
    token ??= await _login();
    _token = token;
    try {
      return await _getTamam(code, token);
    } on FirmworkAuthException {
      _token = null;
      token = await _login();
      _token = token;
      return _getTamam(code, token);
    }
  }

  Future<String> _login() async {
    final credential = "{p:'${_escape(_password)}',u:'${_escape(_username)}'}";
    final bodies = <Object>[
      jsonEncode(credential),
      credential,
      {'u': _username, 'p': _password},
    ];
    const paths = ['/api/Users/login', '/api//Users/login'];
    FirmworkException? lastError;
    for (final path in paths) {
      for (final body in bodies) {
        try {
          final json = await _post(path, body);
          final token = _readToken(json);
          if (token != null) {
            debugPrint('[FIRMWORK] login ok');
            return token;
          }
          lastError = FirmworkException(
            _readMessage(json) ?? 'تعذر تسجيل الدخول لخدمة التمام اليومي',
          );
        } on FirmworkTransportException {
          rethrow;
        } on FirmworkAuthException catch (error) {
          lastError = error;
        } on FirmworkException catch (error) {
          lastError = error;
        }
      }
    }
    throw lastError ??
        FirmworkException('تعذر تسجيل الدخول لخدمة التمام اليومي');
  }

  Future<UnitTamam> _getTamam(String firmCode, String token) async {
    debugPrint('[FIRMWORK] get_unit_tamam request firmCode=$firmCode');
    final json = await _post(
      '/api/Users/get_unit_tamam',
      {
        'firmCode': firmCode,
        'targetDate': '',
        'targetTime': '',
      },
      token: token,
    );
    final status = json['status'];
    if (status != null && status != 200 && status != '200') {
      throw FirmworkException(_readMessage(json) ?? 'تعذر جلب التمام اليومي');
    }
    if (json['data'] is! Map && json['totalWeight'] == null) {
      throw FirmworkException(
          _readMessage(json) ?? 'استجابة التمام اليومي غير مكتملة');
    }
    return UnitTamam.fromJson(json);
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Object body, {
    String? token,
  }) async {
    try {
      final response = await _client.post<List<int>>(
        path,
        data: body,
        options: Options(
          responseType: ResponseType.bytes,
          headers: {
            if (token != null && token.isNotEmpty)
              'Authorization': 'Bearer $token',
          },
        ),
      );
      final bytes = response.data ?? const <int>[];
      if (path.contains('get_unit_tamam')) {
        _debugChunk(
          '[FIRMWORK] get_unit_tamam HTTP ${response.statusCode}',
          utf8.decode(bytes, allowMalformed: true),
        );
      }
      final json = _decodeJson(
        bytes,
        response.headers.value('content-type'),
      );
      final httpStatus = response.statusCode ?? 0;
      if (httpStatus == 401 || httpStatus == 403) {
        throw FirmworkAuthException(
          _readMessage(json) ?? 'انتهت صلاحية الدخول لخدمة التمام اليومي',
        );
      }
      if (httpStatus >= 400) {
        throw FirmworkException(
          _readMessage(json) ?? 'خطأ من خدمة التمام اليومي ($httpStatus)',
        );
      }
      final bodyStatus = json['status'];
      if (bodyStatus == 401 || bodyStatus == 403) {
        throw FirmworkAuthException(
          _readMessage(json) ?? 'انتهت صلاحية الدخول لخدمة التمام اليومي',
        );
      }
      return json;
    } on FirmworkException {
      rethrow;
    } on DioException catch (error) {
      final response = error.response;
      String? message;
      if (response != null && response.data is List<int>) {
        if (path.contains('get_unit_tamam')) {
          _debugChunk(
            '[FIRMWORK] get_unit_tamam HTTP ${response.statusCode}',
            utf8.decode(response.data as List<int>, allowMalformed: true),
          );
        }
        final json = _tryDecode(
          response.data as List<int>,
          response.headers.value('content-type'),
        );
        message = json == null ? null : _readMessage(json);
        final status = response.statusCode ?? 0;
        if (status == 401 || status == 403) {
          throw FirmworkAuthException(
            message ?? 'انتهت صلاحية الدخول لخدمة التمام اليومي',
          );
        }
      }
      switch (error.type) {
        case DioExceptionType.connectionTimeout:
        case DioExceptionType.sendTimeout:
        case DioExceptionType.receiveTimeout:
        case DioExceptionType.connectionError:
          throw FirmworkTransportException(_dioMessage(error));
        default:
          final details =
              '${error.message ?? ''} ${error.error ?? ''}'.toLowerCase();
          if (details.contains('certificate') ||
              details.contains('handshake') ||
              details.contains('ssl')) {
            throw FirmworkTransportException(
              'فشل التحقق من شهادة خدمة التمام اليومي',
            );
          }
          final status = response?.statusCode;
          throw FirmworkException(
            message ??
                (status == null
                    ? 'تعذر الاتصال بخدمة التمام اليومي'
                    : 'خطأ من خدمة التمام اليومي ($status)'),
          );
      }
    }
  }

  Map<String, dynamic> _decodeJson(List<int> bytes, String? contentType) {
    final json = _tryDecode(bytes, contentType);
    if (json == null) {
      throw FirmworkException('استجابة غير مفهومة من خدمة التمام اليومي');
    }
    return json;
  }

  Map<String, dynamic>? _tryDecode(List<int> bytes, String? contentType) {
    if (bytes.isEmpty) return null;
    try {
      final text = _decodeText(bytes, contentType);
      final decoded = jsonDecode(text);
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (error) {
      debugPrint('[FIRMWORK] decode failed: $error');
    }
    return null;
  }

  String _decodeText(List<int> bytes, String? contentType) {
    final charset = _charsetOf(contentType);
    if (charset == 'windows-1256' || charset == 'cp1256') {
      return decodeWindows1256(bytes);
    }
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return decodeWindows1256(bytes);
    }
  }

  String? _charsetOf(String? contentType) {
    if (contentType == null) return null;
    final match = RegExp(
      r'charset=([^;]+)',
      caseSensitive: false,
    ).firstMatch(contentType);
    return match?.group(1)?.trim().toLowerCase().replaceAll('"', '');
  }

  String? _readToken(Map<String, dynamic> json) {
    final tok = json['tok'];
    if (tok is Map) {
      final data = tok['data']?.toString().trim() ?? '';
      if (data.isNotEmpty && data != 'null') return data;
    }
    final direct = json['token'] ?? json['Token'];
    final value = direct?.toString().trim() ?? '';
    if (value.isNotEmpty && value != 'null') return value;
    return null;
  }

  String? _readMessage(Map<String, dynamic> json) {
    final message = json['message'] ?? json['Message'];
    final text = message?.toString().trim() ?? '';
    if (text.isEmpty || text == 'null') return null;
    return text;
  }

  String _dioMessage(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return 'انتهت مهلة الاتصال بخدمة التمام اليومي';
      case DioExceptionType.connectionError:
        return 'تعذر الاتصال بخدمة التمام اليومي';
      default:
        final details =
            '${error.message ?? ''} ${error.error ?? ''}'.toLowerCase();
        if (details.contains('certificate') ||
            details.contains('handshake') ||
            details.contains('ssl')) {
          return 'فشل التحقق من شهادة خدمة التمام اليومي';
        }
        return 'تعذر الاتصال بخدمة التمام اليومي';
    }
  }

  String _escape(String value) =>
      value.replaceAll(r'\', r'\\').replaceAll("'", r"\'");

  void _debugChunk(String label, String text) {
    debugPrint(label);
    const size = 800;
    if (text.isEmpty) {
      debugPrint('[FIRMWORK] (empty body)');
      return;
    }
    for (var start = 0; start < text.length; start += size) {
      final end = start + size > text.length ? text.length : start + size;
      debugPrint(text.substring(start, end));
    }
  }
}

/// فك ترميز Windows-1256 المستخدم في ردود الخدمة عندما لا تكون UTF-8.
String decodeWindows1256(List<int> bytes) {
  assert(
    _windows1256.length == 128,
    'windows-1256 map length ${_windows1256.length}',
  );
  final buffer = StringBuffer();
  for (final byte in bytes) {
    if (byte >= 0 && byte < 0x80) {
      buffer.writeCharCode(byte);
    } else if (byte >= 0x80 && byte <= 0xFF) {
      buffer.write(_windows1256[byte - 0x80]);
    }
  }
  return buffer.toString();
}

const String _windows1256 = '€پ‚ƒ„…†‡ˆ‰ٹ‹Œچژڈگ‘’“”•–—˜™ڑ›œ‌‍ں'
    '\u00A0،¢£¤¥¦§¨©ھ«¬\u00AD®¯°±²³´µ¶·¸¹؛»¼½¾؟'
    'ہءآأؤإئابةتثجحخدذرزسشصض×طظعغـفقك'
    'àلâمنهوçèéêëىيîïًٌٍَôُِ÷ّùْûü\u200E\u200Fے';
