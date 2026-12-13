class AmanahFilter {
  AmanahFilter._();

  static const String departmentName = 'الامانه العامه لوزارة الدفاع';

  static bool matches(String? value) =>
      (value ?? '').contains(departmentName);
}
