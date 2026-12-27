'use strict';

// ستَب بيلغي أي service worker قديم ويمسح الكاش.
//
// التطبيق مش بيسجّل service worker (البناء بـ`--pwa-strategy=none`)، لكن
// المتصفح اللي زار نسخة قديمة عنده SW مسجّل ومسيطر. لو الملف رجع 404،
// المتصفح بيفضل على القديم للأبد ويخدم الملفات القديمة من الكاش — شاشة
// تحميل واقفة مع إن السيرفر سليم. الملف ده بيتحدّث مكانه من أول زيارة.
//
// الستَب بيلغي نفسه ويمسح الكاش **من غير** ما يعمل reload للصفحة: الـreload
// القسري كان بيخلّي أول تحميل ميّت لحد ما المستخدم يعمل reload بنفسه.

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

      // مفيش `client.navigate` هنا بقصد.
      //
      // كان فيه سطر بيعمل reload للصفحة المفتوحة بعد ما الستَب يلغي نفسه،
      // والنتيجة إن **أول تحميل** بعد أي نشر كان بيبقى ميّت: الصفحة بتفتح،
      // والمستخدم بيضغط، والصفحة بتتبدّل تحت إيده — فبيحس إن مفيش حاجة
      // بتستجيب لحد ما يعمل reload بنفسه (طارق، ٢٧ ديسمبر).
      //
      // مش محتاجينه: الكاش اتمسح فوق، والباندل اسمه فيه بصمة محتوى
      // (`main.<hash>.dart.js`)، فالطلب الجاي مش هيلاقي نسخة قديمة في الكاش
      // حتى لو الستَب القديم لسه مسيطر على الجلسة الحالية. أول تنقّل بعدها
      // بيبقى من غير ستَب خالص.
    })()
  );
});
