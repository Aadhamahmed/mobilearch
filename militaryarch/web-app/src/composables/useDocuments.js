import { onMounted, ref } from 'vue';
import { DEFAULT_SYNC_DAYS, defaultDateRange } from '@/api/normalize';
import { useAuthStore } from '@/stores/auth';

/// حالة مشتركة بين صناديق الوارد والصادر والأرشيف.
export function useDocuments(fetcher, { defaultDays = DEFAULT_SYNC_DAYS } = {}) {
  const auth = useAuthStore();

  const documents = ref([]);
  const loading = ref(true);
  const error = ref('');
  const range = ref(defaultDateRange(defaultDays));
  const selected = ref(null);

  async function load(nextRange) {
    loading.value = true;
    error.value = '';
    if (nextRange?.from && nextRange?.to) {
      range.value = nextRange;
    }

    const result = await fetcher(auth.user, range.value);

    loading.value = false;
    if (result.ok) {
      documents.value = result.documents;
    } else {
      documents.value = [];
      error.value = result.message;
    }
  }

  onMounted(load);

  return {
    documents,
    loading,
    error,
    range,
    selected,
    load,
    open: (doc) => {
      selected.value = doc;
    },
    close: () => {
      selected.value = null;
    },
  };
}
