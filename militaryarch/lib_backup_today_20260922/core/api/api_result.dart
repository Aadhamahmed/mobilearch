/// Wrapper موحّد لكل responses الـ API
/// T هو نوع الـ data المتوقعة في حالة النجاح
class ApiResult<T> {
  final T? data;
  final String? error;
  final bool isSuccess;

  const ApiResult._({
    required this.isSuccess,
    this.data,
    this.error,
  });

  factory ApiResult.success(T data) => ApiResult._(
        isSuccess: true,
        data: data,
      );

  factory ApiResult.failure(String error) => ApiResult._(
        isSuccess: false,
        error: error,
      );

  /// تشغيل callback مختلف حسب النتيجة
  R when<R>({
    required R Function(T data) success,
    required R Function(String error) failure,
  }) {
    if (isSuccess && data != null) {
      return success(data as T);
    }
    return failure(error ?? 'حدث خطأ غير معروف');
  }
}
