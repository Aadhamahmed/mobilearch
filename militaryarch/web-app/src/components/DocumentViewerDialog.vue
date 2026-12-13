<script setup>
import { computed, defineAsyncComponent, ref, watch } from 'vue';
import Button from 'primevue/button';
import Dialog from 'primevue/dialog';
import Message from 'primevue/message';
import ProgressSpinner from 'primevue/progressspinner';
import { insertWaredAfterEdit } from '@/api/insertWaredAfterEdit';
import { fetchDocumentFiles, releaseFiles } from '@/api/files';
import { formatDisplayDate } from '@/api/normalize';
import DistributionDialog from '@/components/DistributionDialog.vue';
import SaderArchiveNotesDialog from '@/components/SaderArchiveNotesDialog.vue';
import TasheratDialog from '@/components/TasheratDialog.vue';
import { useAuthStore } from '@/stores/auth';
import { useDefinitionsStore } from '@/stores/definitions';
import {
  buildOutboundDistributions,
  buildWaredAfterEditDoc,
  bytesToBase64,
} from '@/utils/waredAfterEdit';
import { createTextBox, viewerInkColor } from '@/utils/waredAnnotations';

// pdfjs و pdf-lib ثقيلان — نحمّلهما عند فتح مكاتبة فقط، لا مع أول تحميل للصفحة.
const PdfAnnotator = defineAsyncComponent(
  () => import('@/components/PdfAnnotator.vue'),
);

const props = defineProps({
  document: { type: Object, default: null },
  inbox: { type: String, default: 'wared' },
  readOnly: { type: Boolean, default: false },
});
const emit = defineEmits(['close', 'sent']);

const auth = useAuthStore();
const definitions = useDefinitionsStore();
const isWared = computed(() => props.inbox === 'wared');
const isSader = computed(() => props.inbox === 'sader');
const canEdit = computed(() => !props.readOnly);
const managerLevel = computed(() => String(auth.user?.mgr_level ?? '1'));
const showNotes = ref(false);

const loading = ref(false);
const error = ref('');
const files = ref([]);
const activeIndex = ref(0);
const saving = ref(false);
const sending = ref(false);
const saveError = ref('');
const sendSuccess = ref('');
const tasheratNotes = ref('');
const followUp = ref(false);
const followUpDate = ref('');

// شبكة أمان: لو فشل عرض pdfjs لأي سبب، عارض المتصفح الأصلي يعرض الملف
// بأمانة (لكن بدون قلم). المستخدم يقدر يبدّل يدوياً.
const nativeViewer = ref(false);

const penMode = ref(false);
const penColor = ref('#e11d48');
const penThickness = ref(3);
const annotationCount = ref(0);
const annotator = ref(null);
const textBoxes = ref([]);
const distributionSelection = ref([]);
const showTasherat = ref(false);
const showDistribution = ref(false);

const COLORS = ['#e11d48', '#1d4ed8', '#15803d', '#000000'];
const THICKNESS = [
  { label: 'رقيق', value: 2 },
  { label: 'متوسط', value: 4 },
  { label: 'عريض', value: 7 },
];

const visible = computed(() => Boolean(props.document));
const activeFile = computed(() => files.value[activeIndex.value] ?? null);
const isPdf = computed(() => activeFile.value?.extension === 'pdf');
const isImage = computed(() =>
  ['png', 'jpg', 'jpeg'].includes(activeFile.value?.extension),
);

function reset() {
  releaseFiles(files.value);
  files.value = [];
  activeIndex.value = 0;
  error.value = '';
  saveError.value = '';
  sendSuccess.value = '';
  sending.value = false;
  tasheratNotes.value = '';
  followUp.value = false;
  followUpDate.value = '';
  showNotes.value = false;
  loading.value = false;
  penMode.value = false;
  annotationCount.value = 0;
  nativeViewer.value = false;
  textBoxes.value = [];
  distributionSelection.value = [];
  showTasherat.value = false;
  showDistribution.value = false;
  penColor.value = viewerInkColor(auth.user?.mgr_level);
}

