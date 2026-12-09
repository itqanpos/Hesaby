// web/firebase-messaging-sw.js
//
// Background message handler for web push. The Flutter Firebase Messaging
// plugin registers this file automatically at the site root when the app asks
// for a token, so it must keep this name and live at the root of the build.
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

const messaging = firebase.messaging();

// The send-push function sends a `notification` block, and FCM draws that
// itself as soon as the service worker receives it. Drawing it here as well is
// what made every alert show up twice, so this handler only covers data-only
// messages, which FCM does not display on its own.
messaging.onBackgroundMessage((payload) => {
  if (payload.notification) return;

  const data = payload.data || {};
  self.registration.showNotification('حسابي', {
    body: data.body || '',
    icon: '/icons/Icon-192.png',
    badge: '/icons/Icon-192.png',
    tag: data.notification_id || undefined,
    data: { url: data.route ? '/' + data.route : '/' },
  });
});

// Clicking the notification opens the app at the route it points to.
self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const data = event.notification.data || {};
  // Our own notifications carry `url`; the ones FCM drew carry the message.
  const fcm = (data.FCM_MSG && data.FCM_MSG.data) || {};
  const target = data.url || (fcm.route ? '/' + String(fcm.route).replace(/^\/+/, '') : '/');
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
