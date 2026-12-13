import { computed, ref, watch } from 'vue';
import { defineStore } from 'pinia';

const STORAGE_KEY = 'archive_theme';

function systemPrefersDark() {
  return (
    typeof window !== 'undefined' &&
    window.matchMedia?.('(prefers-color-scheme: dark)').matches === true
  );
}

function readStoredTheme() {
  const stored = localStorage.getItem(STORAGE_KEY);
  return stored === 'dark' || stored === 'light' ? stored : null;
}

/// الكلاس على <html> لأن PrimeVue مضبوط على darkModeSelector: '.dark'
/// وTailwind موحّد معه في style.css.
function applyTheme(theme) {
  document.documentElement.classList.toggle('dark', theme === 'dark');
}

export const useThemeStore = defineStore('theme', () => {
  const theme = ref(readStoredTheme() ?? (systemPrefersDark() ? 'dark' : 'light'));
  const isDark = computed(() => theme.value === 'dark');

  applyTheme(theme.value);

  watch(theme, (value) => {
    applyTheme(value);
    localStorage.setItem(STORAGE_KEY, value);
  });

  function toggle() {
    theme.value = isDark.value ? 'light' : 'dark';
  }

  return { theme, isDark, toggle };
});