async function load(doc) {
  reset();
  loading.value = true;
  if (isWared.value && canEdit.value) {
    definitions.load(auth.user);
  }

  const result = await fetchDocumentFiles(doc.id, auth.user);

  // المستخدم قد يكون أغلق الحوار أو فتح مكاتبة أخرى أثناء التحميل.
  if (props.document?.id !== doc.id) {
    if (result.ok) releaseFiles(result.files);
    return;
  }

  loading.value = false;
  if (result.ok) {
    files.value = result.files;
  } else {
    error.value = result.message;
  }
}

watch(
  () => props.document,
  (doc) => {
    if (doc) load(doc);
    else reset();
  },
);

// كل ملف له رسمه الخاص، فتبديل المرفق يصفّر أدوات الرسم.
watch(activeIndex, () => {
  penMode.value = false;
  annotationCount.value = 0;
  saveError.value = '';
  sendSuccess.value = '';
  textBoxes.value = [];
  distributionSelection.value = [];
  tasheratNotes.value = '';
  followUp.value = false;
  followUpDate.value = '';
});

const tasheratBox = computed(() =>
  textBoxes.value.find((box) => box.kind === 'tasherat') ?? null,
);
const distributionBox = computed(() =>
  textBoxes.value.find((box) => box.kind === 'distribution') ?? null,
);

function upsertBox(kind, text) {
  const trimmed = String(text ?? '').trim();
  if (!trimmed) {
    textBoxes.value = textBoxes.value.filter((box) => box.kind !== kind);
    return;
  }
  const existing = textBoxes.value.find((box) => box.kind === kind);
  if (existing) {
    textBoxes.value = textBoxes.value.map((box) =>
      box.kind === kind ? { ...box, text: trimmed } : box,
    );
    return;
  }
  textBoxes.value = [
    ...textBoxes.value,
    createTextBox({ kind, text: trimmed, pageIndex: 0 }),
  ];
}

function clearBox(kind) {
  textBoxes.value = textBoxes.value.filter((box) => box.kind !== kind);
  if (kind === 'distribution') distributionSelection.value = [];
  if (kind === 'tasherat') {
    tasheratNotes.value = '';
    followUp.value = false;
    followUpDate.value = '';
  }
}

function onTasheratSave({ text, followUp: nextFollowUp, followUpDate: nextDate }) {
  tasheratNotes.value = String(text ?? '').trim();
  followUp.value = Boolean(nextFollowUp);
  followUpDate.value = nextDate ?? '';
  upsertBox('tasherat', text);
}

function onDistributionSave({ text, selected }) {
  distributionSelection.value = selected ?? [];
  upsertBox('distribution', text);
}

function humanSize(bytes) {
  if (!bytes) return '';
  const kb = bytes / 1024;
  if (kb < 1024) return `${Math.round(kb)} KB`;
  return `${(kb / 1024).toFixed(1)} MB`;
}

function triggerDownload(blob, fileName) {
  const url = URL.createObjectURL(blob);
  const link = window.document.createElement('a');
  link.href = url;
  link.download = fileName;
  link.click();
  // الإبطاء يضمن بدء التنزيل قبل تحرير الرابط في بعض المتصفحات.
  setTimeout(() => URL.revokeObjectURL(url), 10000);
}

function annotatedName(fileName) {
  const dot = fileName.lastIndexOf('.');
  if (dot <= 0) return `${fileName}-معدلة`;
  return `${fileName.slice(0, dot)}-معدلة${fileName.slice(dot)}`;
}

async function download() {
  const file = activeFile.value;
  if (!file || busy.value) return;

  saveError.value = '';
  const strokes = isPdf.value ? annotator.value?.getStrokes() : null;
  const boxes = isPdf.value
    ? (annotator.value?.measureBoxes?.() ?? textBoxes.value)
    : [];
  const { burnAllIntoPdf, hasAnnotations } = await import(
    '@/utils/pdfAnnotations'
  );
  const { renderAnnotationPng } = await import('@/utils/renderAnnotationPng');

  if (!hasAnnotations(strokes, boxes)) {
    triggerDownload(new Blob([file.bytes], { type: file.mime }), file.fileName);
    return;
  }

  saving.value = true;
  try {
    const merged = await burnAllIntoPdf(
      file.bytes,
      strokes,
      boxes,
      (box) =>
        renderAnnotationPng(box, {
          managerLevel: managerLevel.value,
          fromManager: props.document?.fromManager,
          fromDeputy: props.document?.fromDeputy,
        }),
    );
    triggerDownload(
      new Blob([merged], { type: 'application/pdf' }),
      annotatedName(file.fileName),
    );
  } catch (err) {
    console.error('[viewer] burn failed', err);
    saveError.value = 'تعذّر دمج التعديلات في الملف';
  } finally {
    saving.value = false;
  }
}

