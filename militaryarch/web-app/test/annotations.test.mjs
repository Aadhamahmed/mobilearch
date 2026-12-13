import assert from 'node:assert/strict';
import { PDFDocument } from 'pdf-lib';
import {
  burnStrokesIntoPdf,
  hasStrokes,
  normalizeRotation,
  toPdfPoint,
} from '../src/utils/pdfAnnotations.js';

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

async function checkAsync(label, fn) {
  try {
    await fn();
    console.log(`PASS  ${label}`);
    passed += 1;
  } catch (error) {
    console.log(`FAIL  ${label}\n      ${error.message}`);
    failed += 1;
  }
}

const W = 600;
const H = 800;

function near(actual, expected, label) {
  assert.ok(
    Math.abs(actual.x - expected.x) < 0.001 &&
      Math.abs(actual.y - expected.y) < 0.001,
    `${label}: got (${actual.x}, ${actual.y}) want (${expected.x}, ${expected.y})`,
  );
}

// ── زوايا الصفحة المعروضة → أركان PDF الصحيحة لكل دوران ──────────────
// المعروض (0,0) = أعلى اليسار، (1,1) = أسفل اليمين.
// PDF (0,0) = أسفل اليسار، (W,H) = أعلى اليمين.

check('rotation 0: displayed top-left maps to PDF top-left', () => {
  near(toPdfPoint(0, 0, W, H, 0), { x: 0, y: H }, 'top-left');
});

check('rotation 0: displayed bottom-right maps to PDF bottom-right', () => {
  near(toPdfPoint(1, 1, W, H, 0), { x: W, y: 0 }, 'bottom-right');
});

check('rotation 90: displayed top-left maps to PDF bottom-left', () => {
  near(toPdfPoint(0, 0, W, H, 90), { x: 0, y: 0 }, 'top-left');
});

check('rotation 90: displayed bottom-right maps to PDF top-right', () => {
  near(toPdfPoint(1, 1, W, H, 90), { x: W, y: H }, 'bottom-right');
});

check('rotation 180: displayed top-left maps to PDF bottom-right', () => {
  near(toPdfPoint(0, 0, W, H, 180), { x: W, y: 0 }, 'top-left');
});

check('rotation 180: displayed bottom-right maps to PDF top-left', () => {
  near(toPdfPoint(1, 1, W, H, 180), { x: 0, y: H }, 'bottom-right');
});

check('rotation 270: displayed top-left maps to PDF top-right', () => {
  near(toPdfPoint(0, 0, W, H, 270), { x: W, y: H }, 'top-left');
});

check('rotation 270: displayed bottom-right maps to PDF bottom-left', () => {
  near(toPdfPoint(1, 1, W, H, 270), { x: 0, y: 0 }, 'bottom-right');
});

check('all rotations keep points inside the page box', () => {
  for (const rotation of [0, 90, 180, 270]) {
    for (const nx of [0, 0.25, 0.5, 0.9, 1]) {
      for (const ny of [0, 0.3, 0.7, 1]) {
        const p = toPdfPoint(nx, ny, W, H, rotation);
        assert.ok(
          p.x >= -0.001 && p.x <= W + 0.001,
          `x out of range at r=${rotation} (${nx},${ny}): ${p.x}`,
        );
        assert.ok(
          p.y >= -0.001 && p.y <= H + 0.001,
          `y out of range at r=${rotation} (${nx},${ny}): ${p.y}`,
        );
      }
    }
  }
});

check('centre stays centre under every rotation', () => {
  for (const rotation of [0, 90, 180, 270]) {
    near(
      toPdfPoint(0.5, 0.5, W, H, rotation),
      { x: W / 2, y: H / 2 },
      `centre r=${rotation}`,
    );
  }
});

