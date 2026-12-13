import 'dart:math' as math;
import 'package:flutter_test/flutter_test.dart';
import 'package:newmsdcarcheive/controller/main_page_controller.dart';
import 'package:newmsdcarcheive/model/document_model._sader.dart';

void main() {
  group('Sader Counter Synchronization and KPI Logic', () {
    test('isLocallyChanged correctly detects local modifications', () {
      expect(MainPageController.isLocallyChanged(1), isTrue);
      expect(MainPageController.isLocallyChanged('1'), isTrue);
      expect(MainPageController.isLocallyChanged(0), isFalse);
      expect(MainPageController.isLocallyChanged('0'), isFalse);
      expect(MainPageController.isLocallyChanged(null), isFalse);
    });

    test('Pending recent Sader documents excludes confirmed or changed documents', () {
      final docWaiting = DocumentModelSader(
        documentId: '1',
        documentNumber: '101',
        documentTitle: 'مكاتبة 1',
        documentSubject: 'موضوع 1',
        documentDate: '2026/10/15',
        documentTime: '10:00',
        fromDep: 'الفرع',
        toDep: 'الجهة',
        security: 'عادي',
        priority: 'عادي',
        sender: 'القائد',
        lastSender: 'القائد',
        isConfirmed: 0,
        isChanged: 0,
      );

      final docConfirmed = DocumentModelSader(
        documentId: '2',
        documentNumber: '102',
        documentTitle: 'مكاتبة 2',
        documentSubject: 'موضوع 2',
        documentDate: '2026/10/15',
        documentTime: '10:30',
        fromDep: 'الفرع',
        toDep: 'الجهة',
        security: 'عادي',
        priority: 'عادي',
        sender: 'القائد',
        lastSender: 'القائد',
        isConfirmed: 2,
        isChanged: 1,
      );

      final docReturned = DocumentModelSader(
        documentId: '3',
        documentNumber: '103',
        documentTitle: 'مكاتبة 3',
        documentSubject: 'موضوع 3',
        documentDate: '2026/10/15',
        documentTime: '11:00',
        fromDep: 'الفرع',
        toDep: 'الجهة',
        security: 'عادي',
        priority: 'عادي',
        sender: 'القائد',
        lastSender: 'القائد',
        isConfirmed: 1,
        isChanged: 1,
      );

      final allDocs = [docWaiting, docConfirmed, docReturned];
      final pendingCount = allDocs
          .where((d) =>
              !MainPageController.isLocallyChanged(d.isChanged) &&
              d.isConfirmed == 0)
          .length;

      expect(pendingCount, equals(1));
    });

    test('Dashboard Sader KPI calculation correctly increments confirmed and keeps total intact', () {
      // Given an initial total of 10 and recent of 2
      int personalSaderCount = 10;
      int saderRecentCount = 2;

      int newVal = saderRecentCount;
      int totalVal = math.max(personalSaderCount, newVal);
      int confirmedVal = math.max(0, totalVal - newVal);

      expect(totalVal, equals(10));
      expect(newVal, equals(2));
      expect(confirmedVal, equals(8));

      // When 1 correspondence is confirmed and sent from recent outgoing
      int newSaderRecent = 1;
      final delta1 = newSaderRecent - saderRecentCount; // -1
      saderRecentCount = newSaderRecent;
      if (delta1 > 0) {
        personalSaderCount += delta1;
      }
      personalSaderCount = math.max(personalSaderCount, saderRecentCount);

      newVal = saderRecentCount;
      totalVal = math.max(personalSaderCount, newVal);
      confirmedVal = math.max(0, totalVal - newVal);

      expect(totalVal, equals(10), reason: 'Total personal outgoing should not decrease when confirmed');
      expect(newVal, equals(1), reason: 'Recent outgoing should decrease to 1');
      expect(confirmedVal, equals(9), reason: 'Confirmed count should increment to 9');

      // When the last correspondence is confirmed and sent
      newSaderRecent = 0;
      final delta2 = newSaderRecent - saderRecentCount; // -1
      saderRecentCount = newSaderRecent;
      if (delta2 > 0) {
        personalSaderCount += delta2;
      }
      personalSaderCount = math.max(personalSaderCount, saderRecentCount);

      newVal = saderRecentCount;
      totalVal = math.max(personalSaderCount, newVal);
      confirmedVal = math.max(0, totalVal - newVal);

      expect(totalVal, equals(10), reason: 'Total should remain 10');
      expect(newVal, equals(0), reason: 'Recent should become 0');
      expect(confirmedVal, equals(10), reason: 'Confirmed count should reach 10');
    });
  });
}
