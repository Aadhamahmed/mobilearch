import { computed, ref } from 'vue';
import { defineStore } from 'pinia';
import { login as loginRequest } from '@/api/auth';
import { STORAGE_KEYS } from '@/api/config';
import { useDefinitionsStore } from '@/stores/definitions';

function readStoredUser() {
  const raw = localStorage.getItem(STORAGE_KEYS.user);
  if (!raw) return null;
  try {
    const parsed = JSON.parse(raw);
    return parsed && typeof parsed === 'object' ? parsed : null;
  } catch {
    return null;
  }
}

export const useAuthStore = defineStore('auth', () => {
  const token = ref(localStorage.getItem(STORAGE_KEYS.token) ?? '');
  const user = ref(readStoredUser());
  const loading = ref(false);
  const error = ref('');

  const isAuthenticated = computed(() => Boolean(token.value && user.value));
  const displayName = computed(
    () => user.value?.display_name || user.value?.username || '',
  );
  const unitName = computed(() => user.value?.unit_name || '');

  function persist() {
    localStorage.setItem(STORAGE_KEYS.token, token.value);
    localStorage.setItem(STORAGE_KEYS.user, JSON.stringify(user.value ?? null));
  }

  async function signIn(username, password) {
    loading.value = true;
    error.value = '';
    try {
      const result = await loginRequest(username.trim(), password);
      if (!result.ok) {
        error.value = result.message;
        return false;
      }

      token.value = result.token;
      user.value = result.user;
      persist();
      useDefinitionsStore().load(result.user, { force: true });
      return true;
    } finally {
      loading.value = false;
    }
  }

  function signOut() {
    token.value = '';
    user.value = null;
    error.value = '';
    localStorage.removeItem(STORAGE_KEYS.token);
    localStorage.removeItem(STORAGE_KEYS.user);
    useDefinitionsStore().clear();
  }

  return {
    token,
    user,
    loading,
    error,
    isAuthenticated,
    displayName,
    unitName,
    signIn,
    signOut,
  };
});
