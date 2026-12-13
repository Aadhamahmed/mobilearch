<script setup>
import { computed, ref } from 'vue';
import { parseAnnotationSpans } from '@/utils/waredAnnotations';

const props = defineProps({
  box: { type: Object, required: true },
  managerLevel: { type: String, default: '1' },
  fromManager: { type: [Boolean, String, Number], default: false },
  fromDeputy: { type: [Boolean, String, Number], default: false },
});

const emit = defineEmits(['move', 'update-text', 'commit']);

const editing = ref(false);
const draft = ref('');
const dragging = ref(false);

let startX = 0;
let startY = 0;
let originX = 0;
let originY = 0;
let moved = false;

const spans = computed(() =>
  parseAnnotationSpans(props.box.text, {
    managerLevel: props.managerLevel,
    fromManager: props.fromManager,
    fromDeputy: props.fromDeputy,
    isFromOriginalDoc: props.box.kind === 'distribution',
  }),
);

function onPointerDown(event) {
  if (event.target?.closest?.('[data-no-drag]')) return;
  event.preventDefault();
  event.stopPropagation();
  event.currentTarget.setPointerCapture?.(event.pointerId);
  startX = event.clientX;
  startY = event.clientY;
  originX = props.box.x;
  originY = props.box.y;
  moved = false;
  dragging.value = true;
}

function onPointerMove(event) {
  if (!dragging.value) return;
  const page = event.currentTarget.closest('[data-pdf-page]');
  if (!page) return;
  const rect = page.getBoundingClientRect();
  const dx = (event.clientX - startX) / rect.width;
  const dy = (event.clientY - startY) / rect.height;
  if (Math.abs(event.clientX - startX) > 8 || Math.abs(event.clientY - startY) > 8) {
    moved = true;
  }
  if (!moved) return;
  emit('move', {
    ...props.box,
    x: Math.min(0.92, Math.max(0.02, originX + dx)),
    y: Math.min(0.92, Math.max(0.02, originY + dy)),
  });
}

function onPointerUp() {
  if (!dragging.value) return;
  dragging.value = false;
  if (!moved && !editing.value) {
    draft.value = props.box.text;
    editing.value = true;
  }
}

function commit() {
  emit('update-text', draft.value);
  editing.value = false;
  emit('commit');
}
</script>

<template>
  <div
    class="absolute z-10 max-w-[70%] min-w-[7rem] cursor-move select-none rounded border bg-white/90 px-2 py-1.5 text-right shadow-sm"
    :class="
      dragging
        ? 'border-blue-400'
        : 'border-emerald-600/50'
    "
    :style="{
      left: `${props.box.x * 100}%`,
      top: `${props.box.y * 100}%`,
      fontSize: `${16 * (props.box.scale || 1)}px`,
      fontFamily: 'Arial, Tahoma, sans-serif',
    }"
    @pointerdown="onPointerDown"
    @pointermove="onPointerMove"
    @pointerup="onPointerUp"
    @pointercancel="onPointerUp"
  >
    <div v-if="editing" class="flex min-w-56 flex-col gap-1" data-no-drag>
      <div class="flex items-center justify-between text-muted-color">
        <i class="pi pi-bars text-sm" />
        <button type="button" class="text-emerald-700" title="تم" @click="commit">
          <i class="pi pi-check" />
        </button>
      </div>
      <textarea
        v-model="draft"
        rows="4"
        dir="rtl"
        class="w-full resize-y rounded border border-surface-300 bg-white p-1 text-sm font-bold outline-none dark:border-surface-600 dark:bg-surface-900"
        @pointerdown.stop
      />
    </div>
    <p v-else class="m-0 font-bold leading-snug" dir="rtl" style="font-family: Arial, Tahoma, sans-serif">
      <template v-for="(span, index) in spans" :key="index">
        <br v-if="span.text === '\n'" />
        <span
          v-else
          :style="{
            color: span.color,
            textDecoration: span.underline ? 'underline' : 'none',
            fontWeight: span.bold ? '700' : '600',
          }"
        >{{ span.text }}</span>
      </template>
    </p>
  </div>
</template>
