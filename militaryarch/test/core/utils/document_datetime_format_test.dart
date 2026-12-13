import 'package:flutter_test/flutter_test.dart';
import 'package:newmsdcarcheive/core/utils/document_datetime.dart';

void main() {
  group('DocumentDateTime.formatTime tests', () {
    test('formats HH:mm:ss to HH:mm', () {
      expect(DocumentDateTime.formatTime('14:35:20'), equals('14:35'));
      expect(DocumentDateTime.formatTime('09:05:00'), equals('09:05'));
      expect(DocumentDateTime.formatTime('00:00:00'), equals('00:00'));
      expect(DocumentDateTime.formatTime('23:59:59'), equals('23:59'));
    });

    test('formats 12-hour times with AM/PM', () {
      expect(DocumentDateTime.formatTime('02:35:20 PM'), equals('02:35 PM'));
      expect(DocumentDateTime.formatTime('11:15:30 AM'), equals('11:15 AM'));
      expect(DocumentDateTime.formatTime('02:35:20 م'), equals('02:35 م'));
      expect(DocumentDateTime.formatTime('11:15:30 ص'), equals('11:15 ص'));
    });

    test('preserves already HH:mm formats', () {
      expect(DocumentDateTime.formatTime('14:35'), equals('14:35'));
      expect(DocumentDateTime.formatTime('02:35 PM'), equals('02:35 PM'));
      expect(DocumentDateTime.formatTime('02:35 م'), equals('02:35 م'));
    });

    test('handles date prefix or extra spaces', () {
      expect(
        DocumentDateTime.formatTime('2026/11/14 14:35:20'),
        equals('14:35'),
      );
      expect(DocumentDateTime.formatTime('  14:35:20  '), equals('14:35'));
    });

    test('handles empty or non-time input gracefully', () {
      expect(DocumentDateTime.formatTime(''), equals(''));
      expect(DocumentDateTime.formatTime('   '), equals(''));
      expect(DocumentDateTime.formatTime(null), equals(''));
      expect(DocumentDateTime.formatTime('غير مسجل'), equals('غير مسجل'));
    });
  });
}
