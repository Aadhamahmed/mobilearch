import { APP_VERSION } from './config';
import {
  errorMessage,
  http,
  isGatewayStatus,
  notifyUnauthorized,
  UNREACHABLE_MESSAGE,
} from './http';
import {
  asObject,
  archiveDateRange,
  defaultDateRange,
  normalizeNumericId,
  saderUnitCode,
  toTimestamp,
  unwrapData,
  waredUnitCode,
} from './normalize';

/// السيرفر بيرجّع أكواد غير 200 مع body صالح — نفس منطق _postDocumentList.
const acceptAnyHttpStatus = (status) => status !== null && status < 600;

async function postDocumentList(path, body) {
  try {
    const response = await http.post(path, body, {
      validateStatus: acceptAnyHttpStatus,
    });

    if (response.status === 200) {
      return { ok: true, data: unwrapData(response.data) };
    }

    // القبول الواسع للـ status بيمنع الـ interceptor من رفض 401، فنبلّغ يدوياً
    // وإلا التوكن المنتهي كان هيظهر كأنه لا توجد مكاتبات.
    if (response.status === 401) {
      notifyUnauthorized();
      return { ok: false, message: 'غير مصرح — يرجى تسجيل الدخول مرة أخرى' };
    }

    // لازم قبل فحص الـ body، وإلا رد خطأ الـ proxy يُقرأ كأنه بيانات مكاتبات.
    if (isGatewayStatus(response.status)) {
      return { ok: false, message: UNREACHABLE_MESSAGE };
    }

    if (response.data && typeof response.data === 'object') {
      const unwrapped = unwrapData(response.data);
      if (Array.isArray(unwrapped.DOCS) || Array.isArray(unwrapped.docs)) {
        return { ok: true, data: unwrapped };
      }
    }

    const errorMsg =
      response.data && typeof response.data === 'object'
        ? (response.data.Message || response.data.message)
        : null;
    return { ok: false, message: errorMsg || `خطأ من السيرفر (${response.status})` };
  } catch (error) {
    return { ok: false, message: errorMessage(error) };
  }
}

function asList(value) {
  return Array.isArray(value) ? value : [];
}

/// DEPNAMEACC[{FROM_DEP_CODE, DEP_NAME_ACC}] → خريطة كود الجهة إلى اسمها.
function buildDepNames(data) {
  const names = new Map();
  for (const raw of asList(data.DEPNAMEACC)) {
    const row = asObject(raw);
    const code = normalizeNumericId(row.FROM_DEP_CODE);
    const name = String(row.DEP_NAME_ACC ?? '').trim();
    if (code && name) names.set(code, name);
  }
  return names;
}

function mapDocument(raw, { depNames, inbox }) {
  const doc = asObject(raw);
  const fromDepCode = normalizeNumericId(doc.FROM_DEP_CODE);
  const inlineToDep = String(doc.TO_DEP_NAME ?? '').trim();

  return {
    id: String(doc.DOC_ID ?? '').trim(),
    inbox,
    number: String(doc.DOC_NUMBER ?? '').trim(),
    date: String(doc.DOC_DATE ?? '').trim(),
    time: String(doc.DOC_TIME ?? '').trim(),
    timestamp: toTimestamp(doc.DOC_DATE, doc.DOC_TIME),
    title: String(doc.DOC_TITLE ?? '').trim(),
    summary: String(doc.DOC_SUMMARY ?? '').trim(),
    party: inbox === 'sader' ? inlineToDep : depNames.get(fromDepCode) ?? fromDepCode,
    fromDepCode,
    fileName: String(doc.ARC_FILE_NAME ?? '').trim(),
    secCode: normalizeNumericId(doc.SEC_CODE),
    priorityCode: normalizeNumericId(doc.PRIORITY_CODE),
    confirmed: normalizeNumericId(doc.CONFIRMED_FLAG) === '1',
    fromManager: normalizeNumericId(doc.FROM_MANAGER ?? doc.from_manager) === '1',
    fromDeputy: normalizeNumericId(doc.FROM_DEPUTY ?? doc.from_deputy) === '1',
    managerNotes: String(doc.MANAGER_NOTES ?? doc.manager_notes ?? '').trim(),
    deputyNotes: String(doc.DEPUTY_NOTES ?? doc.deputy_notes ?? '').trim(),
    managerFlag: normalizeNumericId(doc.MGRFLAG ?? doc.manager_flag) || '0',
    deputyFlag: normalizeNumericId(doc.DEBUTYFLAG ?? doc.deputy_flag) || '0',
  };
}

function mapDocuments(data, inbox) {
  const depNames = buildDepNames(data);
  return asList(data.DOCS)
    .map((raw) => mapDocument(raw, { depNames, inbox }))
    .filter((doc) => doc.id)
    .sort((a, b) => b.timestamp - a.timestamp);
}

/// POST Wareddocs — body { unitDeptCode: branch_code, FROM_DATE, TO_DATE, version }.
export async function fetchWaredDocuments(user, range = defaultDateRange()) {
  const unitDeptCode = waredUnitCode(user);
  if (!unitDeptCode) {
    return { ok: false, message: 'بيانات المستخدم غير متوفرة لجلب الوارد' };
  }

  const result = await postDocumentList('Wareddocs', {
    unitDeptCode,
    FROM_DATE: range.from,
    TO_DATE: range.to,
    version: APP_VERSION,
  });

  if (!result.ok) return result;
  return { ok: true, documents: mapDocuments(result.data, 'wared') };
}

/// POST Saderdocs — body { unitDeptCode: كود الوحدة, FROM_DATE, TO_DATE }.
export async function fetchSaderDocuments(user, range = defaultDateRange()) {
  const unitDeptCode = saderUnitCode(user);
  if (!unitDeptCode) {
    return { ok: false, message: 'بيانات المستخدم غير متوفرة لجلب الصادر' };
  }

  const result = await postDocumentList('Saderdocs', {
    unitDeptCode,
    FROM_DATE: range.from,
    TO_DATE: range.to,
  });

  if (!result.ok) return result;
  return { ok: true, documents: mapDocuments(result.data, 'sader') };
}

/// POST Allwareddocs — نفس body الوارد + version، فترة الأرشيف الافتراضية يومان.
export async function fetchWaredArchiveDocuments(
  user,
  range = archiveDateRange(),
) {
  const unitDeptCode = waredUnitCode(user);
  if (!unitDeptCode) {
    return { ok: false, message: 'بيانات المستخدم غير متوفرة لجلب أرشيف الوارد' };
  }

  const result = await postDocumentList('Allwareddocs', {
    unitDeptCode,
    FROM_DATE: range.from,
    TO_DATE: range.to,
    version: APP_VERSION,
  });

  if (!result.ok) return result;
  return { ok: true, documents: mapDocuments(result.data, 'wared') };
}

/// POST AllSaderDocs — نفس body الصادر بدون version.
export async function fetchSaderArchiveDocuments(
  user,
  range = archiveDateRange(),
) {
  const unitDeptCode = saderUnitCode(user);
  if (!unitDeptCode) {
    return { ok: false, message: 'بيانات المستخدم غير متوفرة لجلب أرشيف الصادر' };
  }

  const result = await postDocumentList('AllSaderDocs', {
    unitDeptCode,
    FROM_DATE: range.from,
    TO_DATE: range.to,
  });

  if (!result.ok) return result;
  return { ok: true, documents: mapDocuments(result.data, 'sader') };
}
