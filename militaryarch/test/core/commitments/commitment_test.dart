import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newmsdcarcheive/core/commitments/commitment.dart';

void main() {
  group('Commitment.parseApi', () {
    test('maps COMM_DATE, title segments, and null color', () {
      final items = Commitment.parseApi([
        {
          'TITLE':
              'الالتزام : اجتماع متابعة /المكان: قاعة القيادة /الاجراءات: مراجعة /المسئول: فرع العمليات',
          'COMM_DATE': '2023-06-10',
          'COMMITMENTS_SERIAL': '15379',
          'COLOR': null,
        },
      ]);

      expect(items, hasLength(1));
      expect(items.single.day, DateTime(2023, 6, 10));
      expect(
        items.single.title,
        'اجتماع متابعة\nالمكان: قاعة القيادة\nالمسئول: فرع العمليات',
      );
      expect(items.single.kind, CommitmentKind.otherBranch);
      expect(items.single.start, const TimeOfDay(hour: 0, minute: 0));
      expect(items.single.end, const TimeOfDay(hour: 0, minute: 0));
    });

    test('reads military time from the title and maps gray to personal', () {
      final items = Commitment.parseApi([
        {
          'TITLE':
              'الالتزام : حضور القائد سعت 1000 /المكان: الميدان /المسئول: القائد',
          'COMM_DATE': '2026-10-10',
          'COLOR': 'gray',
        },
      ]);

      expect(items.single.kind, CommitmentKind.highLevel);
      expect(items.single.roleLevel, 1);
      expect(items.single.start, const TimeOfDay(hour: 10, minute: 0));
      expect(items.single.end, const TimeOfDay(hour: 10, minute: 0));
      expect(items.single.title.startsWith('حضور القائد سعت 1000'), isTrue);
    });

    test('keeps same-day duplicates and drops unusable dates', () {
      final items = Commitment.parseApi([
        {
          'TITLE': 'الالتزام : نفس الحدث /المسئول: فرع أ',
          'COMM_DATE': '2024-01-02',
          'COLOR': 'red',
        },
        {
          'TITLE': 'الالتزام : نفس الحدث /المسئول: فرع ب',
          'COMM_DATE': '2024-01-02',
        },
        {
          'TITLE': 'الالتزام : تاريخ تالف',
          'COMM_DATE': '0002-09-28',
        },
        {
          'TITLE': 'الالتزام : بدون تاريخ',
        },
      ]);

      expect(items, hasLength(2));
      expect(items.every((item) => item.day == DateTime(2024, 1, 2)), isTrue);
      expect(items.first.kind, CommitmentKind.highLevel);
      expect(items.last.kind, CommitmentKind.otherBranch);
      expect(items.last.title, contains('فرع ب'));
    });

    test('reads getcalenderdata_tablet2 fields', () {
      final items = Commitment.parseApi({
        'statusCode': 200,
        'message': 'تم إستدعاء الإلتزمات بنجاح',
        'data': {
          'COMMITMENTS': [
            {
              'id': '105',
              'title':
                  'الالتزام: اجتماع متابعة / المكان: قاعة المؤتمرات / الفرع: فرع نظم المعلومات',
              'start': '2026-10-20T10:30',
              'color': '#dc3545',
              'rawTitle': 'اجتماع متابعة',
              'location': 'قاعة المؤتمرات',
              'commitmentTime': '10:30',
              'presenceTime': '10:00',
              'dressCode': 'الزي الرسمي',
              'incomingNumber': '4521',
              'letterDate': '2026-10-18',
              'roleLevel': 1,
              'branchCodes': '12,15',
              'branchNames': 'فرع التخطيط ، فرع نظم المعلومات',
              'officerIds': '29001011234567,29505051234567',
              'createdByName': 'عقيد / أحمد محمد',
            },
            {
              'id': '102',
              'title':
                  'الالتزام: مرور دوري / المكان: المبنى الرئيسي / الفرع: فرع نظم المعلومات',
              'start': '2026-10-15',
              'color': '#28a745',
              'rawTitle': 'مرور دوري',
              'location': 'المبنى الرئيسي',
              'commitmentTime': '',
              'presenceTime': '09:00',
              'dressCode': '',
              'incomingNumber': '',
              'letterDate': '',
              'roleLevel': 2,
              'branchCodes': '12',
              'branchNames': 'فرع نظم المعلومات',
              'officerIds': '',
              'createdByName': 'مقدم / محمود علي',
            },
          ],
        },
      });

      expect(items, hasLength(2));
      expect(items.first.day, DateTime(2026, 10, 15));
      expect(items.first.title, 'مرور دوري');
      expect(items.first.location, 'المبنى الرئيسي');
      expect(items.first.presenceTime, '09:00');
      expect(items.first.roleLevel, 2);
      expect(items.last.roleLevel, 1);
      expect(items.first.commitmentTime, isEmpty);
      expect(items.first.dressCode, isEmpty);
      expect(items.first.start, const TimeOfDay(hour: 9, minute: 0));

      expect(items.last.day, DateTime(2026, 10, 20));
      expect(items.last.title, 'اجتماع متابعة');
      expect(items.last.location, 'قاعة المؤتمرات');
      expect(items.last.presenceTime, '10:00');
      expect(items.last.commitmentTime, '10:30');
      expect(items.last.dressCode, 'الزي الرسمي');
      expect(items.last.start, const TimeOfDay(hour: 10, minute: 30));

      final restored = Commitment.decodeList(Commitment.encodeList(items));
      expect(restored.last.location, 'قاعة المؤتمرات');
      expect(restored.last.presenceTime, '10:00');
      expect(restored.last.commitmentTime, '10:30');
      expect(restored.last.dressCode, 'الزي الرسمي');
      expect(restored.first.presenceTime, '09:00');
      expect(restored.first.roleLevel, 2);
      expect(restored.last.roleLevel, 1);
      expect(restored.first.commitmentTime, isEmpty);
    });

    test('reads levelrole for manager, deputy, and branches', () {
      final items = Commitment.parseApi({
        'data': {
          'COMMITMENTS': [
            {
              'rawTitle': 'اجتماع المدير',
              'start': '2026-10-20T10:30',
              'roleLevel': 2,
              'levelrole': 1,
            },
            {
              'rawTitle': 'اجتماع النائب',
              'start': '2026-10-21',
              'levelrole': '2',
            },
            {
              'rawTitle': 'التزام فرع',
              'start': '2026-10-22',
              'levelrole': 3,
            },
          ],
        },
      });

      expect(items.map((item) => item.roleLevel).toList(), [1, 2, 3]);
      expect(items.first.kind, CommitmentKind.highLevel);
      expect(items[1].kind, CommitmentKind.otherBranch);
      expect(items.last.kind, CommitmentKind.otherBranch);

      final restored = Commitment.decodeList(Commitment.encodeList(items));
      expect(restored.map((item) => item.roleLevel).toList(), [1, 2, 3]);
    });

    test('sorts same-day commitments by manager first, deputy second, branches third', () {
      final items = Commitment.parseApi({
        'data': {
          'COMMITMENTS': [
            {
              'rawTitle': 'التزام فرع العمليات',
              'start': '2026-11-19T08:00',
              'levelrole': 3,
            },
            {
              'rawTitle': 'التزام النائب',
              'start': '2026-11-19T09:00',
              'levelrole': 2,
            },
            {
              'rawTitle': 'التزام المدير',
              'start': '2026-11-19T10:00',
              'levelrole': 1,
            },
          ],
        },
      });

      items.sort((a, b) {
        final roleA = a.roleLevel ?? 1;
        final roleB = b.roleLevel ?? 1;
        final byRole = roleA.compareTo(roleB);
        if (byRole != 0) return byRole;
        return (a.start.hour * 60 + a.start.minute)
            .compareTo(b.start.hour * 60 + b.start.minute);
      });

      expect(items.map((i) => i.roleLevel).toList(), [1, 2, 3]);
      expect(items[0].title, contains('المدير'));
      expect(items[1].title, contains('النائب'));
      expect(items[2].title, contains('العمليات'));
    });
  });
}