function clearAllEdits() {
  annotator.value?.clearAll();
  textBoxes.value = [];
  distributionSelection.value = [];
  annotationCount.value = 0;
  tasheratNotes.value = '';
  followUp.value = false;
  followUpDate.value = '';
}

const busy = computed(() => saving.value || sending.value);

function pdfForSend() {
  if (activeFile.value?.extension === 'pdf') return activeFile.value;
  return files.value.find((file) => file.extension === 'pdf') ?? null;
}

async function burnIfNeeded(file) {
  const strokes = isPdf.value ? annotator.value?.getStrokes() : null;
  const boxes = isPdf.value
    ? (annotator.value?.measureBoxes?.() ?? textBoxes.value)
    : [];
  const { burnAllIntoPdf, hasAnnotations, hasStrokes } = await import(
    '@/utils/pdfAnnotations'
  );
  const { renderAnnotationPng } = await import('@/utils/renderAnnotationPng');

  if (!hasAnnotations(strokes, boxes)) {
    return { bytes: file.bytes, handwritten: false };
  }

  const merged = await burnAllIntoPdf(
    file.bytes,
    strokes,
    boxes,
    (box) =>
      renderAnnotationPng(box, {
        managerLevel: managerLevel.value,
        fromManager: props.document?.fromManager,
        fromDeputy: props.document?.fromDeputy,
      }),
  );
  return { bytes: merged, handwritten: hasStrokes(strokes) };
}

async function sendToServer() {
  if (busy.value || !isWared.value || !canEdit.value) return;

  saveError.value = '';
  sendSuccess.value = '';

  const distributions = buildOutboundDistributions({
    selected: distributionSelection.value,
    branches: definitions.branches,
    commanderNid: auth.user?.nid,
    commanderBranchCode: auth.user?.branch_code,
    unitCode: auth.user?.calc_tnz_unit_code || auth.user?.hia_unit_code,
    documentId: props.document?.id,
  });

  if (!distributions.length) {
    saveError.value = 'اختر توزيعاً واحداً على الأقل قبل الإرسال';
    return;
  }

  const file = pdfForSend();
  if (!file) {
    saveError.value = 'ملف PDF غير متوفر';
    return;
  }

  sending.value = true;
  try {
    const { bytes, handwritten } = await burnIfNeeded(file);
    const result = await insertWaredAfterEdit({
      nid: auth.user?.nid,
      fileBase64: bytesToBase64(bytes),
      boolhandwrite: handwritten ? '1' : '0',
      doc: buildWaredAfterEditDoc({
        document: props.document,
        user: auth.user,
        tasheratText: tasheratNotes.value || tasheratBox.value?.text || '',
        followUp: followUp.value,
        followUpDate: followUpDate.value,
        distributions,
      }),
    });

    if (!result.ok) {
      saveError.value = result.message;
      return;
    }

    sendSuccess.value = 'تم إرسال المكاتبة للسيرفر';
    emit('sent');
  } catch (err) {
    console.error('[viewer] send failed', err);
    saveError.value = 'تعذّر إرسال المكاتبة للسيرفر';
  } finally {
    sending.value = false;
  }
}
</script>

