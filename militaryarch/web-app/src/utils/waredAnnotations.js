export const INK_RED = '#e11d48';
export const INK_GREEN = '#15803d';

export function isOnFlag(value) {
  return value === true || value === 1 || value === '1' || value === '1.0';
}

export function viewerInkColor(mgrLevel) {
  return String(mgrLevel) === '2' ? INK_GREEN : INK_RED;
}

export function formatTasheratText(selected) {
  return (selected ?? [])
    .map((item) => {
      const name = String(item.name ?? item.tasherat_name ?? '').trim();
      const extra = String(item.extra ?? item.additionalText ?? '').trim();
      if (!name && !extra) return '';
      return extra ? `${name} ${extra}` : name;
    })
    .filter(Boolean)
    .join('\n');
}

export const ASASY_HEADER = '__أساسى__:';
export const MALOMYA_HEADER = '__معلومية__:';
const MANAGER_BRIEFING_CODE = '17744';

function isManagerBriefingBranch(branch) {
  return (
    String(branch?.code ?? '') === MANAGER_BRIEFING_CODE ||
    String(branch?.name ?? '').includes('إحاطة السيد المدير')
  );
}

function takeBriefing(list) {
  const rest = [];
  const briefing = [];
  for (const branch of list ?? []) {
    if (isManagerBriefingBranch(branch)) briefing.push(branch);
    else rest.push(branch);
  }
  return { rest, briefing };
}

export function composeDistributionText({
  selectedBranches = [],
  selectedOfficers = [],
  managerLevel,
  fromManager,
  fromDeputy,
}) {
  const level = String(managerLevel ?? '');
  let all = selectedBranches.map((branch) => ({ ...branch }));
  let added = [];

  if (level === '1' && isOnFlag(fromDeputy)) {
    added = all.filter((branch) => !isOnFlag(branch.isFromDeputy));
    all = all.filter((branch) => isOnFlag(branch.isFromDeputy));
  } else if (level === '2' && isOnFlag(fromManager)) {
    added = all.filter((branch) => !isOnFlag(branch.isFromManager));
    all = all.filter((branch) => isOnFlag(branch.isFromManager));
  } else if (level === '2' && isOnFlag(fromDeputy)) {
    added = all.filter((branch) => !isOnFlag(branch.isFromDeputy));
    all = all.filter((branch) => isOnFlag(branch.isFromDeputy));
  }

  if (level === '1') {
    const hide = new Set(['17744', '17745']);
    all = all.filter((branch) => !hide.has(String(branch.code)));
    added = added.filter((branch) => !hide.has(String(branch.code)));
  }

  const allSplit = takeBriefing(all);
  const addedSplit = takeBriefing(added);
  all = allSplit.rest;
  added = addedSplit.rest;
  const briefing = [...allSplit.briefing, ...addedSplit.briefing];

  const asasy = all
    .filter((branch) => Number(branch.type) === 1)
    .sort((a, b) => String(a.code).localeCompare(String(b.code)));
  const malomya = all
    .filter((branch) => Number(branch.type) !== 1)
    .sort((a, b) => String(a.code).localeCompare(String(b.code)));

  const parts = [];

  if (all.length) {
    if (asasy.length || malomya.length) parts.push(ASASY_HEADER);
    if (!asasy.length && malomya.length) parts.push(malomya[0].name);
    else if (asasy.length) parts.push(asasy[0].name);

    let malomyaToShow = [];
    if (asasy.length > 1) {
      malomyaToShow = [...malomya, ...asasy.slice(1)].sort((a, b) =>
        String(a.code).localeCompare(String(b.code)),
      );
    } else if (malomya.length && asasy.length) {
      malomyaToShow = [...malomya];
    } else if (malomya.length && !asasy.length) {
      malomyaToShow = malomya.slice(1);
    }

    if (malomyaToShow.length || added.length) {
      parts.push(MALOMYA_HEADER);
      if (malomyaToShow.length) {
        parts.push(malomyaToShow.map((branch) => branch.name).join('\n'));
      }
      if (added.length) {
        parts.push(added.map((branch) => `• ${branch.name}`).join('\n'));
      }
    }
  } else if (added.length) {
    const newAsasy = added.filter((branch) => Number(branch.type) === 1);
    let newMalomya = added.filter((branch) => Number(branch.type) !== 1);

    if (newAsasy.length) {
      parts.push(ASASY_HEADER);
      parts.push(`• ${newAsasy[0].name}`);
      if (newAsasy.length > 1) {
        if (!newMalomya.length) parts.push(MALOMYA_HEADER);
        parts.push(newAsasy.slice(1).map((branch) => `• ${branch.name}`).join('\n'));
      }
    } else if (newMalomya.length) {
      parts.push(ASASY_HEADER);
      parts.push(`• ${newMalomya[0].name}`);
      newMalomya = newMalomya.slice(1);
    }

    if (newMalomya.length) {
      if (!parts.includes(MALOMYA_HEADER)) parts.push(MALOMYA_HEADER);
      parts.push(newMalomya.map((branch) => `• ${branch.name}`).join('\n'));
    }
  }

  if (briefing.length) {
    if (!parts.includes(ASASY_HEADER) && !parts.includes(MALOMYA_HEADER)) {
      parts.push(ASASY_HEADER);
      const first = briefing[0];
      const firstNew = addedSplit.briefing.includes(first);
      parts.push(firstNew ? `• ${first.name}` : first.name);
      if (briefing.length > 1) {
        parts.push(MALOMYA_HEADER);
        parts.push(
          briefing
            .slice(1)
            .map((branch) =>
              addedSplit.briefing.includes(branch) ? `• ${branch.name}` : branch.name,
            )
            .join('\n'),
        );
      }
    } else {
      if (!parts.includes(MALOMYA_HEADER)) parts.push(MALOMYA_HEADER);
      parts.push(
        briefing
          .map((branch) =>
            addedSplit.briefing.includes(branch) ? `• ${branch.name}` : branch.name,
          )
          .join('\n'),
      );
    }
  }

  if (selectedOfficers.some((officer) => Number(officer.isComm) === 1) && !isOnFlag(fromManager)) {
    parts.push('**إحاطة السيد المدير**');
  }

  return parts.join('\n').trim();
}

