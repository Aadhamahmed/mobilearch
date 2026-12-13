<script setup>
import { computed, ref, watch } from 'vue';
import Button from 'primevue/button';
import Checkbox from 'primevue/checkbox';
import Dialog from 'primevue/dialog';
import InputText from 'primevue/inputtext';
import { useAuthStore } from '@/stores/auth';
import { useDefinitionsStore } from '@/stores/definitions';
import { composeDistributionText, isOnFlag } from '@/utils/waredAnnotations';

const props = defineProps({
  visible: { type: Boolean, default: false },
  document: { type: Object, default: null },
  selected: { type: Array, default: () => [] },
});
const emit = defineEmits(['update:visible', 'save']);

const auth = useAuthStore();
const definitions = useDefinitionsStore();
const search = ref('');
const tab = ref('branches');
const selectedMap = ref({});

const managerLevel = computed(() => String(auth.user?.mgr_level ?? '1'));

watch(
  () => props.visible,
  (open) => {
    if (!open) return;
    search.value = '';
    tab.value = 'branches';
    const next = {};
    for (const item of props.selected ?? []) {
      next[item.code] = {
        code: item.code,
        name: item.name,
        type: Number(item.type) === 1 ? 1 : 0,
        personNid: item.personNid || '',
        isFromManager: item.isFromManager,
        isFromDeputy: item.isFromDeputy,
      };
    }
    selectedMap.value = next;
  },
);

const branches = computed(() => {
  const level = managerLevel.value;
  return definitions.mainBranches.filter((branch) => {
    if (level === '1' && branch.code === '17744') return false;
    return true;
  });
});

const filteredBranches = computed(() => {
  const query = search.value.trim();
  const list = [...branches.value];
  list.sort((a, b) => {
    if (a.code === '17744' && b.code !== '17744') return 1;
    if (a.code !== '17744' && b.code === '17744') return -1;
    return a.name.localeCompare(b.name, 'ar');
  });
  if (!query) return list;
  return list.filter((branch) => branch.name.includes(query));
});

const filteredOfficers = computed(() => {
  const query = search.value.trim();
  const list = definitions.officers;
  if (!query) return list;
  return list.filter(
    (officer) =>
      officer.name.includes(query) ||
      officer.branchName.includes(query) ||
      officer.rankName.includes(query),
  );
});

function locked(branch) {
  return managerLevel.value === '2' && isOnFlag(branch.isFromManager);
}

function isSelected(code) {
  return Boolean(selectedMap.value[code]);
}

function toggleBranch(branch) {
  if (locked(branch)) return;
  const current = { ...selectedMap.value };
  if (current[branch.code]) {
    delete current[branch.code];
  } else {
    current[branch.code] = {
      code: branch.code,
      name: branch.name,
      type: 0,
      personNid: '',
      isFromManager: false,
      isFromDeputy: false,
    };
  }
  selectedMap.value = current;
}

function setType(branch, type) {
  if (locked(branch) || !selectedMap.value[branch.code]) return;
  selectedMap.value = {
    ...selectedMap.value,
    [branch.code]: { ...selectedMap.value[branch.code], type },
  };
}

function officerSelected(officer) {
  return selectedMap.value[officer.branchCode]?.personNid === officer.nid;
}

function toggleOfficer(officer) {
  const current = { ...selectedMap.value };
  const existing = current[officer.branchCode];
  if (existing && existing.personNid === officer.nid) {
    delete current[officer.branchCode];
  } else {
    current[officer.branchCode] = {
      code: officer.branchCode,
      name: officer.branchName || officer.name,
      type: existing?.type ?? 0,
      personNid: officer.nid,
      isFromManager: false,
      isFromDeputy: false,
    };
  }
  selectedMap.value = current;
}

const hasSelection = computed(() => Object.keys(selectedMap.value).length > 0);

