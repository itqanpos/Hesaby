// web/push-worker.js
//
// Background handler for web push (Firebase Messaging, compat SDK).
//
// ملف مستقل لأن في مكانين بيحمّلوه: في البريفيو عن طريق
// `firebase-messaging-sw.js`، وفي الإنتاج جوه service worker الـshell اللي
// بيتولّد من `tool/web_sw/service_worker_template.js`. النسخة واحدة، فمفيش احتمال إن
// الاتنين يختلفوا.
//
// The values below are the public web app configuration, the same ones in
// lib/core/push/push_config.dart. They are not credentials.

importScripts('https://www.gstatic.com/firebasejs/10.12.2/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.12.2/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyAC8oWtV_03-A0pV6uWsYy3dn3s72jWNwE',
  appId: '1:527614074210:web:02f6ad63a37917a302a03b',
  messagingSenderId: '527614074210',
  projectId: 'fooddist-web',
  authDomain: 'fooddist-web.firebaseapp.com',
  storageBucket: 'fooddist-web.firebasestorage.app',
});

// The app icon badge, set from here so it also changes while the app is closed.
// iOS 16.4+ exposes the Badging API to workers, which is exactly the web-push
// case (https://webkit.org/blog/14112/badging-for-home-screen-web-apps/), and
// this listener is registered before `firebase.messaging()` below, so it runs
// ahead of the SDK's own push handler.
//
// The count comes from the server (`data.badge` = the recipient's unread
// count). Never incremented here: a number the worker cannot read would drift
// away from what the app shows.
self.addEventListener('push', (event) => {
  if (!('setAppBadge' in self.navigator)) return;
  let count;
  try {
    const payload = event.data ? event.data.json() : null;
    count = payload && payload.data ? payload.data.badge : undefined;
  } catch (error) {
    return;
  }
  if (count === undefined || count === null || count === '') return;
  const value = Number(count);
  if (!Number.isFinite(value) || value < 0) return;
  const update =
    value > 0 ? self.navigator.setAppBadge(value) : self.navigator.clearAppBadge();
  // A badge is decoration: a refusal from the OS must not fail the push.
  event.waitUntil(Promise.resolve(update).catch(() => {}));
});

const messaging = firebase.messaging();

// The send-push function sends a `notification` block, and FCM draws that
// itself as soon as the service worker receives it. Drawing it here as well is
// what made every alert show up twice, so this handler only covers data-only
// messages, which FCM does not display on its own.
messaging.onBackgroundMessage((payload) => {
  if (payload.notification) return;

  const data = payload.data || {};
  // Every path is resolved against the worker's own scope: on GitHub Pages the
  // app lives under a sub-path, so '/icons/...' would point outside it.
  const scope = self.registration.scope;
  self.registration.showNotification('حسابي', {
    body: data.body || '',
    icon: new URL('icons/notification-icon-192.png', scope).href,
    badge: new URL('icons/notification-icon-96.png', scope).href,
    tag: data.notification_id || undefined,
    data: { url: new URL(String(data.route || '').replace(/^\/+/, ''), scope).href },
  });
});

// Clicking the notification opens the app at the route it points to.
self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const data = event.notification.data || {};
  // Our own notifications carry `url`; the ones FCM drew carry the message.
  const fcm = (data.FCM_MSG && data.FCM_MSG.data) || {};
  const target =
    data.url ||
    new URL(String(fcm.route || '').replace(/^\/+/, ''), self.registration.scope).href;
  event.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then((list) => {
      for (const client of list) {
        if (client.url.indexOf(self.location.origin) === 0 && 'focus' in client) {
          client.navigate(target);
          return client.focus();
        }
      }
      return clients.openWindow(target);
    }),
  );
});
