import { LineCapStyle, PDFDocument, rgb } from 'pdf-lib';

/**
 * حرق الرسم اليدوي داخل الـ PDF.
 *
 * النقاط تُخزَّن معيارية (0..1) بالنسبة للصفحة كما تُعرض، فلا يتأثر الناتج
 * بمستوى التكبير أو دقة الشاشة. التحويل يراعي ثلاثة فروق بين إحداثيات
 * المتصفح وإحداثيات PDF:
 *
 * 1. المتصفح يبدأ من أعلى اليسار و y لأسفل، و PDF من أسفل اليسار و y لأعلى.
 * 2. كل صفحة قد يكون لها مقاس مختلف، فنقرأ مقاس كل صفحة على حدة.
 * 3. الصفحة قد تكون مُدارة (90/180/270)، والمستخدم يرسم على الشكل المعروض
 *    بعد الدوران، فنعكس الدوران للوصول لإحداثيات الصفحة الأصلية.
 */

function hexToRgb(hex) {
  const value = String(hex ?? '').replace('#', '');
  const full =
    value.length === 3
      ? value
          .split('')
          .map((c) => c + c)
          .join('')
      : value;
  const int = Number.parseInt(full, 16);
  if (Number.isNaN(int)) return rgb(0, 0, 0);
  return rgb(
    ((int >> 16) & 255) / 255,
    ((int >> 8) & 255) / 255,
    (int & 255) / 255,
  );
}

/**
 * (nx, ny) معياريان على الصفحة المعروضة → إحداثيات PDF الأصلية.
 *
 * مشتقة بتتبّع أركان الصفحة عبر كل زاوية دوران، ومُختبرة في
 * `npm run test:annotations`.
 *
 * @param {number} width  العرض الأصلي للصفحة (قبل الدوران)
 * @param {number} height الارتفاع الأصلي للصفحة (قبل الدوران)
 */
export function toPdfPoint(nx, ny, width, height, rotation) {
  switch (rotation) {
    case 90:
      return { x: ny * width, y: nx * height };
    case 180:
      return { x: (1 - nx) * width, y: ny * height };
    case 270:
      return { x: (1 - ny) * width, y: (1 - nx) * height };
    default:
      return { x: nx * width, y: (1 - ny) * height };
  }
}

export function normalizeRotation(angle) {
  const rounded = Math.round((angle ?? 0) / 90) * 90;
  return ((rounded % 360) + 360) % 360;
}

function strokeEntries(strokesByPage) {
  if (strokesByPage instanceof Map) return [...strokesByPage.entries()];
  return Object.entries(strokesByPage ?? {}).map(([key, value]) => [
    Number(key),
    value,
  ]);
}

/**
 * @param {Uint8Array} pdfBytes الملف الأصلي
 * @param {Map<number, Array>|Object} strokesByPage الرسم لكل صفحة (0-indexed)
 * @returns {Promise<Uint8Array>} ملف جديد بالرسم محروقاً فيه
 */
export async function burnStrokesIntoPdf(pdfBytes, strokesByPage) {
  // نمرر نسخة لأن مكتبات الـ PDF قد تستهلك المصفوفة الأصلية.
  const doc = await PDFDocument.load(pdfBytes.slice());
  const pages = doc.getPages();

  for (const [pageIndex, strokes] of strokeEntries(strokesByPage)) {
    const page = pages[pageIndex];
    if (!page || !strokes?.length) continue;

    const { width, height } = page.getSize();
    const rotation = normalizeRotation(page.getRotation?.().angle);

    // عند 90/270 يتبادل البعدان من منظور المستخدم.
    const displayWidth = rotation === 90 || rotation === 270 ? height : width;

    for (const stroke of strokes) {
      const points = stroke?.points ?? [];
      if (points.length < 2) continue;

      const color = hexToRgb(stroke.color);
      // السماكة معيارية بعرض الصفحة المعروضة لتبدو متسقة عبر المقاسات.
      const thickness = Math.max(0.4, (stroke.width ?? 0.004) * displayWidth);

      for (let i = 1; i < points.length; i += 1) {
        page.drawLine({
          start: toPdfPoint(
            points[i - 1].x,
            points[i - 1].y,
            width,
            height,
            rotation,
          ),
          end: toPdfPoint(points[i].x, points[i].y, width, height, rotation),
          thickness,
          color,
          opacity: stroke.opacity ?? 1,
          lineCap: LineCapStyle.Round,
        });
      }
    }
  }

  return doc.save();
}

export function hasStrokes(strokesByPage) {
  const values =
    strokesByPage instanceof Map
      ? [...strokesByPage.values()]
      : Object.values(strokesByPage ?? {});
  return values.some((list) => list?.length);
}

export function hasTextBoxes(boxes) {
  return Array.isArray(boxes) && boxes.some((box) => String(box?.text ?? '').trim());
}

export function hasAnnotations(strokesByPage, boxes) {
  return hasStrokes(strokesByPage) || hasTextBoxes(boxes);
}

/**
 * يحرق صناديق النص (توزيعات/تأشيرات) كصور PNG حتى يبقى العربي كما يُعرض.
 * `renderPng(box)` تُمرَّر من المتصفح لأنها تعتمد على Canvas.
 */
export async function burnTextBoxesIntoPdf(pdfBytes, boxes, renderPng) {
  const doc = await PDFDocument.load(pdfBytes.slice());
  const pages = doc.getPages();

  for (const box of boxes ?? []) {
    const page = pages[box.pageIndex];
    if (!page || !String(box.text ?? '').trim() || !renderPng) continue;

    const png = await renderPng(box);
    if (!png?.length) continue;

    const image = await doc.embedPng(png);
    const { width, height } = page.getSize();
    const rotation = normalizeRotation(page.getRotation?.().angle);
    const nw = Math.min(0.95, Math.max(0.04, box.normWidth ?? 0.28));
    const nh = Math.min(0.8, Math.max(0.03, box.normHeight ?? 0.08));
    const nx = Math.min(1 - nw, Math.max(0, box.x ?? 0.4));
    const ny = Math.min(1 - nh, Math.max(0, box.y ?? 0.3));

    const topLeft = toPdfPoint(nx, ny, width, height, rotation);
    const bottomRight = toPdfPoint(nx + nw, ny + nh, width, height, rotation);
    page.drawImage(image, {
      x: Math.min(topLeft.x, bottomRight.x),
      y: Math.min(topLeft.y, bottomRight.y),
      width: Math.abs(bottomRight.x - topLeft.x),
      height: Math.abs(bottomRight.y - topLeft.y),
    });
  }

  return doc.save();
}

export async function burnAllIntoPdf(pdfBytes, strokesByPage, boxes, renderPng) {
  let bytes = pdfBytes;
  if (hasStrokes(strokesByPage)) {
    bytes = await burnStrokesIntoPdf(bytes, strokesByPage);
  }
  if (hasTextBoxes(boxes)) {
    bytes = await burnTextBoxesIntoPdf(bytes, boxes, renderPng);
  }
  return bytes;
}
