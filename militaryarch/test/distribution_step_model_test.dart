import 'package:flutter_test/flutter_test.dart';
import 'package:newmsdcarcheive/core/api/i_api_service.dart';
import 'package:newmsdcarcheive/core/api/mock_api_service.dart';
import 'package:newmsdcarcheive/core/api/real_api_service.dart';
import 'package:newmsdcarcheive/model/distribution_step_model.dart';

void main() {
  group('DistributionStepModel.parseTimelineApi', () {
    test('parses standard ArchiveApi data envelope and groups same-time sends',
        () {
      final raw = {
        'statusCode': 200,
        'data': [
          {
            'DOC_ID': '123',
            'SENDER': 'الأرشيف العام',
            'SEND_DATE': '2026/11/22 (09:15:00 )',
            'RECEIVER': 'السيد مدير الإدارة',
          },
          {
            'DOC_ID': '123',
            'SENDER': 'السيد مدير الإدارة',
            'SEND_DATE': '2026/11/22',
            'SEND_TIME': '10:30',
            'RECEIVER': 'فرع نظم المعلومات',
          },
          {
            'DOC_ID': '123',
            'SENDER': 'السيد مدير الإدارة',
            'SEND_DATE': '2026/11/22',
            'SEND_TIME': '10:30',
            'RECEIVER': 'فرع العمليات',
          },
        ],
      };

      final steps = DistributionStepModel.parseTimelineApi(raw);

      expect(steps.length, 2);

      expect(steps[0].stepIndex, 1);
      expect(steps[0].senderName, 'الأرشيف العام');
      expect(steps[0].date, '2026/11/22');
      expect(steps[0].time, '09:15:00');
      expect(steps[0].receivers.map((r) => r.name), ['السيد مدير الإدارة']);

      expect(steps[1].stepIndex, 2);
      expect(steps[1].senderName, 'السيد مدير الإدارة');
      expect(steps[1].date, '2026/11/22');
      expect(steps[1].time, '10:30');
      expect(
        steps[1].receivers.map((r) => r.name),
        ['فرع نظم المعلومات', 'فرع العمليات'],
      );
    });

    test('parses nested TIMELINE list and ISO timestamps', () {
      final raw = {
        'data': {
          'TIMELINE': [
            {
              'from_name': 'مقدم / أحمد علي',
              'to_name': 'رائد / محمود حسن',
              'action_date': '2026-11-22T14:20:00',
            },
          ],
        },
      };

      final steps = DistributionStepModel.parseTimelineApi(raw);

      expect(steps.length, 1);
      expect(steps[0].senderName, 'مقدم / أحمد علي');
      expect(steps[0].date, '2026-11-22');
      expect(steps[0].time, '14:20:00');
      expect(steps[0].receivers.first.name, 'رائد / محمود حسن');
    });

    test('parses real get_doc_timeline data.tracks response', () {
      final raw = {
        'statusCode': 200,
        'message': 'تم إستدعاء مسار التوزيع بنجاح',
        'data': {
          'tracks': [
            {
              'EventOrder': 1.0,
              'EventType': 'إنشاء المكاتبة',
              'EventDate': '2026/11/22         15:58',
              'ActorFrom': 'رئاسة هيئه العمليات',
              'ActorTo': '--',
              'Status': 'تم الإنشاء',
              'ActionDetails': '--',
              'PersonCode': null,
              'ParentPersonCode': null,
            },
            {
              'EventOrder': 2.0,
              'EventType': 'إرسال / تصدير',
              'EventDate': '2026/11/22         16:36',
              'ActorFrom': 'رئاسة هيئه العمليات',
              'ActorTo': '--',
              'Status': 'تم الإرسال',
              'ActionDetails': '--',
              'PersonCode': null,
              'ParentPersonCode': null,
            },
            {
              'EventOrder': 4.0,
              'EventType': 'توجيه / تكليف',
              'EventDate': '2026/11/22         10:42',
              'ActorFrom': 'لواء / ايمن عبداللة سالم سمسم',
              'ActorTo': 'عميد / ايمن محمد ابو بكر',
              'Status': 'لم يتم الاستلام',
              'ActionDetails': 'برجاء اتخاذ اللازم',
              'PersonCode': '28107032101717',
              'ParentPersonCode': 27111111600111.0,
            },
            {
              'EventOrder': 4.0,
              'EventType': 'توجيه / تكليف',
              'EventDate': '2026/11/22         11:00',
              'ActorFrom': 'عميد / عمرو عبدالرحمن محمد سيف',
              'ActorTo': 'مقدم / محمد حامد',
              'Status': 'تم الاستلام',
              'ActionDetails': 'برجاء اتخاذ اللازم',
              'PersonCode': '28405211900151',
              'ParentPersonCode': 27112112200171.0,
            },
            {
              'EventOrder': 5.0,
              'EventType': 'إجراء متخذ',
              'EventDate': '2026/11/22         11:03',
              'ActorFrom': 'مقدم / محمد حامد',
              'ActorTo': '--',
              'Status': 'تم التنفيذ',
              'ActionDetails': 'تم مخاطبة النواه وفي انتظار الرد\n',
              'PersonCode': '28405211900151',
              'ParentPersonCode': null,
            },
          ],
        },
      };

      final steps = DistributionStepModel.parseTimelineApi(raw);

      expect(steps.length, 2);

      expect(steps[0].stepIndex, 1);
      expect(steps[0].senderName, 'لواء / ايمن عبداللة سالم سمسم');
      expect(steps[0].receivers.first.name, 'عميد / ايمن محمد ابو بكر');
      expect(steps[0].receivers.first.isReceived, isFalse);
      expect(steps[0].receivers.first.receiveStatusLabel, 'لم يتم الاستلام');
      expect(steps[0].receivers.first.hasActionTaken, isFalse);
      expect(steps[0].receivers.first.actionStatusLabel, 'لم يتم أخذ إجراء');
      expect(steps[0].receivers.first.actionDetails, isNull);

      expect(steps[1].stepIndex, 2);
      expect(steps[1].senderName, 'عميد / عمرو عبدالرحمن محمد سيف');
      expect(steps[1].receivers.first.name, 'مقدم / محمد حامد');
      expect(steps[1].receivers.first.isReceived, isTrue);
      expect(steps[1].receivers.first.receiveStatusLabel, 'تم الاستلام');
      expect(steps[1].receivers.first.hasActionTaken, isTrue);
      expect(steps[1].receivers.first.actionStatusLabel, 'تم التنفيذ');
      expect(
        steps[1].receivers.first.actionDetails,
        'تم مخاطبة النواه وفي انتظار الرد',
      );
    });

    test('marks logged-in user as received by PersonCode while preserving others',
        () {
      final raw = {
        'statusCode': 200,
        'data': {
          'tracks': [
            {
              'EventOrder': 4.0,
              'EventType': 'توجيه / تكليف',
              'EventDate': '2026/11/21         08:59',
              'ActorFrom': 'عقيد / أحمد عبدالفتاح',
              'ActorTo': 'لواء / وليد عدلي عطية',
              'Status': 'لم يتم الاستلام',
              'ActionDetails': 'برجاء اتخاذ اللازم',
              'PersonCode': '26609061602456',
              'ParentPersonCode': 29909020104123.0,
            },
            {
              'EventOrder': 4.0,
              'EventType': 'توجيه / تكليف',
              'EventDate': '2026/11/21         08:59',
              'ActorFrom': 'عقيد / أحمد عبدالفتاح',
              'ActorTo': 'عميد / ضابط آخر',
              'Status': 'لم يتم الاستلام',
              'ActionDetails': 'برجاء اتخاذ اللازم',
              'PersonCode': '29999999999999',
              'ParentPersonCode': 29909020104123.0,
            },
          ],
        },
      };

      final steps = DistributionStepModel.parseTimelineApi(
        raw,
        currentUserNid: '26609061602456.0',
      );

      expect(steps.length, 1);
      expect(steps.first.receivers.length, 2);

      final me = steps.first.receivers[0];
      expect(me.name, 'لواء / وليد عدلي عطية');
      expect(me.isReceived, isTrue);
      expect(me.receiveStatusLabel, 'تم الاستلام');
      expect(me.hasActionTaken, isFalse);
      expect(me.actionStatusLabel, 'لم يتم أخذ إجراء');

      final other = steps.first.receivers[1];
      expect(other.name, 'عميد / ضابط آخر');
      expect(other.isReceived, isFalse);
      expect(other.receiveStatusLabel, 'لم يتم الاستلام');
    });

    test(
        'falls back to normalized Arabic name only when PersonCode is absent and does not override mismatched PersonCode',
        () {
      final raw = {
        'statusCode': 200,
        'data': {
          'tracks': [
            {
              'EventOrder': 4.0,
              'EventType': 'توجيه / تكليف',
              'EventDate': '2026/11/21         09:00',
              'ActorFrom': 'عقيد / أحمد عبدالفتاح',
              'ActorTo': 'لواء / وليد عدلى عطيه',
              'Status': 'لم يتم الاستلام',
              'PersonCode': null,
            },
            {
              'EventOrder': 4.0,
              'EventType': 'توجيه / تكليف',
              'EventDate': '2026/11/21         09:05',
              'ActorFrom': 'عقيد / أحمد عبدالفتاح',
              'ActorTo': 'لواء / وليد عدلي عطية',
              'Status': 'لم يتم الاستلام',
              'PersonCode': '21111111111111',
            },
          ],
        },
      };

      final steps = DistributionStepModel.parseTimelineApi(
        raw,
        currentUserNid: '26609061602456',
        currentUserName: 'لواء أ.ح / وليد عدلي عطية',
      );

      expect(steps.length, 2);
      // صف بدون PersonCode → يطابق بالاسم الموحد
      expect(steps[0].receivers.first.isReceived, isTrue);
      expect(steps[0].receivers.first.receiveStatusLabel, 'تم الاستلام');
      // صف به PersonCode مختلف → لا يطابق حتى لو الاسم متشابه
      expect(steps[1].receivers.first.isReceived, isFalse);
      expect(steps[1].receivers.first.receiveStatusLabel, 'لم يتم الاستلام');
    });

    test('returns empty list on empty payload', () {
      expect(DistributionStepModel.parseTimelineApi([]), isEmpty);
      expect(DistributionStepModel.parseTimelineApi({'data': []}), isEmpty);
      expect(DistributionStepModel.parseTimelineApi(null), isEmpty);
    });

    test('MockApiService and RealApiService satisfy IApiService.getDocTimeline',
        () async {
      final IApiService mockApi = MockApiService();
      final IApiService realApi = RealApiService();
      expect(realApi, isA<IApiService>());

      final result = await mockApi.getDocTimeline(
        calcTnzUnitCode: '100',
        docId: 'DOC_1',
      );
      expect(result.isSuccess, isTrue);
      final steps = DistributionStepModel.parseTimelineApi(result.data);
      expect(steps.length, 2);
    });

    test(
        'extracts parent sender unit and formats "الوحدة الأم - الفرع" without duplication',
        () {
      final raw = {
        'statusCode': 200,
        'data': {
          'tracks': [
            {
              'EventOrder': 1.0,
              'EventType': 'إنشاء المكاتبة',
              'EventDate': '2026/11/19         16:31',
              'ActorFrom': 'رئاسة هيئه التدريب',
              'ActorTo': '--',
            },
            {
              'EventOrder': 2.0,
              'EventType': 'إرسال / تصدير',
              'EventDate': '2026/11/19         18:32',
              'ActorFrom': 'رئاسة هيئه التدريب',
              'ActorTo': '--',
            },
          ],
        },
      };

      final parent =
          DistributionStepModel.extractSenderUnitFromTimelineApi(raw);
      expect(parent, 'رئاسة هيئه التدريب');

      // مختلفان → «الوحدة الأم - الفرع»
      expect(
        DistributionStepModel.formatFromDepWithParentUnit(
          fromDep: 'فرع الرماية',
          parentUnit: parent,
        ),
        'رئاسة هيئه التدريب - فرع الرماية',
      );

      // متطابقان (مع اختلاف الهمزة والتاء المربوطة) → بدون تكرار
      expect(
        DistributionStepModel.formatFromDepWithParentUnit(
          fromDep: 'الأمانة العامة لوزارة الدفاع',
          parentUnit: 'الامانه العامه لوزارة الدفاع',
        ),
        'الأمانة العامة لوزارة الدفاع',
      );

      // فارغ أو غير مسجل → الوحدة الأم فقط
      expect(
        DistributionStepModel.formatFromDepWithParentUnit(
          fromDep: 'غير مسجل',
          parentUnit: parent,
        ),
        'رئاسة هيئه التدريب',
      );

      // عند غياب الوحدة الأم (أوفلاين) → الفرع كما هو
      expect(
        DistributionStepModel.formatFromDepWithParentUnit(
          fromDep: 'فرع الرماية',
          parentUnit: '',
        ),
        'فرع الرماية',
      );
    });

    test(
        'marks unreceived recipient as received when they forward the document in a later step (by ParentPersonCode)',
        () {
      final raw = {
        'statusCode': 200,
        'data': {
          'tracks': [
            {
              'EventOrder': 4.0,
              'EventType': 'توجيه / تكليف',
              'EventDate': '2026/11/22         10:00',
              'ActorFrom': 'لواء / أيمن عبدالله',
              'ActorTo': 'عميد / أيمن محمد أبو بكر',
              'Status': 'لم يتم الاستلام',
              'PersonCode': '28107032101717',
              'ParentPersonCode': 27111111600111.0,
            },
            {
              'EventOrder': 4.0,
              'EventType': 'توجيه / تكليف',
              'EventDate': '2026/11/22         10:00',
              'ActorFrom': 'لواء / أيمن عبدالله',
              'ActorTo': 'عقيد / طارق حسن',
              'Status': 'لم يتم الاستلام',
              'PersonCode': '28999999999999',
              'ParentPersonCode': 27111111600111.0,
            },
            {
              'EventOrder': 4.0,
              'EventType': 'توجيه / تكليف',
              'EventDate': '2026/11/22         10:30',
              'ActorFrom': 'عميد / أيمن محمد أبو بكر',
              'ActorTo': 'مقدم / محمد حامد',
              'Status': 'لم يتم الاستلام',
              'PersonCode': '28405211900151',
              'ParentPersonCode': 28107032101717.0,
            },
          ],
        },
      };

      final steps = DistributionStepModel.parseTimelineApi(raw);

      expect(steps.length, 2);
      // عميد / أيمن أرسل لاحقاً لمقدم / محمد → حالته تتحول إلى تم الاستلام
      expect(steps[0].receivers[0].name, 'عميد / أيمن محمد أبو بكر');
      expect(steps[0].receivers[0].isReceived, isTrue);
      expect(steps[0].receivers[0].receiveStatusLabel, 'تم الاستلام');

      // عقيد / طارق لم يرسل لأحد لاحقاً → يظل لم يتم الاستلام
      expect(steps[0].receivers[1].name, 'عقيد / طارق حسن');
      expect(steps[0].receivers[1].isReceived, isFalse);
      expect(steps[0].receivers[1].receiveStatusLabel, 'لم يتم الاستلام');

      // مقدم / محمد في آخر مرحلة لم يرسل لأحد → يظل لم يتم الاستلام
      expect(steps[1].receivers.first.isReceived, isFalse);
    });

    test(
        'marks unreceived recipient as received by normalized Arabic name when codes are missing',
        () {
      final raw = {
        'statusCode': 200,
        'data': {
          'tracks': [
            {
              'EventOrder': 4.0,
              'EventType': 'توجيه / تكليف',
              'EventDate': '2026/11/22         09:00',
              'ActorFrom': 'لواء / قائد الوحدة',
              'ActorTo': 'عميد / ايمن محمد ابو بكر',
              'Status': 'لم يتم الاستلام',
            },
            {
              'EventOrder': 4.0,
              'EventType': 'توجيه / تكليف',
              'EventDate': '2026/11/22         09:20',
              'ActorFrom': 'عميد أ.ح / أيمن محمد أبو بكر',
              'ActorTo': 'رائد / محمود علي',
              'Status': 'لم يتم الاستلام',
            },
          ],
        },
      };

      final steps = DistributionStepModel.parseTimelineApi(raw);

      expect(steps.length, 2);
      expect(steps[0].receivers.first.isReceived, isTrue);
      expect(steps[0].receivers.first.receiveStatusLabel, 'تم الاستلام');
      expect(steps[1].receivers.first.isReceived, isFalse);
    });

    test(
        'only checks subsequent steps so a later return to an earlier sender stays unreceived',
        () {
      final raw = {
        'statusCode': 200,
        'data': {
          'tracks': [
            {
              'EventOrder': 4.0,
              'EventType': 'توجيه / تكليف',
              'EventDate': '2026/11/22         09:00',
              'ActorFrom': 'لواء / أحمد سمير',
              'ActorTo': 'عميد / خالد منصور',
              'Status': 'لم يتم الاستلام',
              'PersonCode': '2002',
              'ParentPersonCode': '1001',
            },
            {
              'EventOrder': 4.0,
              'EventType': 'توجيه / تكليف',
              'EventDate': '2026/11/22         10:00',
              'ActorFrom': 'عميد / خالد منصور',
              'ActorTo': 'لواء / أحمد سمير',
              'Status': 'لم يتم الاستلام',
              'PersonCode': '1001',
              'ParentPersonCode': '2002',
            },
          ],
        },
      };

      final steps = DistributionStepModel.parseTimelineApi(raw);

      expect(steps.length, 2);
      // عميد خالد أرسل بعد استلامه → تم الاستلام
      expect(steps[0].receivers.first.isReceived, isTrue);
      // لواء أحمد استلمها راجعة في المرحلة 2 ولم يرسل بعدها → يظل لم يتم الاستلام
      expect(steps[1].receivers.first.isReceived, isFalse);
    });
  });
}
