<script setup>
import {
  computed,
  nextTick,
  onBeforeUnmount,
  ref,
  shallowRef,
  watch,
} from 'vue';
import * as pdfjs from 'pdfjs-dist';
import workerSrc from 'pdfjs-dist/build/pdf.worker.min.mjs?url';
import TextAnnotationOverlay from '@/components/TextAnnotationOverlay.vue';

pdfjs.GlobalWorkerOptions.workerSrc = workerSrc;

/*
 * الملفات المساعدة تُخدَم محلياً (الشبكة مغلقة) عبر إضافة pdfjsAssets في
 * vite.config.js: cmaps لخطوط CID، standard_fonts لبدائل الخطوط القياسية،
 * و wasm لفك ضغط JBIG2/JPEG2000 في المكاتبات الممسوحة ضوئياً.
 */
const PDFJS_OPTIONS = {
  cMapUrl: '/pdfjs/cmaps/',
  cMapPacked: true,
  standardFontDataUrl: '/pdfjs/standard_fonts/',
  wasmUrl: '/pdfjs/wasm/',
  iccUrl: '/pdfjs/iccs/',

  /*
   * حاسم للمكاتبات العربية. الوضع الافتراضي يحوّل الخط المُضمَّن إلى OpenType
   * ويحمّله عبر المتصفح؛ ولو فشل هذا المسار يرجع pdfjs لخط النظام ويترجم
   * الأكواد بخريطة ToUnicode، فتظهر حروف مغلوطة (ة → قة، ع → ح).
   *
   * تعطيله يجعل pdfjs يرسم الحروف كأشكال هندسية من الخط المُضمَّن مباشرة،
   * فيتخطى تحميل الخطوط كلياً ويعرض ما في الملف فعلاً. أبطأ قليلاً، والنص
   * لا يصبح قابلاً للتحديد — وكلاهما لا يهم هنا لأن الغرض العرض والكتابة.
   */
  disableFontFace: true,
};

const props = defineProps({
  bytes: { type: Uint8Array, default: null },
  penMode: { type: Boolean, default: false },
  color: { type: String, default: '#e11d48' },
  thickness: { type: Number, default: 3 },
  boxes: { type: Array, default: () => [] },
  managerLevel: { type: String, default: '1' },
  fromManager: { type: [Boolean, String, Number], default: false },
  fromDeputy: { type: [Boolean, String, Number], default: false },
});
const emit = defineEmits(['change', 'pages', 'update:boxes']);

const loading = ref(false);
const error = ref('');
const scale = ref(1.2);
const pageCount = ref(0);

const pdfDoc = shallowRef(null);
const canvasEls = ref([]);
const overlayEls = ref([]);
const pagesRoot = ref(null);

/// المفتاح = فهرس الصفحة (0-based)، القيمة = مصفوفة مسحات.
/// النقاط معيارية (0..1) بالنسبة للصفحة المعروضة حتى لا يؤثر التكبير.
const strokes = new Map();
const strokeCount = ref(0);

let renderTasks = [];
let drawing = null;
// يمنع تداخل جولتي رسم عند الضغط السريع على التكبير.
let renderGeneration = 0;

function bumpStrokes() {
  strokeCount.value = [...strokes.values()].reduce(
    (total, list) => total + list.length,
    0,
  );
  emit('change', strokeCount.value + (props.boxes?.length ?? 0));
}

function boxesOnPage(pageIndex) {
  return (props.boxes ?? []).filter((box) => box.pageIndex === pageIndex);
}

function replaceBox(next) {
  emit(
    'update:boxes',
    (props.boxes ?? []).map((box) => (box.id === next.id ? next : box)),
  );
}

function measureBoxes() {
  return (props.boxes ?? []).map((box) => {
    const el = pagesRoot.value?.querySelector(`[data-box-id="${box.id}"]`);
    const page = el?.closest('[data-pdf-page]');
    if (!el || !page) return box;
    return {
      ...box,
      normWidth: el.offsetWidth / page.clientWidth,
      normHeight: el.offsetHeight / page.clientHeight,
      pixelWidth: el.offsetWidth,
      pixelHeight: el.offsetHeight,
    };
  });
}

function cancelRenders() {
  for (const task of renderTasks) {
    try {
      task.cancel();
    } catch {
      /* المهمة انتهت بالفعل */
    }
  }
  renderTasks = [];
}

