<script setup>
import { computed, reactive, ref, watch } from 'vue';
import Button from 'primevue/button';
import Checkbox from 'primevue/checkbox';
import Dialog from 'primevue/dialog';
import InputText from 'primevue/inputtext';
import { useDefinitionsStore } from '@/stores/definitions';
import { formatTasheratText } from '@/utils/waredAnnotations';

const props = defineProps({
  visible: { type: Boolean, default: false },
  currentText: { type: String, default: '' },
  currentFollowUp: { type: Boolean, default: false },
  currentFollowUpDate: { type: String, default: '' },
});
const emit = defineEmits(['update:visible', 'save']);

const definitions = useDefinitionsStore();
const search = ref('');
const followUp = ref(false);
const followUpDate = ref('');
const extras = reactive({});
const selectedCodes = ref([]);

watch(
  () => props.visible,
  (open) => {
    if (!open) return;
    search.value = '';
    followUp.value = Boolean(props.currentFollowUp);
    followUpDate.value = props.currentFollowUpDate ?? '';
    const lines = String(props.currentText ?? '')
      .split('\n')
      .map((line) => line.trim())
      .filter(Boolean);
    selectedCodes.value = definitions.tasherat
      .filter((item) =>
        lines.some(
          (line) => line === item.name || line.startsWith(`${item.name} `),
        ),
      )
      .map((item) => item.code);
    for (const item of definitions.tasherat) {
      const match = lines.find(
        (line) => line === item.name || line.startsWith(`${item.name} `),
      );
      extras[item.code] = match && match.length > item.name.length
        ? match.slice(item.name.length).trim()
        : '';
    }
  },
);

const filtered = computed(() => {
  const query = search.value.trim();
  const list = definitions.tasherat;
  if (!query) return list;
  return list.filter((item) => item.name.includes(query));
});

const selectedCount = computed(() => selectedCodes.value.length);

function isSelected(code) {
  return selectedCodes.value.includes(code);
}

function toggle(item) {
  if (isSelected(item.code)) {
    selectedCodes.value = selectedCodes.value.filter((code) => code !== item.code);
  } else {
    selectedCodes.value = [...selectedCodes.value, item.code];
  }
}

function save() {
  if (followUp.value && !followUpDate.value) return;
  const selected = definitions.tasherat
    .filter((item) => isSelected(item.code))
    .map((item) => ({
      ...item,
      extra: extras[item.code] ?? '',
    }));
  emit('save', {
    text: formatTasheratText(selected),
    followUp: followUp.value,
    followUpDate: followUpDate.value,
  });
  emit('update:visible', false);
}
</script>

<template>
  <Dialog
    :visible="props.visible"
    modal
    :style="{ width: 'min(720px, 92vw)' }"
    :content-style="{ maxHeight: '70vh' }"
    @update:visible="emit('update:visible', $event)"
  >
    <template #header>
      <div class="flex w-full flex-wrap items-center gap-3">
        <span class="font-bold">عرض التأشيرات</span>
        <span class="text-xs text-muted-color">
          ({{ selectedCount }}/{{ definitions.tasherat.length }})
        </span>
        <label class="ms-auto flex items-center gap-2 text-sm">
          <Checkbox v-model="followUp" binary />
          متابعة
        </label>
        <input
          v-if="followUp"
          v-model="followUpDate"
          type="date"
          class="rounded border border-surface-300 px-2 py-1 text-sm dark:border-surface-600 dark:bg-surface-900"
        />
      </div>
    </template>

    <div class="flex flex-col gap-3">
      <InputText v-model="search" placeholder="ابحث في التأشيرات..." class="w-full" />
      <p v-if="!definitions.tasherat.length" class="text-sm text-muted-color">
        لا توجد تأشيرات محمّلة من السيرفر. أعد تسجيل الدخول على شبكة الوحدة.
      </p>
      <div class="flex max-h-[48vh] flex-col gap-2 overflow-auto">
        <div
          v-for="item in filtered"
          :key="item.code"
          class="cursor-pointer rounded-lg border p-3 text-right transition-colors"
          :class="
            isSelected(item.code)
              ? 'border-primary bg-primary/10'
              : 'border-surface-200 hover:bg-surface-100 dark:border-surface-700 dark:hover:bg-surface-800'
          "
          @click="toggle(item)"
        >
          <div class="flex items-start gap-3">
            <Checkbox
              :model-value="isSelected(item.code)"
              binary
              class="pointer-events-none"
              tabindex="-1"
            />
            <div class="min-w-0 flex-1">
              <p class="m-0 font-semibold">{{ item.name }}</p>
              <InputText
                v-if="isSelected(item.code)"
                v-model="extras[item.code]"
                class="mt-2 w-full"
                :placeholder="item.name"
                @click.stop
                @keydown.stop
                @keyup.stop
              />
            </div>
          </div>
        </div>
      </div>
    </div>

    <template #footer>
      <Button
        label="حفظ"
        icon="pi pi-check"
        class="w-full"
        :disabled="!selectedCount && !followUp"
        @click="save"
      />
    </template>
  </Dialog>
</template>