function save() {
  const selectedBranches = Object.values(selectedMap.value);
  emit('save', {
    text: composeDistributionText({
      selectedBranches,
      selectedOfficers: definitions.officers.filter((officer) =>
        selectedBranches.some((branch) => branch.code === officer.branchCode),
      ),
      managerLevel: managerLevel.value,
      fromManager: props.document?.fromManager,
      fromDeputy: props.document?.fromDeputy,
    }),
    selected: selectedBranches,
  });
  emit('update:visible', false);
}
</script>

<template>
  <Dialog
    :visible="props.visible"
    modal
    :style="{ width: 'min(820px, 94vw)' }"
    :content-style="{ maxHeight: '78vh' }"
    @update:visible="emit('update:visible', $event)"
  >
    <template #header>
      <span class="font-bold">التوزيعات</span>
    </template>

    <div class="flex flex-col gap-3">
      <InputText v-model="search" placeholder="ابحث..." class="w-full" />

      <div class="flex gap-2">
        <Button
          label="الأفرع"
          size="small"
          :severity="tab === 'branches' ? 'primary' : 'secondary'"
          :outlined="tab !== 'branches'"
          @click="tab = 'branches'"
        />
        <Button
          label="الضباط"
          size="small"
          :severity="tab === 'officers' ? 'primary' : 'secondary'"
          :outlined="tab !== 'officers'"
          @click="tab = 'officers'"
        />
      </div>

      <p v-if="!definitions.branches.length" class="text-sm text-muted-color">
        لا توجد أفرع محمّلة من السيرفر. أعد تسجيل الدخول على شبكة الوحدة.
      </p>

      <div v-if="tab === 'branches'" class="flex max-h-[50vh] flex-col gap-2 overflow-auto">
        <button
          v-for="branch in filteredBranches"
          :key="branch.code"
          type="button"
          class="flex w-full items-center gap-3 rounded-lg border p-3 text-right"
          :class="
            isSelected(branch.code)
              ? 'border-primary bg-primary/10'
              : 'border-surface-200 dark:border-surface-700'
          "
          :disabled="locked(branch)"
          @click="toggleBranch(branch)"
        >
          <Checkbox
            :model-value="isSelected(branch.code)"
            binary
            class="pointer-events-none"
            tabindex="-1"
          />
          <span class="min-w-0 flex-1 font-semibold">{{ branch.name }}</span>
          <span
            v-if="isSelected(branch.code) && branch.code !== '17744'"
            class="flex gap-1"
            @click.stop
          >
            <Button
              label="أساسي"
              size="small"
              :severity="selectedMap[branch.code]?.type === 1 ? 'primary' : 'secondary'"
              :outlined="selectedMap[branch.code]?.type !== 1"
              :disabled="locked(branch)"
              @click.stop="setType(branch, 1)"
            />
            <Button
              label="معلومية"
              size="small"
              :severity="selectedMap[branch.code]?.type === 0 ? 'primary' : 'secondary'"
              :outlined="selectedMap[branch.code]?.type !== 0"
              :disabled="locked(branch)"
              @click.stop="setType(branch, 0)"
            />
          </span>
        </button>
      </div>

      <div v-else class="flex max-h-[50vh] flex-col gap-2 overflow-auto">
        <button
          v-for="officer in filteredOfficers"
          :key="officer.nid"
          type="button"
          class="flex w-full items-start gap-3 rounded-lg border p-3 text-right"
          :class="
            officerSelected(officer)
              ? 'border-primary bg-primary/10'
              : 'border-surface-200 dark:border-surface-700'
          "
          @click="toggleOfficer(officer)"
        >
          <Checkbox
            :model-value="officerSelected(officer)"
            binary
            class="pointer-events-none"
            tabindex="-1"
          />
          <div class="min-w-0 flex-1">
            <p class="m-0 font-semibold">
              {{ officer.rankName }} {{ officer.name }}
            </p>
            <p class="m-0 text-xs text-muted-color">{{ officer.branchName }}</p>
          </div>
        </button>
      </div>
    </div>

    <template #footer>
      <Button
        label="حفظ"
        icon="pi pi-check"
        class="w-full"
        :disabled="!hasSelection"
        @click="save"
      />
    </template>
  </Dialog>
</template>