check('normalizeRotation clamps and wraps', () => {
  assert.equal(normalizeRotation(0), 0);
  assert.equal(normalizeRotation(90), 90);
  assert.equal(normalizeRotation(-90), 270);
  assert.equal(normalizeRotation(450), 90);
  assert.equal(normalizeRotation(undefined), 0);
  assert.equal(normalizeRotation(89), 90);
});

check('hasStrokes detects content in Map and plain object', () => {
  assert.equal(hasStrokes(new Map()), false);
  assert.equal(hasStrokes(new Map([[0, []]])), false);
  assert.equal(hasStrokes(new Map([[2, [{ points: [] }]]])), true);
  assert.equal(hasStrokes({}), false);
  assert.equal(hasStrokes({ 1: [{ points: [] }] }), true);
  assert.equal(hasStrokes(null), false);
});

// ── حرق فعلي في ملف متعدد الصفحات بمقاسات مختلفة ────────────────────

function strokeAcross() {
  return [
    {
      color: '#ff0000',
      width: 0.004,
      points: [
        { x: 0.1, y: 0.1 },
        { x: 0.5, y: 0.5 },
        { x: 0.9, y: 0.8 },
      ],
    },
  ];
}

async function buildSample() {
  const doc = await PDFDocument.create();
  doc.addPage([600, 800]); // بورتريه
  doc.addPage([1000, 500]); // لاندسكيب بمقاس مختلف
  const rotated = doc.addPage([600, 800]);
  rotated.setRotation({ angle: 90, type: 'degrees' });
  return new Uint8Array(await doc.save());
}

await checkAsync('burn produces a valid PDF and preserves page count', async () => {
  const original = await buildSample();
  const out = await burnStrokesIntoPdf(original, new Map([[0, strokeAcross()]]));

  assert.ok(out.length > 0, 'output is empty');
  const reloaded = await PDFDocument.load(out);
  assert.equal(reloaded.getPageCount(), 3, 'page count changed');
});

await checkAsync('burn keeps the original bytes untouched', async () => {
  const original = await buildSample();
  const snapshot = original.slice();
  await burnStrokesIntoPdf(original, new Map([[0, strokeAcross()]]));
  assert.deepEqual(
    [...original],
    [...snapshot],
    'the original array was mutated',
  );
});

await checkAsync('burn writes only to the targeted pages', async () => {
  const original = await buildSample();
  const onlyPage2 = await burnStrokesIntoPdf(
    original,
    new Map([[1, strokeAcross()]]),
  );
  const allPages = await burnStrokesIntoPdf(
    original,
    new Map([
      [0, strokeAcross()],
      [1, strokeAcross()],
      [2, strokeAcross()],
    ]),
  );
  assert.ok(
    allPages.length > onlyPage2.length,
    'drawing on three pages should produce more content than one',
  );
});

await checkAsync('burn handles a rotated page without throwing', async () => {
  const original = await buildSample();
  const out = await burnStrokesIntoPdf(original, new Map([[2, strokeAcross()]]));
  const reloaded = await PDFDocument.load(out);
  assert.equal(reloaded.getPageCount(), 3);
  assert.equal(reloaded.getPages()[2].getRotation().angle, 90);
});

await checkAsync('empty and single-point strokes are ignored', async () => {
  const original = await buildSample();
  const baseline = await burnStrokesIntoPdf(original, new Map());
  const noop = await burnStrokesIntoPdf(
    original,
    new Map([
      [0, []],
      [1, [{ points: [{ x: 0.5, y: 0.5 }], color: '#000' }]],
    ]),
  );
  assert.equal(
    noop.length,
    baseline.length,
    'a single point should not draw anything',
  );
});

await checkAsync('out-of-range page index is skipped safely', async () => {
  const original = await buildSample();
  const out = await burnStrokesIntoPdf(
    original,
    new Map([[99, strokeAcross()]]),
  );
  const reloaded = await PDFDocument.load(out);
  assert.equal(reloaded.getPageCount(), 3);
});

console.log(`\n${passed}/${passed + failed} passed`);
process.exit(failed ? 1 : 0);
