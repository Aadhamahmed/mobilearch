import { computed, ref } from 'vue';
import { defineStore } from 'pinia';
import { fetchDefinitions } from '@/api/definitions';
import { STORAGE_KEYS } from '@/api/config';

function readStored() {
  const raw = localStorage.getItem(STORAGE_KEYS.definitions);
  if (!raw) return emptyDefinitions();
  try {
    const parsed = JSON.parse(raw);
    return {
      officers: Array.isArray(parsed.officers) ? parsed.officers : [],
      branches: Array.isArray(parsed.branches) ? parsed.branches : [],
      tasherat: Array.isArray(parsed.tasherat) ? parsed.tasherat : [],
    };
  } catch {
    return emptyDefinitions();
  }
}

function emptyDefinitions() {
  return { officers: [], branches: [], tasherat: [] };
}

export const useDefinitionsStore = defineStore('definitions', () => {
  const officers = ref(readStored().officers);
  const branches = ref(readStored().branches);
  const tasherat = ref(readStored().tasherat);
  const loading = ref(false);
  const error = ref('');

  const hasData = computed(
    () =>
      officers.value.length > 0 ||
      branches.value.length > 0 ||
      tasherat.value.length > 0,
  );

  const mainBranches = computed(() =>
    branches.value.filter((branch) => Number(branch.isMain) === 1),
  );

  function persist() {
    localStorage.setItem(
      STORAGE_KEYS.definitions,
      JSON.stringify({
        officers: officers.value,
        branches: branches.value,
        tasherat: tasherat.value,
      }),
    );
  }

  function setDefinitions(data) {
    officers.value = data.officers ?? [];
    branches.value = data.branches ?? [];
    tasherat.value = data.tasherat ?? [];
    persist();
  }

  async function load(user, { force = false } = {}) {
    if (!user) return false;
    if (hasData.value && !force) return true;

    loading.value = true;
    error.value = '';
    try {
      const result = await fetchDefinitions(user);
      if (!result.ok) {
        error.value = result.message;
        return hasData.value;
      }
      setDefinitions(result.definitions);
      return true;
    } finally {
      loading.value = false;
    }
  }

  function clear() {
    officers.value = [];
    branches.value = [];
    tasherat.value = [];
    error.value = '';
    localStorage.removeItem(STORAGE_KEYS.definitions);
  }

  return {
    officers,
    branches,
    tasherat,
    mainBranches,
    loading,
    error,
    hasData,
    load,
    setDefinitions,
    clear,
  };
});
