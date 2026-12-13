import axios from 'axios';
import { API_BASE_URL, REQUEST_TIMEOUT, STORAGE_KEYS } from './config';

export const http = axios.create({
  baseURL: API_BASE_URL,
  timeout: REQUEST_TIMEOUT,
  headers: { 'Content-Type': 'application/json' },
});

let unauthorizedHandler = null;

/// يُسجّله الـ store عشان يعمل خروج تلقائي عند 401.
export function setUnauthorizedHandler(handler) {
  unauthorizedHandler = handler;
}

/// للطلبات اللي بتقبل أي status بدون رفض، فمحتاجة تُبلّغ يدوياً.
export function notifyUnauthorized() {
  if (unauthorizedHandler) unauthorizedHandler();
}

http.interceptors.request.use((config) => {
  if (config.skipAuth) return config;
  const token = localStorage.getItem(STORAGE_KEYS.token) ?? '';
  if (token) config.headers.Authorization = `Bearer ${token}`;
  return config;
});

http.interceptors.response.use(
  (response) => response,
  (error) => {
    if (error?.response?.status === 401 && unauthorizedHandler) {
      unauthorizedHandler();
    }
    return Promise.reject(error);
  },
);

export const UNREACHABLE_MESSAGE =
  'تعذّر الوصول إلى السيرفر — تأكد من أنك على شبكة الوحدة';

/// الـ proxy يرد بهذه الأكواد عندما يفشل في الوصول للسيرفر الأصلي.
const GATEWAY_STATUSES = new Set([502, 503, 504]);

export function isGatewayStatus(status) {
  return GATEWAY_STATUSES.has(status);
}

/// نفس رسائل ErrorInterceptor في تطبيق الفلاتر.
export function errorMessage(error) {
  if (!error) return 'حدث خطأ غير متوقع';

  if (error.code === 'ECONNABORTED' || error.code === 'ETIMEDOUT') {
    return 'انتهت مهلة الاتصال بالسيرفر';
  }

  const status = error.response?.status;
  if (status) {
    if (isGatewayStatus(status)) return UNREACHABLE_MESSAGE;

    switch (status) {
      case 400:
        return error.response?.data?.message
          ? String(error.response.data.message)
          : 'طلب غير صالح';
      case 401:
        return 'غير مصرح — يرجى تسجيل الدخول مرة أخرى';
      case 403:
        return 'ليس لديك صلاحية للوصول';
      case 404:
        return 'البيانات غير موجودة';
      case 500:
        return 'خطأ في السيرفر، يرجى المحاولة لاحقاً';
      default:
        return `حدث خطأ (${status})`;
    }
  }

  if (error.code === 'ERR_NETWORK') {
    return UNREACHABLE_MESSAGE;
  }

  return error.message ? String(error.message) : 'حدث خطأ في الاتصال';
}
