'use strict';

// service worker التطبيق (الإنتاج).
//
// الملف ده بيتولّد من القالب `tool/web_sw/service_worker_template.js` عن طريق
// `tool/build_web_service_worker.dart` في آخر خطوة من خطوات النشر: بيحط رقم
// النسخة وقائمة الملفات اللي بتتكاش، وبيحفظ الناتج في
// `build/web/firebase-messaging-sw.js` (و`build/web/flutter_service_worker.js`).
// لو لقيت الملف ده في `build/` متعدّلوش — عدّلوا القالب.
//
// اللي بيعمله:
//   • بيحطّ التطبيق كله (الـapp shell + الباندل + الأصول + canvaskit) في كاش
//     نسخة واحدة، فالتطبيق بيفتح والشبكة مقطوعة.
//   • النسخة الجديدة بتتحمّل في الخلفية وبتستنى، وبتتفعّل في الفتحة الجاية
//     (مفيش skipWaiting في install).
//   • مابيلمسش أي طلب خارج الموقع (Supabase وأي API) ولا أي طلب مش GET.
//
// البريفيو مابيشغّلش الملف ده: الوركفلو بينشر هناك ستَب بيلغي التسجيل.

const SW_VERSION = '__SW_VERSION__';
const SW_LABEL = '__SW_LABEL__';
const SW_CACHE_PREFIX = 'hesabi-shell-';
const SW_CACHE = SW_CACHE_PREFIX + SW_VERSION;
const SW_ENTRY = 'index.html';
const SW_PRECACHE = __SW_PRECACHE__;
const SW_PRECACHED = new Set(SW_PRECACHE);

// مسار النشر. على GitHub Pages التطبيق تحت مجلد، وكل مفاتيح الكاش نسبية
// لنطاق الـworker، فالملف ده بيشتغل زي ما هو في الحالتين.
const SW_SCOPE_PATH = new URL(self.registration.scope).pathname;

// البوش: نفس الملف اللي بيشتغل لوحده في البريفيو، هنا بيتحمّل جوه نفس
// الـworker. السبب إن المتصفح بيسمح بتسجيل واحد لكل نطاق، وFirebase بيسجّل
// `firebase-messaging-sw.js` على نطاق الموقع — فلو الـshell اتسجّل في ملف
// تاني كان الاتنين بيشيلوا بعض، وواحد منهم بس اللي بيفضل شغال.
try {
  importScripts('push-worker.js');
} catch (error) {
  // مفيش نت وقت التشغيل، أو الملف مش موجود: الـshell بيكمل من غيره
  // والإشعارات بترجع في التشغيل الجاي.
  console.warn('[sw] push worker was not loaded:', error);
}

function relativePath(pathname) {
  if (pathname.indexOf(SW_SCOPE_PATH) === 0) {
    return pathname.slice(SW_SCOPE_PATH.length);
  }
  return pathname.replace(/^\/+/, '');
}

self.addEventListener('install', (event) => {
  // مفيش skipWaiting هنا بقصد: النسخة الجديدة بتتحمّل كاملة في الخلفية
  // وبتستنى، وبتاخد مكان القديمة أول ما كل التبويبات تتقفل — يعني في
  // الفتحة الجاية، مش وسط شغل الكاشير.
  event.waitUntil(
    (async () => {
      const cache = await caches.open(SW_CACHE);
      await cache.addAll(SW_PRECACHE);
      console.info('[sw] precached', SW_PRECACHE.length, 'file(s)', SW_VERSION, SW_LABEL);
    })(),
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    (async () => {
      const keys = await caches.keys();
      await Promise.all(
        keys
          .filter((key) => key.indexOf(SW_CACHE_PREFIX) === 0 && key !== SW_CACHE)
          .map((key) => caches.delete(key)),
      );
      await self.clients.claim();
    })(),
  );
});

// التطبيق يقدر يطلب التفعيل الفوري (زرار «حدّث دلوقتي») لو احتاج.
self.addEventListener('message', (event) => {
  if (event.data && event.data.type === 'SKIP_WAITING') {
    self.skipWaiting();
  }
});

self.addEventListener('fetch', (event) => {
  const request = event.request;
  if (request.method !== 'GET') return;

  let url;
  try {
    url = new URL(request.url);
  } catch (error) {
    return;
  }

  // Supabase وFirebase وأي خدمة تانية: شبكة بس، مفيش كاش ومفيش تدخّل.
  if (url.origin !== self.location.origin) return;

  const path = relativePath(url.pathname);

  if (request.mode === 'navigate') {
    event.respondWith(serveShell(request));
    return;
  }

  if (SW_PRECACHED.has(path)) {
    event.respondWith(serveFromCache(request, path));
  }
});

// أي تنقّل (بما فيه deep link زي /#/pos) بيتخدم من الـshell المكاش.
// الكاش الأول عن قصد: النسخة اللي في الكاش والنسخة اللي في الـSW واحدة،
// فمفيش خليط بين باندل جديد وأصول قديمة.
async function serveShell(request) {
  const cache = await caches.open(SW_CACHE);
  const cached = await cache.match(SW_ENTRY);
  if (cached) return cached;
  try {
    return await fetch(request);
  } catch (error) {
    return Response.error();
  }
}

async function serveFromCache(request, path) {
  const cache = await caches.open(SW_CACHE);
  const cached = await cache.match(path);
  if (cached) return cached;
  return fetch(request);
}
