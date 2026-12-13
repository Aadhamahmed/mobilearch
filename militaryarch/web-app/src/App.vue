<script setup>
import { onMounted } from 'vue';
import { useRouter } from 'vue-router';
import { setUnauthorizedHandler } from '@/api/http';
import { useAuthStore } from '@/stores/auth';
import { useDefinitionsStore } from '@/stores/definitions';
import { useThemeStore } from '@/stores/theme';

const auth = useAuthStore();
const definitions = useDefinitionsStore();
const router = useRouter();

// التهيئة هنا تضمن تطبيق السمة على كل الصفحات، وليس فقط داخل التخطيط.
useThemeStore();

onMounted(() => {
  setUnauthorizedHandler(() => {
    auth.signOut();
    router.replace({ name: 'login' });
  });
  if (auth.isAuthenticated) {
    definitions.load(auth.user);
  }
});
</script>

<template>
  <RouterView />
</template>
