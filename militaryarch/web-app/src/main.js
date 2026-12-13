import { createApp } from 'vue';
import { createPinia } from 'pinia';
import PrimeVue from 'primevue/config';
import App from './App.vue';
import { router } from './router';
import { ArchivePreset } from './theme';
import './style.css';

const app = createApp(App);

app.use(createPinia());
app.use(router);
app.use(PrimeVue, {
  ripple: true,
  theme: {
    preset: ArchivePreset,
    options: {
      // طبقة primevue بعد theme و base وقبل باقي طبقات Tailwind 4.
      cssLayer: { name: 'primevue', order: 'theme, base, primevue' },
      darkModeSelector: '.dark',
    },
  },
});

app.mount('#app');
