import { createRouter, createWebHistory } from 'vue-router';
import { STORAGE_KEYS } from '@/api/config';
import AppLayout from '@/views/AppLayout.vue';
import LoginView from '@/views/LoginView.vue';
import SaderArchiveView from '@/views/SaderArchiveView.vue';
import SaderView from '@/views/SaderView.vue';
import WaredArchiveView from '@/views/WaredArchiveView.vue';
import WaredView from '@/views/WaredView.vue';

const routes = [
  {
    path: '/login',
    name: 'login',
    component: LoginView,
    meta: { guestOnly: true },
  },
  {
    path: '/',
    component: AppLayout,
    meta: { requiresAuth: true },
    children: [
      { path: '', redirect: { name: 'wared' } },
      {
        path: 'wared',
        name: 'wared',
        component: WaredView,
        meta: { title: 'الوارد حديثاً' },
      },
      {
        path: 'wared/archive',
        name: 'wared-archive',
        component: WaredArchiveView,
        meta: { title: 'أرشيف الوارد' },
      },
      {
        path: 'sader',
        name: 'sader',
        component: SaderView,
        meta: { title: 'الصادر حديثاً' },
      },
      {
        path: 'sader/archive',
        name: 'sader-archive',
        component: SaderArchiveView,
        meta: { title: 'أرشيف الصادر' },
      },
    ],
  },
  { path: '/:pathMatch(.*)*', redirect: '/' },
];

export const router = createRouter({
  history: createWebHistory(),
  routes,
});

/// نقرأ التوكن من الـ storage مباشرة عشان الحراسة تشتغل قبل تهيئة الـ store.
function hasSession() {
  return Boolean(localStorage.getItem(STORAGE_KEYS.token));
}

router.beforeEach((to) => {
  if (to.matched.some((record) => record.meta.requiresAuth) && !hasSession()) {
    return { name: 'login', query: { redirect: to.fullPath } };
  }
  if (to.meta.guestOnly && hasSession()) {
    return { name: 'wared' };
  }
  return true;
});
