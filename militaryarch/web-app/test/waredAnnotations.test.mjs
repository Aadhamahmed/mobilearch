import assert from 'node:assert/strict';
import {
  composeDistributionText,
  formatTasheratText,
  parseAnnotationSpans,
  viewerInkColor,
  wrapAnnotationLines,
} from '../src/utils/waredAnnotations.js';
import { hasAnnotations, hasTextBoxes } from '../src/utils/pdfAnnotations.js';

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

check('tasherat lines join template with extra text', () => {
  const text = formatTasheratText([
    { name: 'للعرض', extra: 'مع التوصية' },
    { name: 'للعلم' },
  ]);
  assert.equal(text, 'للعرض مع التوصية\nللعلم');
});

check('plain distributions use headers without bullets', () => {
  const text = composeDistributionText({
    selectedBranches: [
      { code: '10', name: 'فرع أول', type: 1 },
      { code: '20', name: 'فرع ثان', type: 0 },
    ],
    managerLevel: '1',
    fromManager: false,
    fromDeputy: false,
  });
  assert.match(text, /__أساسى__:/);
  assert.match(text, /فرع أول/);
  assert.match(text, /__معلومية__:/);
  assert.match(text, /فرع ثان/);
  assert.doesNotMatch(text, /•/);
});

check('new-only additions on a deputy document use bullets', () => {
  const text = composeDistributionText({
    selectedBranches: [
      { code: '10', name: 'فرع أول', type: 1, isFromDeputy: '0' },
      { code: '20', name: 'فرع ثان', type: 0, isFromDeputy: '0' },
    ],
    managerLevel: '1',
    fromDeputy: true,
  });
  assert.match(text, /__أساسى__:/);
  assert.match(text, /• فرع أول/);
  assert.match(text, /__معلومية__:/);
  assert.match(text, /• فرع ثان/);
});

check('manager viewing deputy splits original vs new', () => {
  const text = composeDistributionText({
    selectedBranches: [
      { code: '10', name: 'أصل النائب', type: 1, isFromDeputy: '1' },
      { code: '20', name: 'إضافة المدير', type: 0, isFromDeputy: '0' },
    ],
    managerLevel: '1',
    fromDeputy: true,
  });
  assert.match(text, /أصل النائب/);
  assert.match(text, /• إضافة المدير/);
  assert.doesNotMatch(text, /• أصل النائب/);
});

check('viewer ink is green for deputy and red for manager', () => {
  assert.equal(viewerInkColor('2'), '#15803d');
  assert.equal(viewerInkColor('1'), '#e11d48');
});

check('parse underlines header words but not the colon', () => {
  const spans = parseAnnotationSpans('__أساسى__:\n• فرع', {
    managerLevel: '1',
    isFromOriginalDoc: true,
  });
  const underlined = spans.filter((span) => span.underline).map((span) => span.text);
  assert.deepEqual(underlined, ['أساسى']);
  assert.ok(spans.some((span) => span.text === ':'));
  assert.ok(spans.some((span) => span.text === 'فرع'));
  assert.ok(!spans.some((span) => span.text.includes('•')));
});

check('manager briefing branch is always last', () => {
  const text = composeDistributionText({
    selectedBranches: [
      { code: '17744', name: 'إحاطة السيد المدير', type: 0 },
      { code: '10', name: 'فرع أول', type: 1 },
      { code: '20', name: 'فرع ثان', type: 0 },
    ],
    managerLevel: '2',
    fromManager: false,
    fromDeputy: false,
  });
  assert.match(text, /فرع أول/);
  assert.match(text, /فرع ثان/);
  assert.ok(text.indexOf('فرع ثان') < text.indexOf('إحاطة السيد المدير'));
  assert.ok(text.trim().endsWith('إحاطة السيد المدير'));
});

check('hasTextBoxes and hasAnnotations', () => {
  assert.equal(hasTextBoxes([]), false);
  assert.equal(hasTextBoxes([{ text: '  ' }]), false);
  assert.equal(hasTextBoxes([{ text: 'تأشيرة' }]), true);
  assert.equal(hasAnnotations(new Map(), [{ text: 'تأشيرة' }]), true);
  assert.equal(hasAnnotations(new Map(), []), false);
});

check('wrapAnnotationLines keeps the box width and does not grow right', () => {
  const measure = (text) => String(text).length * 10;
  const wrapped = wrapAnnotationLines(
    [[{ text: 'aaa bbb ccc', color: '#000' }]],
    50,
    measure,
  );
  assert.ok(wrapped.length >= 2);
  for (const line of wrapped) {
    const joined = line.map((span) => span.text).join('');
    assert.equal(joined, joined.trim());
    const width = line.reduce((sum, span) => sum + measure(span.text), 0);
    assert.ok(width <= 50, `line width ${width} exceeded 50`);
  }
});

console.log(`\n${passed}/${passed + failed} passed`);
process.exit(failed ? 1 : 0);
