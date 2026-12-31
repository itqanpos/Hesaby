// lib/core/push/push_background_handler.dart

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'platform/notification_channel.dart';
import 'push_service.dart' show notificationText;

/// إشعارات التطبيق وهو في الخلفية أو مقفول.
///
/// لازم تكون دالة top-level بـ`vm:entry-point`: أندرويد بيشغّلها في isolate
/// لوحده، فمفيش أي حالة من التطبيق موجودة — كل حاجة بتتجهّز هنا.
///
/// لو الرسالة فيها `notification`، النظام بيعرضها بنفسه؛ إحنا بنعرض بس
/// الرسايل اللي فيها `data` لوحدها عشان مايبقاش فيه إشعارين لنفس الرسالة.
@pragma('vm:entry-point')
Future<void> pushBackgroundHandler(RemoteMessage message) async {
  if (kIsWeb) return;
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
  } on Object {
    return;
  }

  if (message.notification != null) return;

  await ensureNotificationChannel();
  await initLocalNotifications(null);
  final ({String title, String body}) text = notificationText(message);
  await showLocalNotification(
    title: text.title,
    body: text.body,
    payload: message.data['route']?.toString(),
  );
}
