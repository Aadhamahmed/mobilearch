import 'package:flutter_test/flutter_test.dart';
import 'package:newmsdcarcheive/model/document_model.dart';

void main() {
  group('DocumentModel doc_date / doc_time & tawze3 tests', () {
    test('fromMap parses doc_date, doc_time, tawze3_date, tawze3_time correctly', () {
      final map = {
        'id': 1,
        'document_id': '1M20261810112739',
        'document_number': '4005',
        'document_title': 'بشأن التكامل',
        'document_subject': 'بناء متكامل',
        'document_date': '2026/10/19', // tawze3date used in table
        'document_time': '09:24',      // tawze3time used in table
        'from_dep_code': 'قسم الخطط',
        'to_dep_code': 'فرع النظم',
        'from_dist_dep_code': 'مجموعة نائب المدير',
        'security_code': 'عادي',
        'priority_code': 'عادي',
        'manager_notes': '',
        'deputy_notes': '',
        'manager_flag': '',
        'deputy_flag': '1.0',
        'from_manager_flag': '0.0',
        'from_deputy_flag': '0.0',
        'doc_date': '2026/10/18',
        'doc_time': '23:28',
        'tawze3_date': '2026/10/19',
        'tawze3_time': '09:24',
      };

      final doc = DocumentModel.fromMap(map);

      // Verifying doc date/time for Document Details tab
      expect(doc.docDate, equals('2026/10/18'));
      expect(doc.docTime, equals('23:28'));
      expect(doc.effectiveDocDate, equals('2026/10/18'));
      expect(doc.effectiveDocTime, equals('23:28'));

      // Verifying distribution date/time
      expect(doc.tawze3Date, equals('2026/10/19'));
      expect(doc.tawze3Time, equals('09:24'));
      expect(doc.documentDate, equals('2026/10/19'));
      expect(doc.documentTime, equals('09:24'));

      // Test toMap
      final exported = doc.toMap();
      expect(exported['doc_date'], equals('2026/10/18'));
      expect(exported['doc_time'], equals('23:28'));
      expect(exported['tawze3_date'], equals('2026/10/19'));
      expect(exported['tawze3_time'], equals('09:24'));
    });

    test('effectiveDocDate and effectiveDocTime fallback to documentDate/Time if null', () {
      final doc = DocumentModel(
        documentId: '100',
        documentNumber: '123',
        documentTitle: 'عنوان',
        documentSubject: 'موضوع',
        documentDate: '2026/10/15',
        documentTime: '12:00',
        fromDep: 'جهة',
        toDep: 'فرع',
        fromDistDep: 'موزع',
        security: 'عادي',
        priority: 'عادي',
        managerNotes: '',
        deputyNotes: '',
        managerFlag: '',
        deputyFlag: '',
        fromManager: '',
        fromDeputy: '',
      );

      expect(doc.docDate, isNull);
      expect(doc.docTime, isNull);
      expect(doc.effectiveDocDate, equals('2026/10/15'));
      expect(doc.effectiveDocTime, equals('12:00'));
    });

    test('fromMap parses DOC_DATE and DOC_TIME fallback keys from raw API map', () {
      final apiMap = {
        'DOC_ID': '1M999',
        'DOC_NUMBER': '101',
        'DOC_TITLE': 'مكاتبة واردة',
        'DOC_DATE': '2026/10/18',
        'DOC_TIME': '14:45',
        'tawze3date': '2026/10/19',
        'tawze3time': '10:00',
      };

      final doc = DocumentModel.fromMap(apiMap);
      expect(doc.docDate, equals('2026/10/18'));
      expect(doc.docTime, equals('14:45'));
      expect(doc.tawze3Date, equals('2026/10/19'));
      expect(doc.tawze3Time, equals('10:00'));
    });
  });
}