async function renderAll() {
  const doc = pdfDoc.value;
  if (!doc) return;

  cancelRenders();
  renderGeneration += 1;
  const generation = renderGeneration;
  const ratio = window.devicePixelRatio || 1;

  for (let index = 0; index < doc.numPages; index += 1) {
    if (generation !== renderGeneration) return;
    const canvas = canvasEls.value[index];
    const overlay = overlayEls.value[index];
    if (!canvas || !overlay) continue;

    const page = await doc.getPage(index + 1);
    // الـ viewport يراعي دوران الصفحة، فأبعاده هي المقاس المعروض فعلاً.
    const viewport = page.getViewport({ scale: scale.value });

    for (const el of [canvas, overlay]) {
      el.width = Math.floor(viewport.width * ratio);
      el.height = Math.floor(viewport.height * ratio);
      el.style.width = `${Math.floor(viewport.width)}px`;
      el.style.height = `${Math.floor(viewport.height)}px`;
    }

    const context = canvas.getContext('2d');
    context.setTransform(ratio, 0, 0, ratio, 0, 0);

    const task = page.render({ canvasContext: context, viewport });
    renderTasks.push(task);
    try {
      await task.promise;
    } catch (err) {
      if (err?.name !== 'RenderingCancelledException') throw err;
    }

    redrawOverlay(index);
  }
}

function redrawOverlay(index) {
  const overlay = overlayEls.value[index];
  if (!overlay) return;

  const ratio = window.devicePixelRatio || 1;
  const context = overlay.getContext('2d');
  context.setTransform(1, 0, 0, 1, 0, 0);
  context.clearRect(0, 0, overlay.width, overlay.height);
  context.setTransform(ratio, 0, 0, ratio, 0, 0);

  const width = overlay.width / ratio;
  const height = overlay.height / ratio;

  for (const stroke of strokes.get(index) ?? []) {
    if (stroke.points.length < 2) continue;
    context.beginPath();
    context.strokeStyle = stroke.color;
    // السماكة مخزَّنة معيارية بعرض الصفحة — نفس ما يستخدمه حرق الـ PDF.
    context.lineWidth = Math.max(1, stroke.width * width);
    context.lineCap = 'round';
    context.lineJoin = 'round';
    context.moveTo(stroke.points[0].x * width, stroke.points[0].y * height);
    for (let i = 1; i < stroke.points.length; i += 1) {
      context.lineTo(stroke.points[i].x * width, stroke.points[i].y * height);
    }
    context.stroke();
  }
}

function normalizedPoint(event, overlay) {
  const rect = overlay.getBoundingClientRect();
  return {
    x: Math.min(1, Math.max(0, (event.clientX - rect.left) / rect.width)),
    y: Math.min(1, Math.max(0, (event.clientY - rect.top) / rect.height)),
  };
}

function onPointerDown(event, index) {
  if (!props.penMode) return;
  const overlay = overlayEls.value[index];
  if (!overlay) return;

  event.preventDefault();
  overlay.setPointerCapture?.(event.pointerId);

  const stroke = {
    color: props.color,
    // نحوّل السماكة من بكسل إلى نسبة من عرض الصفحة المعروضة.
    width: props.thickness / (overlay.width / (window.devicePixelRatio || 1)),
    points: [normalizedPoint(event, overlay)],
  };

  if (!strokes.has(index)) strokes.set(index, []);
  strokes.get(index).push(stroke);
  drawing = { index, stroke };
}

function onPointerMove(event, index) {
  if (!drawing || drawing.index !== index) return;
  const overlay = overlayEls.value[index];
  if (!overlay) return;

  event.preventDefault();
  drawing.stroke.points.push(normalizedPoint(event, overlay));
  redrawOverlay(index);
}

function onPointerUp(index) {
  if (!drawing || drawing.index !== index) return;

  // نقطة واحدة لا تُرسم خطاً — نحذفها لتبقى البيانات نظيفة.
  if (drawing.stroke.points.length < 2) {
    const list = strokes.get(index) ?? [];
    const position = list.indexOf(drawing.stroke);
    if (position !== -1) list.splice(position, 1);
  }

  drawing = null;
  redrawOverlay(index);
  bumpStrokes();
}

function undo() {
  // نتراجع عن آخر مسحة مرسومة عبر كل الصفحات.
  let lastIndex = -1;
  let lastList = null;
  for (const [index, list] of strokes.entries()) {
    if (list.length) {
      lastIndex = index;
      lastList = list;
    }
  }
  if (!lastList) return;
  lastList.pop();
  redrawOverlay(lastIndex);
  bumpStrokes();
}

function clearAll() {
  const indices = [...strokes.keys()];
  strokes.clear();
  for (const index of indices) redrawOverlay(index);
  bumpStrokes();
}