<template>
  <Dialog
    :visible="visible"
    modal
    maximizable
    :style="{ width: '95vw', maxWidth: '1200px' }"
    :content-style="{ height: '80vh', padding: '0' }"
    @update:visible="(value) => !value && emit('close')"
  >
    <template #header>
      <div class="min-w-0 pe-4">
        <p class="truncate font-bold">
          {{ props.document?.title || 'بدون موضوع' }}
        </p>
        <p class="mt-0.5 truncate text-xs font-normal text-muted-color">
          <span v-if="props.document?.number">رقم {{ props.document.number }}</span>
          <span v-if="props.document?.date">
            · {{ formatDisplayDate(props.document.date) }}
          </span>
          <span v-if="props.document?.party"> · {{ props.document.party }}</span>
        </p>
      </div>
    </template>

    <div class="flex h-full flex-col">
      <div
        v-if="files.length > 1"
        class="flex flex-wrap items-center gap-2 border-b border-surface-200 p-3 dark:border-surface-700"
      >
        <Button
          v-for="(file, index) in files"
          :key="file.url"
          :label="file.isMain ? 'المكاتبة' : `مرفق ${index}`"
          :severity="index === activeIndex ? 'primary' : 'secondary'"
          :outlined="index !== activeIndex"
          size="small"
          @click="activeIndex = index"
        />
      </div>

      <div
        v-if="isPdf && !loading && !error"
        class="flex flex-wrap items-center gap-2 border-b border-surface-200 bg-surface-50 px-3 py-2 dark:border-surface-800 dark:bg-surface-950"
      >
        <Button
          v-if="canEdit && !nativeViewer"
          :label="penMode ? 'إيقاف القلم' : 'القلم'"
          :icon="penMode ? 'pi pi-times' : 'pi pi-pencil'"
          :severity="penMode ? 'danger' : 'secondary'"
          :outlined="!penMode"
          size="small"
          @click="penMode = !penMode"
        />

        <Button
          :label="nativeViewer ? 'العارض مع القلم' : 'عارض المتصفح'"
          icon="pi pi-desktop"
          severity="secondary"
          text
          size="small"
          :title="
            nativeViewer
              ? 'العودة للعارض الذي يسمح بالكتابة'
              : 'لو ظهر النص العربي غير سليم، جرّب عارض المتصفح'
          "
          @click="
            nativeViewer = !nativeViewer;
            penMode = false;
          "
        />

        <template v-if="canEdit && penMode && !nativeViewer">
          <button
            v-for="color in COLORS"
            :key="color"
            type="button"
            class="size-6 rounded-full border-2"
            :class="
              penColor === color
                ? 'border-surface-900 dark:border-surface-0'
                : 'border-transparent'
            "
            :style="{ backgroundColor: color }"
            title="لون القلم"
            @click="penColor = color"
          />
          <Button
            v-for="option in THICKNESS"
            :key="option.value"
            :label="option.label"
            :severity="penThickness === option.value ? 'primary' : 'secondary'"
            :outlined="penThickness !== option.value"
            size="small"
            @click="penThickness = option.value"
          />
        </template>

        <template v-if="!nativeViewer && canEdit">
          <Button
            icon="pi pi-undo"
            severity="secondary"
            text
            rounded
            size="small"
            title="تراجع"
            :disabled="!annotationCount"
            @click="annotator?.undo()"
          />
          <Button
            icon="pi pi-trash"
            severity="secondary"
            text
            rounded
            size="small"
            title="مسح التعديلات"
            :disabled="!annotationCount"
            @click="clearAllEdits"
          />
        </template>

        <template v-if="canEdit && isWared && !nativeViewer">
          <Button
            label="التأشيرات"
            icon="pi pi-comment"
            size="small"
            :severity="tasheratBox ? 'success' : 'secondary'"
            :outlined="!tasheratBox"
            @click="showTasherat = true"
          />
          <Button
            v-if="tasheratBox"
            icon="pi pi-times"
            severity="danger"
            text
            rounded
            size="small"
            title="مسح التأشيرات"
            @click="clearBox('tasherat')"
          />
          <Button
            label="التوزيع"
            icon="pi pi-sitemap"
            size="small"
            :severity="distributionBox ? 'success' : 'secondary'"
            :outlined="!distributionBox"
            @click="showDistribution = true"
          />
          <Button
            v-if="distributionBox"
            icon="pi pi-times"
            severity="danger"
            text
            rounded
            size="small"
            title="مسح التوزيع"
            @click="clearBox('distribution')"
          />
        </template>

        <span class="grow" />

        <template v-if="!nativeViewer">
          <Button
            icon="pi pi-search-minus"
            severity="secondary"
            text
            rounded
            size="small"
            title="تصغير"
            @click="annotator?.zoomOut()"
          />
          <Button
            icon="pi pi-search-plus"
            severity="secondary"
            text
            rounded
            size="small"
            title="تكبير"
            @click="annotator?.zoomIn()"
          />
        </template>
      </div>

      <div class="min-h-0 flex-1">
        <div
          v-if="loading"
          class="flex h-full flex-col items-center justify-center gap-4"
        >
          <ProgressSpinner style="width: 48px; height: 48px" />
          <p class="text-sm text-muted-color">جارٍ تحميل الملف…</p>
        </div>

        <div v-else-if="error" class="p-6">
          <Message severity="error" :closable="false">{{ error }}</Message>
        </div>

        <iframe
          v-else-if="isPdf && nativeViewer"
          :src="activeFile.url"
          class="size-full border-0"
          :title="activeFile.fileName"
        />

        <PdfAnnotator
          v-else-if="isPdf"
          ref="annotator"
          :key="activeFile.url"
          :bytes="activeFile.bytes"
          :pen-mode="canEdit && penMode"
          :color="penColor"
          :thickness="penThickness"
          :boxes="textBoxes"
          :manager-level="managerLevel"
          :from-manager="props.document?.fromManager"
          :from-deputy="props.document?.fromDeputy"
          @update:boxes="(value) => (textBoxes = value)"
          @change="(count) => (annotationCount = count)"
        />

        <div v-else-if="isImage" class="h-full overflow-auto p-4">
          <img
            :src="activeFile.url"
            :alt="activeFile.fileName"
            class="mx-auto max-w-full"
          />
        </div>

        <div
          v-else-if="activeFile"
          class="flex h-full flex-col items-center justify-center gap-4 p-6 text-center"
        >
          <i class="pi pi-file text-5xl text-muted-color" />
          <p class="text-sm text-muted-color">
            صيغة {{ activeFile.extension }} غير قابلة للعرض في المتصفح
          </p>
          <Button label="تنزيل الملف" icon="pi pi-download" @click="download" />
        </div>
      </div>
    </div>

    <template #footer>
      <div class="flex w-full flex-wrap items-center gap-3">
        <span v-if="activeFile" class="text-xs text-muted-color">
          {{ activeFile.fileName }}
          <template v-if="activeFile.size"> · {{ humanSize(activeFile.size) }}</template>
        </span>
        <span v-if="saveError" class="text-xs text-red-600 dark:text-red-400">
          {{ saveError }}
        </span>
        <span
          v-else-if="sendSuccess"
          class="text-xs text-green-700 dark:text-green-400"
        >
          {{ sendSuccess }}
        </span>
        <span class="grow" />
        <Button
          v-if="activeFile"
          :label="canEdit && annotationCount ? 'تنزيل بالتعديلات' : 'تنزيل'"
          icon="pi pi-download"
          severity="secondary"
          outlined
          :loading="saving"
          :disabled="busy"
          @click="download"
        />
        <Button
          v-if="canEdit && isWared && activeFile"
          label="حفظ وإرسال"
          icon="pi pi-send"
          :loading="sending"
          :disabled="busy"
          @click="sendToServer"
        />
        <Button
          v-if="props.readOnly && isSader && props.document"
          label="ملاحظات"
          icon="pi pi-comments"
          severity="secondary"
          @click="showNotes = true"
        />
        <Button label="إغلاق" severity="secondary" text @click="emit('close')" />
      </div>
    </template>
  </Dialog>

  <TasheratDialog
    v-if="canEdit && isWared"
    v-model:visible="showTasherat"
    :current-text="tasheratBox?.text ?? ''"
    :current-follow-up="followUp"
    :current-follow-up-date="followUpDate"
    @save="onTasheratSave"
  />
  <SaderArchiveNotesDialog
    v-if="props.readOnly && isSader"
    v-model:visible="showNotes"
    :document-id="props.document?.id ?? ''"
  />
  <DistributionDialog
    v-if="canEdit && isWared"
    v-model:visible="showDistribution"
    :document="props.document"
    :selected="distributionSelection"
    @save="onDistributionSave"
  />
</template>
