<script setup>
import { ref, watch } from 'vue';
import Button from 'primevue/button';
import Dialog from 'primevue/dialog';
import InputText from 'primevue/inputtext';
import Message from 'primevue/message';
import ProgressSpinner from 'primevue/progressspinner';
import {
  fetchSaderArchiveNotes,
  saveSaderArchiveNote,
} from '@/api/saderComments';
import { useAuthStore } from '@/stores/auth';

const props = defineProps({
  visible: { type: Boolean, default: false },
  documentId: { type: String, default: '' },
});
const emit = defineEmits(['update:visible']);

const auth = useAuthStore();
const notes = ref([]);
const loading = ref(false);
const saving = ref(false);
const error = ref('');
const draft = ref('');

async function load() {
  loading.value = true;
  error.value = '';
  const result = await fetchSaderArchiveNotes(
    props.documentId,
    auth.user?.branch_code,
  );
  loading.value = false;
  if (!result.ok) {
    notes.value = [];
    error.value = result.message;
    return;
  }
  notes.value = result.notes;
}

async function save() {
  if (saving.value) return;
  saving.value = true;
  error.value = '';
  const result = await saveSaderArchiveNote(
    props.documentId,
    auth.user?.branch_code,
    draft.value,
  );
  saving.value = false;
  if (!result.ok) {
    error.value = result.message;
    return;
  }
  draft.value = '';
  await load();
}

watch(
  () => props.visible,
  (open) => {
    if (!open) return;
    draft.value = '';
    notes.value = [];
    error.value = '';
    load();
  },
);
</script>

<template>
  <Dialog
    :visible="props.visible"
    modal
    :style="{ width: 'min(560px, 92vw)' }"
    :content-style="{ maxHeight: '70vh' }"
    @update:visible="emit('update:visible', $event)"
  >
    <template #header>
      <span class="font-bold">ملاحظات أرشيف الصادر</span>
    </template>

    <div class="flex flex-col gap-3">
      <Message v-if="error" severity="error" :closable="false">{{ error }}</Message>

      <div
        v-if="loading"
        class="flex flex-col items-center justify-center gap-3 py-8"
      >
        <ProgressSpinner style="width: 40px; height: 40px" />
        <p class="text-sm text-muted-color">جارٍ تحميل الملاحظات…</p>
      </div>

      <div v-else class="flex max-h-[36vh] flex-col gap-2 overflow-auto">
        <p v-if="!notes.length" class="text-sm text-muted-color">
          لا توجد ملاحظات على هذه المكاتبة.
        </p>
        <div
          v-for="(note, index) in notes"
          :key="`${note.date}-${index}`"
          class="rounded-lg border border-surface-200 p-3 dark:border-surface-700"
        >
          <p class="m-0 whitespace-pre-wrap">{{ note.text }}</p>
          <p class="mt-2 text-xs text-muted-color">
            <span v-if="note.officer">{{ note.officer }}</span>
            <span v-if="note.date"> · {{ note.date }}</span>
          </p>
        </div>
      </div>

      <InputText
        v-model="draft"
        class="w-full"
        placeholder="أضف ملاحظة…"
        @keydown.enter.prevent="save"
      />
    </div>

    <template #footer>
      <Button
        label="حفظ الملاحظة"
        icon="pi pi-check"
        class="w-full"
        :loading="saving"
        :disabled="!draft.trim()"
        @click="save"
      />
    </template>
  </Dialog>
</template>
