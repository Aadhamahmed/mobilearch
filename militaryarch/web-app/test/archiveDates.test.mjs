import assert from 'node:assert/strict';
import {
  ARCHIVE_DEFAULT_DAYS,
  archiveDateRange,
  formatPathDate,
  matchesAmanah,
  parsePathDate,
} from '../src/api/normalize.js';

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

check('path dates round-trip as MM-DD-YYYY', () => {
  const date = new Date(2026, 7, 28);
  assert.equal(formatPathDate(date), '08-28-2026');
  const parsed = parsePathDate('08-28-2026');
  assert.equal(parsed.getFullYear(), 2026);
  assert.equal(parsed.getMonth(), 7);
  assert.equal(parsed.getDate(), 28);
});

check('archive default span is two days', () => {
  assert.equal(ARCHIVE_DEFAULT_DAYS, 2);
  const range = archiveDateRange();
  const from = parsePathDate(range.from);
  const to = parsePathDate(range.to);
  const days = Math.round((to - from) / 86400000);
  assert.equal(days, 2);
});

check('amanah filter matches the Flutter department name', () => {
  assert.equal(
    matchesAmanah('الامانه العامه لوزارة الدفاع — فرع أول'),
    true,
  );
  assert.equal(matchesAmanah('فرع الإشارة'), false);
});

console.log(`\n${passed} passed, ${failed} failed`);
if (failed) process.exit(1);
