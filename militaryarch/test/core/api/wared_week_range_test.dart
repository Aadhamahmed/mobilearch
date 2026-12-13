import 'package:flutter_test/flutter_test.dart';
import 'package:newmsdcarcheive/core/api/real_api_mapper.dart';

void main() {
  test('recent wared default range is a 7-day week including today', () {
    final range = RealApiMapper.defaultWaredWeekRange();
    final today = DateTime.now();
    final end = DateTime(today.year, today.month, today.day);

    expect(range.to, end);
    expect(range.to.difference(range.from).inDays, 6);
    expect(range.to.difference(range.from).inDays + 1, 7);
  });

  test('recent sader default range is a 7-day week including today', () {
    final range = RealApiMapper.defaultFilterDateRange();
    final today = DateTime.now();
    final end = DateTime(today.year, today.month, today.day);
    final formatted = RealApiMapper.resolveSaderDateRange();

    expect(range.to, end);
    expect(range.to.difference(range.from).inDays + 1, 7);
    expect(formatted.from, RealApiMapper.formatPathDate(range.from));
    expect(formatted.to, RealApiMapper.formatPathDate(range.to));
  });
}
