import assert from 'node:assert/strict';
import {
  apiBodySucceeded,
  buildOutboundDistributions,
  buildWaredAfterEditDoc,
  flattenDocForm,
  followUpDateValue,
  plannedFinishParts,
  resolvePersonCodeOptional,
} from '../src/utils/waredAfterEdit.js';

let passed = 0;
let failed = 0;

function check(label, fn) {
  try {
    fn();
    console.log(`PASS  ${label}`);
    passed += 1;
  } catch (error) {
    console.log(`FAIL  ${label}\n      ${error.message}`);
    failed += 1;
  }
}

const branches = [
  { code: '10', headNid: '111' },
  { code: '20', headNid: '222' },
  { code: '99', headNid: '999' },
];

check('skips the commander own branch', () => {
  const rows = buildOutboundDistributions({
    selected: [
      { code: '99', type: 1 },
      { code: '10', type: 1 },
    ],
    branches,
    commanderNid: '555',
    commanderBranchCode: '99',
    unitCode: '700',
    documentId: 'DOC1',
    now: new Date('2026-08-30T12:00:00'),
  });
  assert.equal(rows.length, 1);
  assert.equal(rows[0].TO_DEP_CODE, '10');
  assert.equal(rows[0].PERSON_CODE_OPTIONAL, '111');
  assert.equal(rows[0].FROM_DISRT_DEPT_CODE, '99');
  assert.equal(rows[0].DISTRIBUTION_NOTES, '__BRANCH__');
});

check('keeps a specific officer instead of replacing with the branch head', () => {
  const rows = buildOutboundDistributions({
    selected: [{ code: '10', type: 0, personNid: '888' }],
    branches,
    commanderNid: '555',
    commanderBranchCode: '99',
    unitCode: '700',
    documentId: 'DOC1',
    now: new Date('2026-08-30T12:00:00'),
  });
  assert.equal(rows[0].PERSON_CODE_OPTIONAL, '888');
  assert.equal(rows[0].DISTRIBUTION_NOTES, '');
  assert.equal(rows[0].MAIN_FLAG, 0);
});

check('officer equal to the commander falls back to the branch head', () => {
  assert.equal(
    resolvePersonCodeOptional({
      personNid: '555',
      branchHeadNid: '111',
      distributorNid: '555',
    }),
    '111',
  );
});

check('planned finish uses a stored date or the default window', () => {
  assert.deepEqual(plannedFinishParts('2026-09-15 14:30:01', 1), {
    date: '2026-09-15',
    time: '14:30',
  });
  const asasy = plannedFinishParts('', 1);
  const malomya = plannedFinishParts('', 0);
  const asasyDue = new Date(`${asasy.date}T00:00:00`);
  const malomyaDue = new Date(`${malomya.date}T00:00:00`);
  const today = new Date();
  today.setHours(0, 0, 0, 0);
  const asasyDays = Math.round((asasyDue - today) / 86400000);
  const malomyaDays = Math.round((malomyaDue - today) / 86400000);
  assert.ok(asasyDays >= 29 && asasyDays <= 31);
  assert.ok(malomyaDays >= 6 && malomyaDays <= 8);
});

check('manager notes go to MANAGER_NOTES and deputy notes stay', () => {
  const doc = buildWaredAfterEditDoc({
    document: {
      id: 'DOC1',
      fromDepCode: '44',
      managerNotes: 'قديم مدير',
      deputyNotes: 'ملاحظات النائب',
      managerFlag: '1',
      deputyFlag: '0',
    },
    user: { nid: '555', mgr_level: '1', branch_code: '99', calc_tnz_unit_code: '700' },
    tasheratText: 'للعرض',
    followUp: true,
    followUpDate: '2026-09-01',
    distributions: [{ TO_DEP_CODE: '10' }],
  });
  assert.equal(doc.MANAGER_NOTES, 'للعرض');
  assert.equal(doc.DEPUTY_NOTES, 'ملاحظات النائب');
  assert.equal(doc.checkedVAR, '1');
  assert.equal(doc.finishmotab3adate, '2026/09/01');
  assert.equal(doc.FROM_DEP_CODE, '44');
  assert.equal(doc.debCODE, '99');
});

check('deputy writes DEPUTY_NOTES and leaves manager notes', () => {
  const doc = buildWaredAfterEditDoc({
    document: {
      id: 'DOC1',
      managerNotes: 'تأشيرة المدير',
      deputyNotes: '',
    },
    user: { nid: '555', mgr_level: '2', branch_code: '99' },
    tasheratText: 'للتوجيه',
    distributions: [],
  });
  assert.equal(doc.DEPUTY_NOTES, 'للتوجيه');
  assert.equal(doc.MANAGER_NOTES, 'تأشيرة المدير');
});

check('flatten uses doc.distributions[i] keys', () => {
  const fields = flattenDocForm({
    DOC_ID: 'DOC1',
    distributions: [
      { TO_DEP_CODE: '10', MAIN_FLAG: 1 },
      { TO_DEP_CODE: '20', MAIN_FLAG: 0 },
    ],
  });
  assert.equal(fields['doc.DOC_ID'], 'DOC1');
  assert.equal(fields['doc.distributions[0].TO_DEP_CODE'], '10');
  assert.equal(fields['doc.distributions[1].MAIN_FLAG'], '0');
  assert.equal(fields.distributions, undefined);
});

check('ASP statusCode 500 inside a 200 body is a failure', () => {
  assert.equal(apiBodySucceeded({ statusCode: 200 }), true);
  assert.equal(apiBodySucceeded({ statusCode: 500, message: 'fail' }), false);
  assert.equal(apiBodySucceeded({ StatusCode: '0' }), true);
});

check('follow-up date is empty when the flag is off', () => {
  assert.equal(followUpDateValue(false, '2026-09-01'), '');
  assert.equal(followUpDateValue(true, '2026-09-01'), '2026/09/01');
});

console.log(`\n${passed} passed, ${failed} failed`);
if (failed) process.exit(1);
