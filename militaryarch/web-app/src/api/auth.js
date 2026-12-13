import { errorMessage, http } from './http';
import { normalizeLoginResponse } from './normalize';

/// POST Login — body { U, P }، بدون هيدر Authorization.
export async function login(username, password) {
  try {
    const response = await http.post(
      'Login',
      { U: username, P: password },
      { skipAuth: true },
    );

    const normalized = normalizeLoginResponse(response.data, username);
    if (normalized.success !== true) {
      return { ok: false, message: normalized.message };
    }

    return { ok: true, token: normalized.token, user: normalized.user };
  } catch (error) {
    return { ok: false, message: errorMessage(error) };
  }
}
