<script setup>
import { computed, ref } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import Button from 'primevue/button';
import InputText from 'primevue/inputtext';
import Message from 'primevue/message';
import Password from 'primevue/password';
import { useAuthStore } from '@/stores/auth';
import { useThemeStore } from '@/stores/theme';

const auth = useAuthStore();
const theme = useThemeStore();
const router = useRouter();
const route = useRoute();

const username = ref('');
const password = ref('');
const validationError = ref('');

const errorText = computed(() => validationError.value || auth.error);

async function submit() {
  validationError.value = '';

  if (!username.value.trim() || !password.value) {
    validationError.value = 'يرجى إدخال اسم المستخدم وكلمة المرور';
    return;
  }

  const success = await auth.signIn(username.value, password.value);
  if (!success) return;

  const redirect =
    typeof route.query.redirect === 'string' ? route.query.redirect : '/';
  router.replace(redirect);
}
</script>

<template>
  <div
    class="flex min-h-screen items-center justify-center bg-primary-950 p-4"
  >
    <div
      class="relative w-full max-w-md overflow-hidden rounded-2xl bg-surface-0 shadow-2xl dark:bg-surface-900"
    >
      <div class="bg-primary-800 px-8 py-8 text-white">
        <Button
          class="absolute end-3 top-3 text-white"
          :icon="theme.isDark ? 'pi pi-sun' : 'pi pi-moon'"
          text
          rounded
          :title="theme.isDark ? 'الوضع النهاري' : 'الوضع الليلي'"
          @click="theme.toggle"
        />
        <div
          class="mb-4 flex size-12 items-center justify-center rounded-xl bg-white/15"
        >
          <i class="pi pi-shield text-2xl" />
        </div>
        <h1 class="m-0 text-2xl font-bold">أرشيف المكاتبات</h1>
        <p class="mt-1 mb-0 text-sm text-white/70">
          سجّل الدخول لعرض الوارد والصادر
        </p>
      </div>

      <form class="flex flex-col gap-5 px-8 py-7" @submit.prevent="submit">
        <div class="flex flex-col gap-2">
          <label class="text-sm font-semibold" for="username">اسم المستخدم</label>
          <InputText
            id="username"
            v-model="username"
            autocomplete="username"
            fluid
            :disabled="auth.loading"
          />
        </div>

        <div class="flex flex-col gap-2">
          <label class="text-sm font-semibold" for="password">كلمة المرور</label>
          <Password
            id="password"
            v-model="password"
            autocomplete="current-password"
            :disabled="auth.loading"
            :feedback="false"
            fluid
            toggle-mask
          />
        </div>

        <Message v-if="errorText" severity="error" :closable="false">
          {{ errorText }}
        </Message>

        <Button
          type="submit"
          label="دخول"
          icon="pi pi-sign-in"
          :loading="auth.loading"
          class="w-full"
        />
      </form>
    </div>
  </div>
</template>
