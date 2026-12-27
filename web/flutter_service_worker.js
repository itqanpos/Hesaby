'use strict';

// ستَب بيلغي أي service worker قديم ويمسح الكاش.
//
// التطبيق مش بيسجّل service worker (البناء بـ`--pwa-strategy=none`)، لكن
// المتصفح اللي زار نسخة قديمة عنده SW مسجّل ومسيطر. لو الملف رجع 404،
// المتصفح بيفضل على القديم للأبد ويخدم الملفات القديمة من الكاش — شاشة
// تحميل واقفة مع إن السيرفر سليم. الملف ده بيتحدّث مكانه من أول زيارة.

self.addEventListener('install', () => {
  self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    (async () => {
      try {
        const keys = await caches.keys();
        await Promise.all(keys.map((key) => caches.delete(key)));
      } catch (e) {
        console.warn('Failed to delete caches:', e);
      }

      try {
        await self.registration.unregister();
      } catch (e) {
        console.warn('Failed to unregister the service worker:', e);
      }

      try {
        const clients = await self.clients.matchAll({ type: 'window' });
        clients.forEach((client) => {
          if (client.url && 'navigate' in client) {
            client.navigate(client.url);
          }
        });
      } catch (e) {
        console.warn('Failed to navigate some service worker clients:', e);
      }
    })()
  );
});
