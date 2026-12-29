// lib/core/push/platform/notification_channel_stub.dart

/// Creates the Android notification channel. Nothing to do off Android.
Future<void> ensureNotificationChannel() async {}

/// Android only: asks for POST_NOTIFICATIONS. Null means "not this platform".
Future<bool?> requestAndroidNotificationPermission() async => null;

/// Android only: whether the system lets this app post notifications.
Future<bool?> androidNotificationsEnabled() async => null;

/// Android only: opens the app's own settings page. False off Android.
Future<bool> openAndroidNotificationSettings() async => false;
