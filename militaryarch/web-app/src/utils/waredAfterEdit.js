import { normalizeNumericId } from '../api/normalize.js';

const BRANCH_DIST_MARKER = '__BRANCH__';

function pad2(value) {
  return String(value).padStart(2, '0');
}

export function formatSqlDateTime(date = new Date()) {
  return (
    `${date.getFullYear()}-${pad2(date.getMonth() + 1)}-${pad2(date.getDate())} ` +
    `${pad2(date.getHours())}:${pad2(date.getMinutes())}:${pad2(date.getSeconds())}`
  );
}

function splitDateTime(date) {
  return {
    date: `${date.getFullYear()}-${pad2(date.getMonth() + 1)}-${pad2(date.getDate())}`,
    time: `${pad2(date.getHours())}:${pad2(date.getMinutes())}`,
  };
}

/// السيرفر يتوقع yyyy-MM-dd و HH:mm — أساسي 30 يوماً، معلومية 7.
export function plannedFinishParts(raw, mainFlag) {
  const text = String(raw ?? '').trim();
  if (text && text.toLowerCase() !== 'null') {
    const parsed = new Date(text.replace(' ', 'T'));
    if (!Number.isNaN(parsed.getTime())) return splitDateTime(parsed);

    const parts = text.split(/[ T]/);
    const datePart = (parts[0] ?? '').trim();
    if (datePart) {
      let timePart = (parts[1] ?? '').trim();
      if (timePart.length > 5) timePart = timePart.slice(0, 5);
      return { date: datePart, time: timePart || '00:00' };
    }
  }

  const days = Number(mainFlag) === 1 ? 30 : 7;
  const due = new Date();
  due.setDate(due.getDate() + days);
  return splitDateTime(due);
}

export function normalizeFlag(value) {
  if (value == null) return '0';
  if (typeof value === 'number') return String(Math.trunc(value));
  const text = String(value).trim();
  if (!text) return '0';
  if (text.endsWith('.0') && Number.isInteger(Number(text.slice(0, -2)))) {
    return text.slice(0, -2);
  }
  return text;
}

export function followUpFlagValue(value) {
  return value === true || value === 1 || value === '1' || value === '1.0'
    ? '1'
    : '0';
}

/// HTML date هو yyyy-MM-dd؛ التابلت يرسل finishmotab3adate بصيغة yyyy/MM/dd.
export function followUpDateValue(followUp, raw) {
  if (followUpFlagValue(followUp) !== '1') return '';
  const text = String(raw ?? '').trim();
  if (!text || text.toLowerCase() === 'null') return '';
  return text.replace(/-/g, '/');
}

export function resolvePersonCodeOptional({
  personNid,
  branchHeadNid,
  distributorNid,
}) {
  const person = normalizeNumericId(personNid);
  const branchHead = normalizeNumericId(branchHeadNid);
  const distributor = normalizeNumericId(distributorNid);

  if (person && person !== distributor) return person;
  if (branchHead) return branchHead;
  return person;
}

function asInt(value, fallback) {
  const parsed = Number.parseInt(String(value ?? ''), 10);
  return Number.isNaN(parsed) ? fallback : parsed;
}

/// توحيد (فرع + شخص) والإبقاء على أعلى MAIN_FLAG.
export function normalizeOutboundDistributions(dists, branchHeadByCode) {
  if (!Array.isArray(dists) || dists.length <= 1) return dists ?? [];

  const kept = new Map();
  for (const raw of dists) {
    const toDep = normalizeNumericId(raw.TO_DEP_CODE);
    if (!toDep) continue;

    const person = normalizeNumericId(raw.PERSON_CODE_OPTIONAL);
    const head = branchHeadByCode[toDep] ?? '';
    const personKey = person || head || '';
    const key = `${toDep}|${personKey}`;
    const score = asInt(raw.MAIN_FLAG, 0) === 1 ? 1 : 0;
    const prev = kept.get(key);

    if (!prev || score > prev._score) {
      const copy = { ...raw };
      if (!person && head) copy.PERSON_CODE_OPTIONAL = head;
      copy._score = score;
      kept.set(key, copy);
    }
  }

  return [...kept.values()].map((row) => {
    const copy = { ...row };
    delete copy._score;
    return copy;
  });
}

