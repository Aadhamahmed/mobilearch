import { parseAnnotationSpans, wrapAnnotationLines } from './waredAnnotations';

/// يرسم نص الصندوق على Canvas بنفس ألوان الشاشة ثم يرجّع PNG.
export function renderAnnotationPng(box, ctx = {}) {
  const spans = parseAnnotationSpans(box.text, {
    managerLevel: ctx.managerLevel,
    fromManager: ctx.fromManager,
    fromDeputy: ctx.fromDeputy,
    isFromOriginalDoc: box.kind === 'distribution',
  });

  const fontSize = 16 * (box.scale || 1);
  const lineHeight = fontSize * 1.15;
  const padding = 8;
  const canvas = document.createElement('canvas');
  const context = canvas.getContext('2d');
  context.font = `700 ${fontSize}px Arial, Tahoma, sans-serif`;

  let lines = [];
  let current = [];
  for (const span of spans) {
    if (span.text === '\n') {
      lines.push(current);
      current = [];
      continue;
    }
    current.push(span);
  }
  if (current.length) lines.push(current);

  const maxContent = box.pixelWidth
    ? Math.max(24, box.pixelWidth - padding * 2)
    : 0;
  if (maxContent) {
    lines = wrapAnnotationLines(lines, maxContent, (text) =>
      context.measureText(text).width,
    );
  }

  const widths = lines.map((line) =>
    line.reduce((sum, span) => sum + context.measureText(span.text).width, 0),
  );
  const textWidth = Math.max(80, ...widths, 0);
  const textHeight = Math.max(lineHeight, lines.length * lineHeight);
  const cssWidth = box.pixelWidth || textWidth + padding * 2;
  const cssHeight = box.pixelHeight || textHeight + padding * 2;
  const ratio = 2;

  canvas.width = Math.ceil(cssWidth * ratio);
  canvas.height = Math.ceil(cssHeight * ratio);
  context.setTransform(ratio, 0, 0, ratio, 0, 0);
  context.clearRect(0, 0, canvas.width, canvas.height);
  context.font = `700 ${fontSize}px Arial, Tahoma, sans-serif`;
  // ltr + align right فقط — direction:rtl مع الإزاحة اليدوية كانت بتشيفت يمين.
  context.direction = 'ltr';
  context.textAlign = 'right';
  context.textBaseline = 'top';

  const right = cssWidth - padding;
  lines.forEach((line, index) => {
    let x = right;
    const y = padding + index * lineHeight;
    for (const span of line) {
      context.fillStyle = span.color;
      context.fillText(span.text, x, y);
      const w = context.measureText(span.text).width;
      if (span.underline) {
        context.strokeStyle = span.color;
        context.lineWidth = 1;
        context.beginPath();
        context.moveTo(x - w, y + fontSize + 1);
        context.lineTo(x, y + fontSize + 1);
        context.stroke();
      }
      x -= w;
    }
  });

  const dataUrl = canvas.toDataURL('image/png');
  const binary = atob(dataUrl.split(',')[1] ?? '');
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i += 1) bytes[i] = binary.charCodeAt(i);
  return bytes;
}
