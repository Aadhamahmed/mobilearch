/// نسبي افتراضياً ليمر عبر الـ proxy في التطوير — راجع vite.config.js.
export const API_BASE_URL = import.meta.env.VITE_API_BASE_URL || '/api/';

/// نفس قيمة AppVersion.display في تطبيق الفلاتر — تُرسل مع طلبات الوارد.
export const APP_VERSION = import.meta.env.VITE_APP_VERSION ?? '23.3';

export const REQUEST_TIMEOUT = 30000;

export const STORAGE_KEYS = {
  token: 'archive_token',
  user: 'archive_login_user',
  definitions: 'archive_definitions',
};
