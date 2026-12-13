import 'package:flutter_test/flutter_test.dart';
import 'package:newmsdcarcheive/core/sync/sync_archive_wared.dart';

void main() {
  test('buildInsertArchiveWaredRequest builds exact DOCarchive JSON schema', () {
    final rawDoc = <String, dynamic>{
      'DOC_ID': '1M20262211115754',
      'FROM_DEP_CODE': '9990760012',
      'MGRFLAG': '0',
      'DEBUTYFLAG': '0',
      'DEPUTY_NOTES': 'ملاحظات النائب',
      'MANAGER_NOTES': 'ملاحظات القائد',
      'checkedVAR': '1',
      'finishmotab3adate': '2026-12-01',
      'CALC_TNZ_UNIT_CODE': '100652',
      'debCODE': '9990760015',
      'MOTABAASETPERSONCODE': '29501010101234',
      'distributions': [
        {
          'DOC_ID': '1M20262211115754',
          'PERSON_CODE_OPTIONAL': '29802020202345',
          'TO_DEP_CODE': '9990766860',
          'DISTRIBUTION_NOTES': 'للتنفيذ',
          'PLANNED_FINISH_DATE': '2026-12-25',
          'PLANNED_FINISH_TIME': '12:00',
          'MAIN_FLAG': '1',
          'USER_CREATION': '29501010101234',
          'USER_CREATION_DATE': '2026-11-25 11:00:00',
          'FROM_DISRT_DEPT_CODE': '9990760015',
          'DOC_STATUS': '3',
          'MGR_DIRSTRIBUTION_CONF': '1',
          'CALC_TNZ_UNIT_CODE': '100652',
        },
        {
          'DOC_ID': '1M20262211115754',
          'PERSON_CODE_OPTIONAL': '29903030303456',
          'TO_DEP_CODE': '',
          'DISTRIBUTION_NOTES': '',
          'PLANNED_FINISH_DATE': '2026-12-02',
          'PLANNED_FINISH_TIME': '09:00',
          'MAIN_FLAG': 0,
          'USER_CREATION': 29501010101234,
          'USER_CREATION_DATE': '2026-11-25 11:00:00',
          'FROM_DISRT_DEPT_CODE': '',
          'DOC_STATUS': 3.0,
          'MGR_DIRSTRIBUTION_CONF': 1,
          'CALC_TNZ_UNIT_CODE': '',
        },
      ],
    };

    final request = buildInsertArchiveWaredRequest(rawDoc);

    expect(request.keys.toList(), ['doc']);
    final doc = request['doc'] as Map<String, dynamic>;

    expect(doc.keys.toList(), [
      'DOC_ID',
      'FROM_DEP_CODE',
      'MGRFLAG',
      'DEBUTYFLAG',
      'DEPUTY_NOTES',
      'MANAGER_NOTES',
      'checkedVAR',
      'finishmotab3adate',
      'CALC_TNZ_UNIT_CODE',
      'debCODE',
      'MOTABAASETPERSONCODE',
      'distributions',
    ]);

    expect(doc['checkedVAR'], 1);
    expect(doc['checkedVAR'], isA<int>());
    expect(doc['DOC_ID'], '1M20262211115754');
    expect(doc['debCODE'], '9990760015');

    final dists = doc['distributions'] as List<Map<String, dynamic>>;
    expect(dists, hasLength(2));

    expect(dists[0].keys.toList(), [
      'DOC_ID',
      'PERSON_CODE_OPTIONAL',
      'TO_DEP_CODE',
      'DISTRIBUTION_NOTES',
      'PLANNED_FINISH_DATE',
      'PLANNED_FINISH_TIME',
      'MAIN_FLAG',
      'USER_CREATION',
      'USER_CREATION_DATE',
      'FROM_DISRT_DEPT_CODE',
      'DOC_STATUS',
      'MGR_DIRSTRIBUTION_CONF',
      'CALC_TNZ_UNIT_CODE',
    ]);

    expect(dists[0]['MAIN_FLAG'], 1);
    expect(dists[0]['USER_CREATION'], 29501010101234);
    expect(dists[0]['DOC_STATUS'], 3);
    expect(dists[0]['MGR_DIRSTRIBUTION_CONF'], 1);
    expect(dists[0]['TO_DEP_CODE'], '9990766860');

    // Fallbacks when TO_DEP_CODE / FROM_DISRT_DEPT_CODE / CALC_TNZ_UNIT_CODE are empty
    expect(dists[1]['TO_DEP_CODE'], '9990760015');
    expect(dists[1]['FROM_DISRT_DEPT_CODE'], '9990760015');
    expect(dists[1]['CALC_TNZ_UNIT_CODE'], '100652');
    expect(dists[1]['MAIN_FLAG'], 0);
    expect(dists[1]['DOC_STATUS'], 3);
  });
}