function originalLineColor({ managerLevel, fromManager, fromDeputy, isFromOriginalDoc }) {
  if (!isFromOriginalDoc) {
    return viewerInkColor(managerLevel);
  }
  if (String(managerLevel) === '1') {
    return isOnFlag(fromDeputy) ? INK_GREEN : INK_RED;
  }
  if (String(managerLevel) === '2') {
    return isOnFlag(fromManager) ? INK_RED : INK_GREEN;
  }
  return INK_RED;
}

function headerColor(text, baseColor, ctx) {
  const isHeader = text.includes('أساسى') || text.includes('معلومية');
  if (!isHeader) return baseColor;
  const managerViewingDeputy =
    String(ctx.managerLevel) === '1' && isOnFlag(ctx.fromDeputy);
  const deputyViewingManager =
    String(ctx.managerLevel) === '2' && isOnFlag(ctx.fromManager);
  if (managerViewingDeputy || deputyViewingManager) return baseColor;
  return baseColor;
}

export function parseAnnotationSpans(text, ctx = {}) {
  const baseColor = originalLineColor(ctx);
  const newColor = viewerInkColor(ctx.managerLevel);
  const spans = [];

  String(text ?? '')
    .split('\n')
    .forEach((line, index, lines) => {
      if (line.includes('•')) {
        spans.push({
          text: line.replaceAll('•', '').trim(),
          color: newColor,
          underline: false,
          bold: true,
        });
      } else if (line.includes('**')) {
        line.split('**').forEach((part, partIndex) => {
          if (!part) return;
          spans.push({
            text: part,
            color: baseColor,
            underline: false,
            bold: partIndex % 2 === 1,
          });
        });
      } else if (line.includes('__')) {
        line.split('__').forEach((part, partIndex) => {
          if (!part) return;
          const underlined = partIndex % 2 === 1;
          spans.push({
            text: part,
            color: underlined ? headerColor(part, baseColor, ctx) : baseColor,
            underline: underlined,
            bold: true,
          });
        });
      } else if (line.trim()) {
        spans.push({
          text: line,
          color: baseColor,
          underline: false,
          bold: true,
        });
      }

      if (index < lines.length - 1) {
        spans.push({ text: '\n', color: baseColor, underline: false, bold: true });
      }
    });

  return spans;
}

export function createTextBox({
  kind,
  text,
  pageIndex = 0,
  x = kind === 'distribution' ? 0.55 : 0.38,
  y = kind === 'distribution' ? 0.28 : 0.32,
}) {
  return {
    id: `${kind}-${Date.now()}-${Math.random().toString(36).slice(2, 7)}`,
    kind,
    text,
    pageIndex,
    x,
    y,
    scale: 1,
  };
}

/// يلف سطور التأشيرة/التوزيع على عرض الصندوق عشان التحريق يطابق الشاشة.
export function wrapAnnotationLines(lines, maxWidth, measureWidth) {
  const cap = Number(maxWidth);
  if (!Number.isFinite(cap) || cap <= 0) return lines ?? [];

  const isSpace = (text) => /^\s+$/.test(text);
  const trimmed = (spans) => {
    const next = [...spans];
    while (next.length && isSpace(next[0].text)) next.shift();
    while (next.length && isSpace(next[next.length - 1].text)) next.pop();
    return next;
  };

  const wrapped = [];
  for (const line of lines ?? []) {
    let current = [];
    let currentWidth = 0;
    for (const span of line) {
      const pieces = String(span.text ?? '').split(/(\s+)/);
      for (const piece of pieces) {
        if (!piece) continue;
        if (!current.length && isSpace(piece)) continue;
        const width = measureWidth(piece);
        if (current.length && currentWidth + width > cap) {
          const ready = trimmed(current);
          if (ready.length) wrapped.push(ready);
          current = [];
          currentWidth = 0;
          if (isSpace(piece)) continue;
        }
        current.push({ ...span, text: piece });
        currentWidth += width;
      }
    }
    const ready = trimmed(current);
    if (ready.length) wrapped.push(ready);
  }
  return wrapped;
}
