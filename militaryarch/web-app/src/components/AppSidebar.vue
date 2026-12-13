<script setup>
import { useRoute } from 'vue-router';

const props = defineProps({
  collapsed: { type: Boolean, default: false },
});
const emit = defineEmits(['toggle', 'navigate']);

const route = useRoute();

const groups = [
  {
    label: 'الوارد',
    items: [
      { name: 'wared', label: 'الوارد حديثاً', icon: 'pi pi-inbox' },
      { name: 'wared-archive', label: 'أرشيف الوارد', icon: 'pi pi-database' },
    ],
  },
  {
    label: 'الصادر',
    items: [
      { name: 'sader', label: 'الصادر حديثاً', icon: 'pi pi-send' },
      { name: 'sader-archive', label: 'أرشيف الصادر', icon: 'pi pi-book' },
    ],
  },
];

function isCurrent(name) {
  return route.name === name;
}
</script>

<template>
  <aside
    class="flex h-full flex-col bg-primary-950 text-white transition-all duration-200"
    :class="props.collapsed ? 'w-[4.5rem]' : 'w-64'"
  >
    <div class="flex items-center gap-3 px-4 py-5">
      <span
        class="flex size-10 shrink-0 items-center justify-center rounded-xl bg-primary-600"
      >
        <i class="pi pi-shield text-lg" />
      </span>
      <div v-if="!props.collapsed" class="min-w-0">
        <p class="m-0 truncate text-sm font-bold">أرشيف المكاتبات</p>
        <p class="m-0 truncate text-[11px] text-white/55">نظام الأرشيف</p>
      </div>
    </div>

    <nav class="flex-1 overflow-y-auto px-2 pb-3">
      <ul class="flex flex-col gap-4">
        <li v-for="group in groups" :key="group.label">
          <p
            v-if="!props.collapsed"
            class="mb-1 px-3 text-[11px] font-semibold tracking-wide text-white/45"
          >
            {{ group.label }}
          </p>
          <ul class="flex flex-col gap-0.5">
            <li v-for="link in group.items" :key="link.name">
              <RouterLink
                v-slot="{ navigate }"
                :to="{ name: link.name }"
                custom
              >
                <button
                  type="button"
                  class="flex w-full items-center gap-3 rounded-lg px-3 py-2.5 text-start text-sm transition-colors"
                  :class="
                    isCurrent(link.name)
                      ? 'bg-white/15 font-semibold text-white'
                      : 'text-white/75 hover:bg-white/10 hover:text-white'
                  "
                  :title="link.label"
                  @click="
                    navigate();
                    emit('navigate', link.name);
                  "
                >
                  <i :class="link.icon" class="w-5 text-center text-base" />
                  <span v-if="!props.collapsed" class="truncate">
                    {{ link.label }}
                  </span>
                </button>
              </RouterLink>
            </li>
          </ul>
        </li>
      </ul>
    </nav>

    <div class="p-2">
      <button
        type="button"
        class="flex w-full items-center gap-3 rounded-lg px-3 py-2.5 text-start text-sm text-white/70 hover:bg-white/10 hover:text-white"
        :title="props.collapsed ? 'توسيع القائمة' : 'طيّ القائمة'"
        @click="emit('toggle')"
      >
        <i
          :class="
            props.collapsed
              ? 'pi pi-angle-double-left'
              : 'pi pi-angle-double-right'
          "
          class="w-5 text-center"
        />
        <span v-if="!props.collapsed">طيّ القائمة</span>
      </button>
    </div>
  </aside>
</template>
