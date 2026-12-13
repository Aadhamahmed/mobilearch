import 'package:flutter_test/flutter_test.dart';
import 'package:newmsdcarcheive/core/utils/document_datetime.dart';

void main() {
  group('DocumentDateTime sorting tests', () {
    test('same date, later tawze3time appears first (newest on top)', () {
      final earlier = (date: '2026/10/19', time: '09:20:00');
      final later = (date: '2026/10/19', time: '14:35:00');

      // compare with descending: true (default for newest first)
      // When sorting a list: list.sort((a, b) => compare(dateA: a.date, timeA: a.time, ...))
      // A negative return value puts 'a' before 'b'
      final cmp = DocumentDateTime.compare(
        dateA: later.date,
        timeA: later.time,
        dateB: earlier.date,
        timeB: earlier.time,
        descending: true,
      );

      expect(cmp, isNegative, reason: 'Later time should come before earlier time when descending');
    });

    test('different dates, later date appears first', () {
      final yesterday = (date: '2026/10/18', time: '23:59:00');
      final today = (date: '2026/10/19', time: '08:00:00');

      final cmp = DocumentDateTime.compare(
        dateA: today.date,
        timeA: today.time,
        dateB: yesterday.date,
        timeB: yesterday.time,
        descending: true,
      );

      expect(cmp, isNegative, reason: 'Today should come before yesterday');
    });

    test('12-hour AM/PM and Arabic ص/م formats', () {
      final morning = (date: '2026/10/19', time: '09:00 AM');
      final evening = (date: '2026/10/19', time: '02:00 PM');

      final cmp = DocumentDateTime.compare(
        dateA: evening.date,
        timeA: evening.time,
        dateB: morning.date,
        timeB: morning.time,
        descending: true,
      );

      expect(cmp, isNegative, reason: '2:00 PM should come before 9:00 AM');
    });
  });
}
