<script setup>
import { computed, ref, watch } from 'vue';
import Button from 'primevue/button';
import DatePicker from 'primevue/datepicker';
import Column from 'primevue/column';
import DataTable from 'primevue/datatable';
import IconField from 'primevue/iconfield';
import InputIcon from 'primevue/inputicon';
import InputText from 'primevue/inputtext';
import Message from 'primevue/message';
import Tag from 'primevue/tag';
import {
  formatDisplayDate,
  formatDisplayTime,
  formatPathDate,
  matchesAmanah,
  parsePathDate,
} from '@/api/normalize';

const props = defineProps({
  documents: { type: Array, default: () => [] },
  loading: { type: Boolean, default: false },
  error: { type: String, default: '' },
  range: { type: Object, default: null },
  showConfirmed: { type: Boolean, default: false },
  showAmanahFilter: { type: Boolean, default: false },
  partyLabel: { type: String, default: 'الجهة' },
});
const emit = defineEmits(['refresh', 'open', 'range-change']);

const search = ref('');
const amanahOnly = ref(false);
const picked = ref(null);
const syncingPicker = ref(false);

const today = new Date();
const minDate = new Date(today);
minDate.setDate(minDate.getDate() - 365);
const maxDate = new Date(today);
maxDate.setDate(maxDate.getDate() + 365);

watch(
  () => props.range,
  (next) => {
    const from = parsePathDate(next?.from);
    const to = parsePathDate(next?.to);
    syncingPicker.value = true;
    picked.value = from && to ? [from, to] : null;
    queueMicrotask(() => {
      syncingPicker.value = false;
    });
  },
  { immediate: true },
);

watch(picked, (dates) => {
  if (syncingPicker.value) return;
  if (!Array.isArray(dates) || !dates[0] || !dates[1]) return;
  let [from, to] = dates;
  if (from > to) [from, to] = [to, from];
  const next = { from: formatPathDate(from), to: formatPathDate(to) };
  if (next.from === props.range?.from && next.to === props.range?.to) return;
  emit('range-change', next);
});

const filtered = computed(() => {
  let rows = props.documents;
  if (props.showAmanahFilter && amanahOnly.value) {
    rows = rows.filter((doc) => matchesAmanah(doc.party));
  }
  const term = search.value.trim().toLowerCase();
  if (!term) return rows;
  return rows.filter((doc) =>
    [doc.number, doc.title, doc.summary, doc.party, doc.fileName, doc.date]
      .filter(Boolean)
      .some((field) => String(field).toLowerCase().includes(term)),
  );
});
</script>

<template>
  <div
    class="flex h-full min-h-0 flex-col overflow-hidden rounded-xl border border-surface-200 bg-surface-0 shadow-sm dark:border-surface-800 dark:bg-surface-900"
  >
    <div
      class="flex flex-wrap items-center gap-2 border-b border-surface-200 px-3 py-2.5 dark:border-surface-800"
    >
      <IconField class="min-w-52 flex-1">
        <InputIcon class="pi pi-search" />
        <InputText
          v-model="search"
          placeholder="بحث…"
          class="w-full"
        />
      </IconField>

      <DatePicker
        v-model="picked"
        selection-mode="range"
        date-format="dd/mm/yy"
        show-icon
        hide-on-range-selection
        :manual-input="false"
        :min-date="minDate"
        :max-date="maxDate"
        placeholder="الفترة"
        class="w-56"
      />

      <Button
        v-if="props.showAmanahFilter"
        :label="amanahOnly ? 'كل المكاتبات' : 'الأمانة'"
        icon="pi pi-filter"
        size="small"
        :severity="amanahOnly ? 'primary' : 'secondary'"
        :outlined="!amanahOnly"
        @click="amanahOnly = !amanahOnly"
      />

      <Button
        icon="pi pi-refresh"
        severity="secondary"
        text
        rounded
        :loading="props.loading"
        title="تحديث"
        @click="emit('refresh')"
      />
    </div>

    <Message
      v-if="props.error"
      severity="error"
      :closable="false"
      class="m-3"
    >
      {{ props.error }}
    </Message>

    <DataTable
      v-else
      :value="filtered"
      :loading="props.loading"
      data-key="id"
      paginator
      :rows="15"
      :rows-per-page-options="[15, 30, 50]"
      sort-field="timestamp"
      :sort-order="-1"
      removable-sort
      scrollable
      scroll-height="flex"
      selection-mode="single"
      class="min-h-0 flex-1 text-sm"
      current-page-report-template="{first}–{last} من {totalRecords}"
      paginator-template="FirstPageLink PrevPageLink CurrentPageReport NextPageLink LastPageLink RowsPerPageDropdown"
      @row-click="(event) => emit('open', event.data)"
    >
      <template #empty>
        <div class="flex flex-col items-center gap-3 py-16 text-muted-color">
          <i class="pi pi-inbox text-4xl opacity-50" />
          <p class="text-sm">
            {{ search ? 'لا نتائج مطابقة للبحث' : 'لا توجد مكاتبات في هذه الفترة' }}
          </p>
        </div>
      </template>

      <Column field="number" header="الرقم" sortable style="width: 8.5rem">
        <template #body="{ data }">
          <span class="font-semibold">{{ data.number || 'بدون' }}</span>
        </template>
      </Column>

      <Column field="timestamp" header="التاريخ" sortable style="width: 10rem">
        <template #body="{ data }">
          <div class="flex flex-col">
            <span>{{ formatDisplayDate(data.date) }}</span>
            <span v-if="data.time" class="text-xs text-muted-color">
              {{ formatDisplayTime(data.time) }}
            </span>
          </div>
        </template>
      </Column>

      <Column field="title" header="الموضوع" sortable>
        <template #body="{ data }">
          <span class="line-clamp-2">
            {{ data.title || data.summary || 'بدون موضوع' }}
          </span>
        </template>
      </Column>

      <Column field="party" :header="props.partyLabel" sortable>
        <template #body="{ data }">
          <span class="line-clamp-2 text-muted-color">{{ data.party || '—' }}</span>
        </template>
      </Column>

      <Column
        v-if="props.showConfirmed"
        field="confirmed"
        header="التصديق"
        sortable
        style="width: 8rem"
      >
        <template #body="{ data }">
          <Tag
            :value="data.confirmed ? 'مُصدَّق' : 'غير مُصدَّق'"
            :severity="data.confirmed ? 'success' : 'warn'"
          />
        </template>
      </Column>

      <Column header="" style="width: 3.5rem">
        <template #body="{ data }">
          <Button
            icon="pi pi-eye"
            severity="secondary"
            text
            rounded
            title="فتح المكاتبة"
            @click.stop="emit('open', data)"
          />
        </template>
      </Column>
    </DataTable>
  </div>
</template>

<style scoped>
:deep(.p-datatable-tbody > tr) {
  cursor: pointer;
}

:deep(.p-datatable) {
  display: flex;
  flex-direction: column;
  height: 100%;
}

:deep(.p-datatable-table-container) {
  flex: 1;
}
</style>
