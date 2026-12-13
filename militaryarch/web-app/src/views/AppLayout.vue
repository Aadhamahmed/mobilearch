<script setup>
import { ref } from 'vue';
import { useRouter } from 'vue-router';
import Button from 'primevue/button';
import AppSidebar from '@/components/AppSidebar.vue';
import { useAuthStore } from '@/stores/auth';
import { useThemeStore } from '@/stores/theme';

const auth = useAuthStore();
const theme = useThemeStore();
const router = useRouter();

const collapsed = ref(false);
const mobileOpen = ref(false);

function signOut() {
  auth.signOut();
  router.replace({ name: 'login' });
}
</script>

<template>
  <div class="flex h-screen overflow-hidden bg-surface-50 dark:bg-surface-950">
    <div class="hidden lg:block">
      <AppSidebar :collapsed="collapsed" @toggle="collapsed = !collapsed" />
    </div>

    <div v-if="mobileOpen" class="fixed inset-0 z-40 lg:hidden">
      <div class="absolute inset-0 bg-black/50" @click="mobileOpen = false" />
      <div class="absolute inset-y-0 end-0 shadow-2xl">
        <AppSidebar @navigate="mobileOpen = false" @toggle="mobileOpen = false" />
      </div>
    </div>

    <div class="flex min-w-0 flex-1 flex-col">
      <header
        class="flex items-center gap-3 border-b border-surface-200 bg-surface-0 px-4 py-2.5 dark:border-surface-800 dark:bg-surface-900"
      >
        <Button
          icon="pi pi-bars"
          severity="secondary"
          text
          rounded
          class="lg:hidden"
          aria-label="القائمة"
          @click="mobileOpen = true"
        />
        <div class="min-w-0 flex-1">
          <h1 class="m-0 truncate text-lg font-bold">
            {{ $route.meta.title ?? 'أرشيف المكاتبات' }}
          </h1>
        </div>
        <div class="hidden min-w-0 text-end sm:block">
          <p class="m-0 truncate text-sm font-semibold">{{ auth.displayName }}</p>
          <p v-if="auth.unitName" class="m-0 truncate text-xs text-muted-color">
            {{ auth.unitName }}
          </p>
        </div>
        <Button
          :icon="theme.isDark ? 'pi pi-sun' : 'pi pi-moon'"
          severity="secondary"
          text
          rounded
          :title="theme.isDark ? 'الوضع النهاري' : 'الوضع الليلي'"
          @click="theme.toggle"
        />
        <Button
          icon="pi pi-sign-out"
          severity="danger"
          text
          rounded
          title="خروج"
          @click="signOut"
        />
      </header>

      <main class="min-h-0 flex-1 overflow-hidden p-3 lg:p-4">
        <RouterView />
      </main>
    </div>
  </div>
</template>
