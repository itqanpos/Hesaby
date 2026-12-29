// lib/core/push/platform/notification_channel_io.dart

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';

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

/// Asks Android for POST_NOTIFICATIONS (Android 13+).
///
/// Returns the system's answer, or null when the plugin cannot answer — the
/// caller then falls back to Firebase, which owns its own request path.
/// Below Android 13 the system grants notifications at install time and this
/// returns true without showing anything.
Future<bool?> requestAndroidNotificationPermission() async {
  if (kIsWeb) return null;
  try {
    final FlutterLocalNotificationsPlugin plugin =
        FlutterLocalNotificationsPlugin();
    final AndroidFlutterLocalNotificationsPlugin? android =
        plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return null;
    return await android.requestNotificationsPermission();
  } on Object catch (error) {
    debugPrint('Notification permission request failed: $error');
    return null;
  }
}

/// Whether Android currently lets this app post notifications.
///
/// This is the permission *and* the app's notification switch in the system
/// settings: a user who turned حسابي off there gets false here even though
/// the runtime permission was granted once.
Future<bool?> androidNotificationsEnabled() async {
  if (kIsWeb) return null;
  try {
    final FlutterLocalNotificationsPlugin plugin =
        FlutterLocalNotificationsPlugin();
    final AndroidFlutterLocalNotificationsPlugin? android =
        plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return null;
    return await android.areNotificationsEnabled();
  } on Object catch (error) {
    debugPrint('Notification state could not be read: $error');
    return null;
  }
}

/// Opens the system settings page for this app, where notifications can be
/// switched back on after the user denied them for good.
///
/// Android will not show the permission dialog again after a permanent deny,
/// so this page is the only way back. Geolocator already ships the intent
/// bridge (`ACTION_APPLICATION_DETAILS_SETTINGS`) the app uses elsewhere.
Future<bool> openAndroidNotificationSettings() async {
  if (kIsWeb) return false;
  try {
    return await Geolocator.openAppSettings();
  } on Object catch (error) {
    debugPrint('App settings could not be opened: $error');
    return false;
  }
}
