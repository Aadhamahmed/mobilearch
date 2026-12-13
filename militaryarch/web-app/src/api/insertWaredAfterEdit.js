import { errorMessage, http, isGatewayStatus, UNREACHABLE_MESSAGE } from './http';
import {
  apiBodyFailureMessage,
  apiBodySucceeded,
  flattenDocForm,
} from '@/utils/waredAfterEdit';

/// ملف PDF محروق + base64 — أطول من مهلة القوائم.
const UPLOAD_TIMEOUT = 120000;

/// POST Insertwaredafteredit — form-urlencoded مثل تطبيق التابلت.
export async function insertWaredAfterEdit({
  nid,
  fileBase64,
  boolhandwrite = '0',
  doc,
}) {
  if (!nid) {
    return { ok: false, message: 'الرقم القومي للقائد غير متوفر' };
  }
  if (!fileBase64) {
    return { ok: false, message: 'ملف PDF غير متوفر' };
  }

  const fields = {
    ...flattenDocForm(doc),
    nid: String(nid),
    fileBase64,
    boolhandwrite: boolhandwrite === '1' || boolhandwrite === 1 ? '1' : '0',
  };

  try {
    const response = await http.post('Insertwaredafteredit', fields, {
      headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
      timeout: UPLOAD_TIMEOUT,
      validateStatus: (status) => status != null && status < 600,
    });

    if (isGatewayStatus(response.status)) {
      return { ok: false, message: UNREACHABLE_MESSAGE };
    }

    const httpOk = response.status >= 200 && response.status < 300;
    const bodyOk = apiBodySucceeded(response.data);
    if (!httpOk || !bodyOk) {
      return {
        ok: false,
        message:
          apiBodyFailureMessage(response.data) ||
          `خطأ من السيرفر (${response.status})`,
      };
    }

    return { ok: true };
  } catch (error) {
    return { ok: false, message: errorMessage(error) };
  }
}