export function buildOutboundDistributions({
  selected = [],
  branches = [],
  commanderNid,
  commanderBranchCode,
  unitCode,
  documentId,
  now = new Date(),
}) {
  const nid = normalizeNumericId(commanderNid);
  const fromDist = normalizeNumericId(commanderBranchCode);
  const calcUnit = normalizeNumericId(unitCode);
  const exported = formatSqlDateTime(now);
  const userCreation = Number.parseInt(nid, 10) || nid;
  const headByCode = Object.fromEntries(
    (branches ?? []).map((branch) => [
      normalizeNumericId(branch.code),
      normalizeNumericId(branch.headNid),
    ]),
  );

  const rows = [];
  const seen = new Set();

  for (const item of selected ?? []) {
    const branchCode = normalizeNumericId(item.code);
    if (!branchCode) continue;
    const personRaw = normalizeNumericId(item.personNid);
    if (fromDist && branchCode === fromDist && (!personRaw || personRaw === nid)) continue;

    const person = resolvePersonCodeOptional({
      personNid: item.personNid,
      branchHeadNid: headByCode[branchCode] ?? '',
      distributorNid: nid,
    });
    const dedupeKey = `${branchCode}|${person}`;
    if (seen.has(dedupeKey)) continue;
    seen.add(dedupeKey);

    const mainFlag = asInt(item.type, 0) === 1 ? 1 : 0;
    const planned = plannedFinishParts(item.assignmentEndDate, mainFlag);
    const isOfficer = Boolean(normalizeNumericId(item.personNid));

    rows.push({
      DOC_ID: documentId,
      PERSON_CODE_OPTIONAL: person,
      TO_DEP_CODE: branchCode,
      DISTRIBUTION_NOTES: isOfficer ? '' : BRANCH_DIST_MARKER,
      PLANNED_FINISH_DATE: planned.date,
      PLANNED_FINISH_TIME: planned.time,
      MAIN_FLAG: mainFlag,
      USER_CREATION: userCreation,
      USER_CREATION_DATE: exported,
      FROM_DISRT_DEPT_CODE: fromDist,
      DOC_STATUS: 3,
      MGR_DIRSTRIBUTION_CONF: 1,
      CALC_TNZ_UNIT_CODE: calcUnit,
    });
  }

  return normalizeOutboundDistributions(rows, headByCode);
}

export function buildWaredAfterEditDoc({
  document,
  user,
  tasheratText = '',
  followUp = false,
  followUpDate = '',
  distributions = [],
}) {
  const mgrLevel = String(user?.mgr_level ?? '1');
  const notes = String(tasheratText ?? '').trim();
  const existingManager = String(document?.managerNotes ?? '').trim();
  const existingDeputy = String(document?.deputyNotes ?? '').trim();

  return {
    DOC_ID: String(document?.id ?? '').trim(),
    FROM_DEP_CODE: normalizeNumericId(document?.fromDepCode),
    DEPUTY_NOTES: mgrLevel === '1' ? existingDeputy : notes || existingDeputy,
    MANAGER_NOTES: mgrLevel === '1' ? notes || existingManager : existingManager,
    MGRFLAG: normalizeFlag(document?.managerFlag),
    DEBUTYFLAG: normalizeFlag(document?.deputyFlag),
    checkedVAR: followUpFlagValue(followUp),
    finishmotab3adate: followUpDateValue(followUp, followUpDate),
    CALC_TNZ_UNIT_CODE:
      normalizeNumericId(user?.calc_tnz_unit_code) ||
      normalizeNumericId(user?.hia_unit_code),
    debCODE: normalizeNumericId(user?.branch_code),
    MOTABAASETPERSONCODE: normalizeNumericId(user?.nid),
    distributions,
  };
}

/// يسطّح doc.* و doc.distributions[i].* مثل Dio ListFormat.multiCompatible.
export function flattenDocForm(doc) {
  const copy = { ...(doc ?? {}) };
  const distributions = copy.distributions ?? copy.DISTRIBUTIONS ?? [];
  delete copy.distributions;
  delete copy.DISTRIBUTIONS;

  const fields = {};
  for (const [key, value] of Object.entries(copy)) {
    fields[`doc.${key}`] = value == null ? '' : String(value);
  }

  if (Array.isArray(distributions)) {
    distributions.forEach((row, index) => {
      if (!row || typeof row !== 'object') return;
      for (const [key, value] of Object.entries(row)) {
        fields[`doc.distributions[${index}].${key}`] =
          value == null || String(value) === 'null' ? '' : String(value);
      }
    });
  }

  return fields;
}

export function apiBodySucceeded(data) {
  if (data == null) return true;
  let body = data;
  if (typeof data === 'string' && data.trim()) {
    try {
      body = JSON.parse(data);
    } catch {
      return true;
    }
  }
  if (!body || typeof body !== 'object' || Array.isArray(body)) return true;

  const status = body.statusCode ?? body.StatusCode ?? body.status;
  if (status == null) return true;
  if (typeof status === 'number') return status === 200 || status === 0;
  const text = String(status);
  return text === '200' || text === '0' || text.toLowerCase() === 'success';
}

export function apiBodyFailureMessage(data) {
  if (!data || typeof data !== 'object') return '';
  const message = String(data.message ?? '').trim();
  const nested = data.data;
  const exception =
    nested && typeof nested === 'object'
      ? String(nested.exception ?? '').trim()
      : '';
  if (message && exception) return `${message} — ${exception}`;
  if (exception) return exception;
  if (message) return message;
  const status = data.statusCode ?? data.StatusCode;
  if (status != null) return `خطأ من السيرفر (statusCode=${status})`;
  return '';
}

export function bytesToBase64(bytes) {
  const arr = bytes instanceof Uint8Array ? bytes : new Uint8Array(bytes ?? []);
  if (typeof Buffer !== 'undefined') {
    return Buffer.from(arr).toString('base64');
  }
  const chunk = 0x8000;
  let binary = '';
  for (let i = 0; i < arr.length; i += chunk) {
    binary += String.fromCharCode(...arr.subarray(i, i + chunk));
  }
  return btoa(binary);
}
