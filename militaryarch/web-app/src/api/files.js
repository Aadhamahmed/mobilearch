import { errorMessage, http, isGatewayStatus, UNREACHABLE_MESSAGE } from './http';
import { normalizeNumericId } from './normalize';

/// ملفات PDF كبيرة — مهلة أطول مثل fileDownloadReceiveTimeout في الفلاتر.
const FILE_TIMEOUT = 90000;

const BASE64_KEYS = [
  'FileBytes',
  'fileBytes',
  'Base64Data',
  'base64Data',
  'file',
  'data',
  'content',
  'base64',
  'FILE',
];

const FILE_NAME_KEYS = ['FileName', 'fileName', 'FILE_NAME', 'name', 'Name'];

const EXTENSION_KEYS = [
  'Extension',
  'extension',
  'FileExtension',
  'fileExtension',
  'EXT',
];

function readKey(entry, keys) {
  if (!entry || typeof entry !== 'object') return null;
  for (const key of keys) {
    const value = entry[key];
    if (value === null || value === undefined) continue;
    const text = String(value).trim();
    if (text) return text;
  }
  return null;
}

/// منقول من _extractBase64Payload — يتعامل مع النص المقتبس و JSON المتداخل.
function extractBase64(raw) {
  if (raw === null || raw === undefined) return null;

  if (typeof raw === 'string') {
    let text = raw.trim();
    if (text.startsWith('[')) {
      try {
        return extractBase64(JSON.parse(text));
      } catch {
        return null;
      }
    }
    if (text.length > 1 && text.startsWith('"') && text.endsWith('"')) {
      text = text.slice(1, -1);
    }
    return text;
  }

  if (Array.isArray(raw)) {
    return raw.length ? extractBase64(raw[0]) : null;
  }

  if (typeof raw === 'object') {
    for (const key of BASE64_KEYS) {
      if (key in raw) return extractBase64(raw[key]);
    }
  }

  return null;
}

function decodeBase64(raw) {
  let text = String(raw ?? '').trim();
  if (!text) return null;

  // data:application/pdf;base64,XXXX
  const comma = text.indexOf(',');
  if (text.startsWith('data:') && comma !== -1) {
    text = text.slice(comma + 1);
  }

  // السيرفر قد يرسل base64url أو بدون padding.
  text = text.replace(/\s/g, '').replace(/-/g, '+').replace(/_/g, '/');
  const padding = text.length % 4;
  if (padding === 2) text += '==';
  else if (padding === 3) text += '=';
  else if (padding === 1) return null;

  try {
    const binary = atob(text);
    const bytes = new Uint8Array(binary.length);
    for (let i = 0; i < binary.length; i += 1) {
      bytes[i] = binary.charCodeAt(i);
    }
    return bytes;
  } catch {
    return null;
  }
}

function mimeFor(extension) {
  switch (extension) {
    case 'pdf':
      return 'application/pdf';
    case 'png':
      return 'image/png';
    case 'jpg':
    case 'jpeg':
      return 'image/jpeg';
    case 'tif':
    case 'tiff':
      return 'image/tiff';
    default:
      return 'application/octet-stream';
  }
}

function extensionOf(fileName) {
  const dot = fileName.lastIndexOf('.');
  if (dot <= 0 || dot === fileName.length - 1) return 'pdf';
  return fileName.slice(dot + 1).toLowerCase();
}

function buildFile(entry, index, docId) {
  const bytes = decodeBase64(extractBase64(entry));
  if (!bytes || !bytes.length) return null;

  let fileName = readKey(entry, FILE_NAME_KEYS);
  if (!fileName) {
    const ext = readKey(entry, EXTENSION_KEYS)?.replace('.', '').toLowerCase();
    const suffix = ext || 'pdf';
    fileName = index === 0 ? `${docId}.${suffix}` : `attachment_${index}.${suffix}`;
  }

  const extension = extensionOf(fileName);
  const mime = mimeFor(extension);
  const blob = new Blob([bytes], { type: mime });

  return {
    fileName,
    extension,
    mime,
    isMain: index === 0,
    size: bytes.length,
    // نحتفظ بالبايتات لأن pdf-lib يحتاجها لحرق الرسم عند التنزيل.
    bytes,
    url: URL.createObjectURL(blob),
  };
}

/// [0] = المكاتبة الرئيسية (base64 خام)، [1..] = مرفقات ({FileBytes, Extension}).
function normalizeGetFilesResponse(raw, docId) {
  let data = raw;
  if (typeof data === 'string' && data.trim().startsWith('[')) {
    try {
      data = JSON.parse(data);
    } catch {
      data = raw;
    }
  }

  if (Array.isArray(data)) {
    return data
      .map((entry, index) => buildFile(entry, index, docId))
      .filter(Boolean);
  }

  const single = buildFile(raw, 0, docId);
  return single ? [single] : [];
}

/// POST GETFILES/{docId}/{mgrLevel}
export async function fetchDocumentFiles(docId, user) {
  const id = String(docId ?? '').trim();
  if (!id) return { ok: false, message: 'رقم المكاتبة غير صالح' };

  let mgrLevel = normalizeNumericId(user?.mgr_level);
  if (mgrLevel !== '1' && mgrLevel !== '2') {
    mgrLevel = '1';
  }

  try {
    const response = await http.post(
      `GETFILES/${encodeURIComponent(id)}/${mgrLevel}`,
      undefined,
      { timeout: FILE_TIMEOUT, validateStatus: (status) => status < 600 },
    );

    if (isGatewayStatus(response.status)) {
      return { ok: false, message: UNREACHABLE_MESSAGE };
    }

    if (response.status !== 200) {
      return { ok: false, message: `خطأ من السيرفر (${response.status})` };
    }

    const files = normalizeGetFilesResponse(response.data, id);
    if (!files.length) {
      return { ok: false, message: 'ملف المكاتبة غير موجود' };
    }

    return { ok: true, files };
  } catch (error) {
    return { ok: false, message: errorMessage(error) };
  }
}

/// لازم بعد إغلاق العارض، وإلا الـ Blob يفضل محجوز في الذاكرة.
export function releaseFiles(files) {
  for (const file of files ?? []) {
    if (file?.url) URL.revokeObjectURL(file.url);
  }
}
