import {
  errorMessage,
  http,
  isGatewayStatus,
  notifyUnauthorized,
  UNREACHABLE_MESSAGE,
} from './http';
import { asObject, unwrapData } from './normalize';

function asList(value) {
  return Array.isArray(value) ? value : [];
}

function mapNote(raw) {
  const row = asObject(raw);
  return {
    text: String(row.NOTES ?? row.notes ?? row.message ?? '').trim(),
    date: String(row.NOTE_DATE ?? row.note_date ?? '').trim(),
    officer: String(row.OFF_NAME ?? row.off_name ?? '').trim(),
  };
}

function notesFrom(data) {
  const root = asObject(data);
  const inner = unwrapData(root);
  return asList(inner.NOTES ?? inner.notes ?? root.NOTES)
    .map(mapNote)
    .filter((note) => note.text);
}

/// POST getComments — body { DOC_ID, dep, message: '' }.
export async function fetchSaderArchiveNotes(docId, dep) {
  if (!docId || !dep) {
    return { ok: false, message: 'كود الفرع أو رقم المكاتبة غير متوفر' };
  }

  try {
    const response = await http.post(
      'getComments',
      { DOC_ID: docId, dep, message: '' },
      { validateStatus: (status) => status != null && status < 600 },
    );

    if (response.status === 401) {
      notifyUnauthorized();
      return { ok: false, message: 'غير مصرح — يرجى تسجيل الدخول مرة أخرى' };
    }
    if (isGatewayStatus(response.status)) {
      return { ok: false, message: UNREACHABLE_MESSAGE };
    }
    if (response.status !== 200) {
      return { ok: false, message: `خطأ من السيرفر (${response.status})` };
    }

    return { ok: true, notes: notesFrom(response.data) };
  } catch (error) {
    return { ok: false, message: errorMessage(error) };
  }
}

/// POST saveComments — body { DOC_ID, dep, message }.
export async function saveSaderArchiveNote(docId, dep, message) {
  const text = String(message ?? '').trim();
  if (!text) return { ok: false, message: 'اكتب الملاحظة أولاً' };
  if (!docId || !dep) {
    return { ok: false, message: 'كود الفرع أو رقم المكاتبة غير متوفر' };
  }

  try {
    const response = await http.post(
      'saveComments',
      { DOC_ID: docId, dep, message: text },
      { validateStatus: (status) => status != null && status < 600 },
    );

    if (response.status === 401) {
      notifyUnauthorized();
      return { ok: false, message: 'غير مصرح — يرجى تسجيل الدخول مرة أخرى' };
    }
    if (isGatewayStatus(response.status)) {
      return { ok: false, message: UNREACHABLE_MESSAGE };
    }

    const root = asObject(response.data);
    const status = root.statusCode ?? root.StatusCode;
    const ok =
      response.status === 200 &&
      (status == null ||
        status === 200 ||
        status === 200.0 ||
        String(status) === '200');
    if (!ok) {
      return {
        ok: false,
        message: String(root.message ?? '').trim() || 'فشل تسجيل الملاحظة',
      };
    }

    return { ok: true };
  } catch (error) {
    return { ok: false, message: errorMessage(error) };
  }
}
