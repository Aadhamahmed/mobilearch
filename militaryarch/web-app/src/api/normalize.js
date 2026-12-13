/**
 * منقول من RealApiMapper في تطبيق الفلاتر — نفس قواعد تحويل الأرقام
 * والتواريخ وتطبيع رد تسجيل الدخول.
 */

export const LOGIN_CREDENTIALS_ERROR = 'اسم المستخدم أو كلمة المرور غير صحيحة';

/// الافتراضي في التطبيق: آخر أسبوع حتى اليوم.
export const DEFAULT_SYNC_DAYS = 7;

/// أرشيف الوارد/الصادر في التابلت يبدأ بآخر يومين.
export const ARCHIVE_DEFAULT_DAYS = 2;

export const AMANAH_DEPARTMENT_NAME = 'الامانه العامه لوزارة الدفاع';

function isPlainObject(value) {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

export function asObject(value) {
  return isPlainObject(value) ? value : {};
}

/// الأرقام بترجع من السيرفر كـ double مثل 27005051201292.0 → "27005051201292".
export function normalizeNumericId(value) {
  if (value === null || value === undefined) return '';
  if (typeof value === 'number') {
    return Number.isFinite(value) ? String(value) : '';
  }
  const text = String(value).trim();
  if (/^\d+\.0+$/.test(text)) return text.replace(/\.0+$/, '');
  return text;
}

/// صيغة MM-DD-YYYY المستخدمة في طلبات Wareddocs / Saderdocs.
export function formatPathDate(date) {
  const month = String(date.getMonth() + 1).padStart(2, '0');
  const day = String(date.getDate()).padStart(2, '0');
  return `${month}-${day}-${date.getFullYear()}`;
}

export function startOfToday() {
  const now = new Date();
  return new Date(now.getFullYear(), now.getMonth(), now.getDate());
}

/// من (اليوم ناقص days) إلى اليوم، بصيغة MM-DD-YYYY.
export function defaultDateRange(days = DEFAULT_SYNC_DAYS) {
  const to = startOfToday();
  const from = new Date(to);
  from.setDate(from.getDate() - days);
  return { from: formatPathDate(from), to: formatPathDate(to) };
}

export function archiveDateRange() {
  return defaultDateRange(ARCHIVE_DEFAULT_DAYS);
}

/// عكس formatPathDate — MM-DD-YYYY → Date محلي.
export function parsePathDate(value) {
  const text = String(value ?? '').trim();
  const match = text.match(/^(\d{1,2})-(\d{1,2})-(\d{4})$/);
  if (!match) return null;
  const month = Number.parseInt(match[1], 10);
  const day = Number.parseInt(match[2], 10);
  const year = Number.parseInt(match[3], 10);
  const date = new Date(year, month - 1, day);
  return Number.isNaN(date.getTime()) ? null : date;
}

export function matchesAmanah(value) {
  return String(value ?? '').includes(AMANAH_DEPARTMENT_NAME);
}

/// الرد ممكن يكون { data: {...} } أو { Data: {...} } أو الجذر نفسه.
export function unwrapData(raw) {
  const root = asObject(raw);
  const inner = root.data ?? root.Data;
  return isPlainObject(inner) ? inner : root;
}

/// يقبل "2026/08/17" و "17/08/2026" و "2026-08-17".
export function parseFlexibleDate(value) {
  if (value === null || value === undefined) return null;
  const text = String(value).trim();
  if (!text) return null;

  const parts = text
    .split(/[/\-.]/)
    .map((part) => part.trim())
    .filter(Boolean);

  if (parts.length !== 3) {
    const parsed = Date.parse(text);
    return Number.isNaN(parsed) ? null : new Date(parsed);
  }

  const [a, b, c] = parts.map((part) => Number.parseInt(part, 10));
  if ([a, b, c].some((n) => Number.isNaN(n))) return null;

  // YYYY/MM/DD مقابل DD/MM/YYYY
  return a > 31 ? new Date(a, b - 1, c) : new Date(c, b - 1, a);
}

/// طابع زمني للترتيب — يرجع 0 لو التاريخ غير صالح.
export function toTimestamp(dateValue, timeValue) {
  const date = parseFlexibleDate(dateValue);
  if (!date) return 0;

  const time = String(timeValue ?? '').trim();
  const match = time.match(/^(\d{1,2}):(\d{1,2})(?::(\d{1,2}))?/);
  if (match) {
    date.setHours(
      Number.parseInt(match[1], 10),
      Number.parseInt(match[2], 10),
      match[3] ? Number.parseInt(match[3], 10) : 0,
      0,
    );
  }
  return date.getTime();
}

/// للعرض: YYYY/MM/DD.
export function formatDisplayDate(value) {
  const date = parseFlexibleDate(value);
  if (!date) return String(value ?? '').trim();
  const month = String(date.getMonth() + 1).padStart(2, '0');
  const day = String(date.getDate()).padStart(2, '0');
  return `${date.getFullYear()}/${month}/${day}`;
}

/// للعرض: HH:mm.
export function formatDisplayTime(value) {
  const text = String(value ?? '').trim();
  const match = text.match(/^(\d{1,2}):(\d{1,2})/);
  if (!match) return text;
  return `${match[1].padStart(2, '0')}:${match[2].padStart(2, '0')}`;
}

function isLoginFailurePayload(raw) {
  if (raw === null || raw === undefined) return false;
  if (typeof raw === 'number') return raw === 0;
  if (typeof raw === 'string') {
    const trimmed = raw.trim();
    return trimmed === '0' || trimmed === '0.0';
  }
  return false;
}

function isLoginFailureFlag(success) {
  if (success === false) return true;
  if (typeof success === 'number') return success === 0;
  if (typeof success === 'string') {
    const value = success.trim().toLowerCase();
    return value === '0' || value === 'false';
  }
  return false;
}

function loginFailure(message) {
  return { success: false, message: message || LOGIN_CREDENTIALS_ERROR };
}

function intField(raw, upper, lower) {
  const value = raw[upper] ?? raw[lower];
  if (typeof value === 'number') return Math.trunc(value);
  const parsed = Number.parseInt(String(value ?? ''), 10);
  return Number.isNaN(parsed) ? 0 : parsed;
}

function textField(raw, upper, lower) {
  const value = raw[upper] ?? raw[lower];
  return value === null || value === undefined ? '' : String(value);
}

function optionalNumericId(raw, upper, lower) {
  const value = raw[upper] ?? raw[lower];
  if (value === null || value === undefined) return null;
  const text = normalizeNumericId(value);
  return text ? text : null;
}

function mapServerUser(raw, username) {
  const hiaUnitCode = normalizeNumericId(raw.HIA_UNIT_CODE ?? raw.hia_unit_code);
  const calcUnitCode = normalizeNumericId(
    raw.CALC_TNZ_UNIT_CODE ?? raw.calc_tnz_unit_code,
  );
  const userName = textField(raw, 'USERNAME', 'username');

  return {
    nid: normalizeNumericId(raw.NID ?? raw.nid),
    display_name: textField(raw, 'DISPLAY_NAME', 'display_name'),
    username: userName || username,
    rank_id: normalizeNumericId(raw.RANK_ID ?? raw.rank_id),
    job_name: textField(raw, 'JOB_NAME', 'job_name'),
    role: intField(raw, 'ROLE', 'role'),
    unit_name: textField(raw, 'UNIT_NAME', 'unit_name'),
    last_login: textField(raw, 'LAST_LOGIN', 'last_login'),
    branch_code: optionalNumericId(raw, 'BRANCH_CODE', 'branch_code'),
    mgr_level: optionalNumericId(raw, 'MGR_LEVEL', 'mgr_level'),
    calc_tnz_unit_code: calcUnitCode || null,
    hia_unit_code: hiaUnitCode || calcUnitCode || null,
  };
}

function isInvalidLoginUser(user) {
  return !user.nid || user.nid === '0' || user.role === 0;
}

/**
 * يدعم شكل ArchiveMobile: { statusCode, message, data: { token, user: [...] } }
 * وكذلك { success, token, user: {...} }.
 */
export function normalizeLoginResponse(raw, username) {
  if (isLoginFailurePayload(raw)) return loginFailure();

  let data = asObject(raw);

  if (isPlainObject(data.data ?? data.Data)) {
    const statusCode = data.statusCode ?? data.StatusCode;
    const code =
      typeof statusCode === 'number'
        ? statusCode
        : Number.parseInt(String(statusCode ?? ''), 10);
    if (!Number.isNaN(code) && code !== 200) {
      return loginFailure(data.message ? String(data.message) : undefined);
    }
    data = { ...asObject(data.data ?? data.Data) };
  }

  if ('success' in data && isLoginFailureFlag(data.success)) {
    return loginFailure();
  }

  const userField = data.user ?? data.User;
  const rawUser = Array.isArray(userField) ? userField[0] : userField;
  if (!isPlainObject(rawUser)) return loginFailure();

  const user = mapServerUser(rawUser, username);
  if (isInvalidLoginUser(user)) return loginFailure();

  return {
    success: true,
    token: String(data.token ?? data.Token ?? ''),
    user,
  };
}

/// الوارد يستخدم branch_code، والصادر يستخدم كود الوحدة.
export function waredUnitCode(user) {
  return normalizeNumericId(user?.branch_code);
}

export function saderUnitCode(user) {
  return (
    normalizeNumericId(user?.calc_tnz_unit_code) ||
    normalizeNumericId(user?.hia_unit_code) ||
    normalizeNumericId(user?.branch_code)
  );
}
