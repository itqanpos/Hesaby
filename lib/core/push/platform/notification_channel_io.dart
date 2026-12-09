// lib/core/push/platform/notification_channel_io.dart

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// The channel the `send-push` edge function names in its Android payload.
/// The id has to match there, or Android silently uses a fallback channel.
const String alertsChannelId = 'hesaby_alerts';

/// Human name shown in Android settings under the app's notifications.
const String alertsChannelName = 'تنبيهات';
const String alertsChannelDescription = 'إشعارات الطلبات والتحصيل والمخزون';

/// Creates the alerts channel with the phone's own notification sound.
///
/// Importance high is what makes it a heads-up notification with sound
/// instead of a silent line in the shade. Sound is left null on purpose:
/// Android then plays the device's default notification sound, which is what
/// the owner asked for.
Future<void> ensureNotificationChannel() async {
  if (kIsWeb) return;
  try {
    final FlutterLocalNotificationsPlugin plugin =
        FlutterLocalNotificationsPlugin();
    final AndroidFlutterLocalNotificationsPlugin? android =
        plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return;

    await android.createNotificationChannel(
      const AndroidNotificationChannel(
        alertsChannelId,
        alertsChannelName,
        description: alertsChannelDescription,
        importance: Importance.high,
        playSound: true,
      ),
    );
  } on Object catch (error) {
    debugPrint('Notification channel could not be created: $error');
  }
}