/*
 * تشخيص: النص المُستخرَج يفرّق بين سببين يعطيان نفس الشكل المكسور.
 * لو ظهر النص سليماً هنا فالمشكلة في تحميل الخط، ولو ظهر مكسوراً مثل الرسم
 * فالمشكلة في ترميز الملف نفسه (ToUnicode). يُطبع مرة واحدة لكل ملف.
 */
async function logFontDiagnostics(doc) {
  try {
    const page = await doc.getPage(1);
    const content = await page.getTextContent();
    const text = content.items
      .map((item) => item.str ?? '')
      .join(' ')
      .replace(/\s+/g, ' ')
      .trim();

    console.info(
      `[PdfAnnotator] صفحات=${doc.numPages} — النص المستخرج من الصفحة الأولى:\n` +
        text.slice(0, 300),
    );
  } catch (err) {
    console.info('[PdfAnnotator] تعذّر استخراج النص للتشخيص', err);
  }
}

async function load(bytes) {
  cancelRenders();
  strokes.clear();
  bumpStrokes();
  error.value = '';
  loading.value = true;
  pageCount.value = 0;

  try {
    const doc = await pdfjs.getDocument({
      // pdfjs يستهلك المصفوفة المُمرَّرة، فنبعت نسخة للحفاظ على الأصل للحرق.
      data: bytes.slice(),
      ...PDFJS_OPTIONS,
    }).promise;
    pdfDoc.value = doc;
    pageCount.value = doc.numPages;
    emit('pages', doc.numPages);
    logFontDiagnostics(doc);
    loading.value = false;
    // ننتظر إنشاء عناصر الـ canvas بعد تحديث pageCount.
    await nextTick();
    await renderAll();
  } catch (err) {
    loading.value = false;
    error.value = 'تعذّر عرض الملف — قد يكون تالفاً أو غير مدعوم';
    console.error('[PdfAnnotator]', err);
  }
}

watch(
  () => props.bytes,
  (bytes) => {
    if (bytes?.length) load(bytes);
  },
  { immediate: true },
);

watch(scale, () => renderAll());

watch(
  () => props.boxes,
  () => bumpStrokes(),
  { deep: true },
);

onBeforeUnmount(() => {
  cancelRenders();
  pdfDoc.value?.destroy?.();
});

const canUndo = computed(() => strokeCount.value > 0);

function zoomIn() {
  scale.value = Math.min(3, Number((scale.value + 0.2).toFixed(2)));
}
function zoomOut() {
  scale.value = Math.max(0.5, Number((scale.value - 0.2).toFixed(2)));
}

defineExpose({
  getStrokes: () => strokes,
  getBoxes: () => props.boxes ?? [],
  measureBoxes,
  strokeCount: () => strokeCount.value,
  undo,
  clearAll,
  canUndo,
  zoomIn,
  zoomOut,
});
</script>

<template>
  <div class="flex h-full flex-col">
    <div
      v-if="error"
      class="p-6 text-center text-sm text-red-600 dark:text-red-400"
    >
      {{ error }}
    </div>

    <div v-else-if="loading" class="p-10 text-center text-sm text-muted-color">
      جارٍ تحليل الملف…
    </div>

    <div
      v-else
      class="flex-1 overflow-auto bg-surface-200 p-4 dark:bg-surface-950"
    >
      <div ref="pagesRoot" class="mx-auto flex w-fit flex-col items-center gap-6">
        <div
          v-for="index in pageCount"
          :key="index"
          class="relative shadow-lg"
          data-pdf-page
        >
          <canvas
            :ref="(el) => (canvasEls[index - 1] = el)"
            class="block bg-white"
          />
          <canvas
            :ref="(el) => (overlayEls[index - 1] = el)"
            class="absolute inset-0 block"
            :class="props.penMode ? 'cursor-crosshair touch-none' : 'pointer-events-none'"
            @pointerdown="onPointerDown($event, index - 1)"
            @pointermove="onPointerMove($event, index - 1)"
            @pointerup="onPointerUp(index - 1)"
            @pointercancel="onPointerUp(index - 1)"
            @pointerleave="onPointerUp(index - 1)"
          />
          <TextAnnotationOverlay
            v-for="box in boxesOnPage(index - 1)"
            :key="box.id"
            :data-box-id="box.id"
            :box="box"
            :manager-level="props.managerLevel"
            :from-manager="props.fromManager"
            :from-deputy="props.fromDeputy"
            @move="replaceBox"
            @update-text="(text) => replaceBox({ ...box, text })"
          />
          <span
            class="absolute -bottom-5 inset-s-0 text-xs text-muted-color"
          >
            صفحة {{ index }} من {{ pageCount }}
          </span>
        </div>
      </div>
    </div>
  </div>
</template>
