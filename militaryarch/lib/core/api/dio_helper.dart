import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart' hide Response;
import '../services/services.dart';
import 'app_config.dart';
import 'ssl_config.dart';

// ─────────────────────────────────────────────
//  Auth Interceptor — يضيف الـ token تلقائياً
// ─────────────────────────────────────────────
class AuthInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final prefs = Get.find<MyServices>();
    final token = prefs.sharedPreferences.getString('token') ?? '';

    if (token.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    super.onRequest(options, handler);
  }
}

// ─────────────────────────────────────────────
//  Logging Interceptor — للـ debug فقط
// ─────────────────────────────────────────────
class LoggingInterceptor extends Interceptor {
  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    debugPrint('🚨 [DIO ERROR] [${err.response?.statusCode}] ${err.requestOptions.uri}');
    if (err.message != null && err.message!.isNotEmpty) {
      debugPrint('   Message: ${err.message}');
    }
    super.onError(err, handler);
  }
}

// ─────────────────────────────────────────────
//  Error Interceptor — يحوّل أخطاء الـ server
//  لرسائل عربية مفهومة
// ─────────────────────────────────────────────
class ErrorInterceptor extends Interceptor {
  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    switch (err.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        handler.reject(
          DioException(
            requestOptions: err.requestOptions,
            error: 'انتهت مهلة الاتصال بالسيرفر',
            type: err.type,
          ),
        );
        return;

      case DioExceptionType.badResponse:
        final statusCode = err.response?.statusCode;
        String message;
        switch (statusCode) {
          case 400:
            message = err.response?.data['message'] ?? 'طلب غير صالح';
          case 401:
            message = 'غير مصرح — يرجى تسجيل الدخول مرة أخرى';
          case 403:
            message = 'ليس لديك صلاحية للوصول';
          case 404:
            message = 'البيانات غير موجودة';
          case 500:
            message = 'خطأ في السيرفر، يرجى المحاولة لاحقاً';
          default:
            message = 'حدث خطأ (${statusCode ?? "غير معروف"})';
        }
        handler.reject(
          DioException(
            requestOptions: err.requestOptions,
            response: err.response,
            error: message,
            type: err.type,
          ),
        );
        return;

      case DioExceptionType.connectionError:
      case DioExceptionType.unknown:
        final details = '${err.message ?? ''} ${err.error ?? ''}'.toLowerCase();
        final isCertificateError = details.contains('certificate') ||
            details.contains('handshake') ||
            details.contains('ssl');
        handler.reject(
          DioException(
            requestOptions: err.requestOptions,
            error: isCertificateError
                ? 'فشل التحقق من شهادة السيرفر — تأكد من وجود شهادة CA في assets/certs/'
                : 'تعذّر الاتصال بالسيرفر',
            type: err.type,
          ),
        );
        return;

      default:
        super.onError(err, handler);
    }
  }
}

// ─────────────────────────────────────────────
//  DioHelper — الـ instance الوحيد في التطبيق
// ─────────────────────────────────────────────
class DioHelper {
  DioHelper._();

  static late Dio _dio;

  static Future<void> init() async {
    _dio = Dio(
      BaseOptions(
        baseUrl: AppConfig.baseUrl,
        connectTimeout: AppConfig.connectTimeout,
        receiveTimeout: AppConfig.receiveTimeout,
        headers: {'Content-Type': 'application/json'},
      ),
    );

    if (!kIsWeb) {
      _dio.httpClientAdapter = await SslConfig.createAdapter();
    }

    _dio.interceptors.addAll([
      AuthInterceptor(),
      LoggingInterceptor(),
      ErrorInterceptor(),
    ]);
  }

  static Dio get dio => _dio;

  // ── GET ──────────────────────────────────────
  static Future<Response> get(
    String path, {
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    return _dio.get(
      path,
      queryParameters: queryParameters,
      options: options,
    );
  }

  // ── POST ─────────────────────────────────────
  static Future<Response> post(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
    Options? options,
  }) async {
    return _dio.post(
      path,
      data: data,
      queryParameters: queryParameters,
      options: options,
    );
  }

  // ── PATCH ────────────────────────────────────
  static Future<Response> patch(
    String path, {
    dynamic data,
    Options? options,
  }) async {
    return _dio.patch(path, data: data, options: options);
  }

  // ── تنزيل ملف (PDF أو صورة) ─────────────────
  static Future<Response> downloadBytes(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) async {
    return _dio.get(
      path,
      queryParameters: queryParameters,
      options: Options(responseType: ResponseType.bytes),
    );
  }
}
