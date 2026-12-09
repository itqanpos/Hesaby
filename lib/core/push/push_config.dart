// lib/core/push/push_config.dart

/// Firebase client configuration for push notifications.
///
/// Everything here is public: these values ship inside the web bundle and the
/// APK, and none of them authorises sending. The service account key that can
/// actually push stays in the Supabase edge function's secrets.
///
/// Android does not read this file. It gets its configuration from
/// `google-services.json`, which the release workflow writes into the
/// generated `android/` project before building.
abstract final class PushConfig {
  /// Firebase project id.
  static const String projectId = 'fooddist-web';

  /// Web app id registered in the Firebase console.
  static const String webAppId = '1:527614074210:web:02f6ad63a37917a302a03b';

  /// Project number, which is the sender id. It is the middle segment of the
  /// web app id.
  static const String messagingSenderId = '527614074210';

  /// Web API key: Firebase console -> Project settings -> General -> Your apps
  /// -> Web app -> `apiKey`. A public identifier, not a credential: Firebase
  /// security is enforced by its rules, not by hiding this value.
  static const String webApiKey = 'AIzaSyAC8oWtV_03-A0pV6uWsYy3dn3s72jWNwE';

  /// Auth domain Firebase uses for its helpers.
  static const String authDomain = '$projectId.firebaseapp.com';

  /// Storage bucket of the project.
  static const String storageBucket = '$projectId.firebasestorage.app';

  /// Web Push certificate (VAPID) public key: Cloud Messaging -> Web Push
  /// certificates -> Key pair. The matching private key never leaves Google.
  static const String vapidKey =
      'BGwWMiuhGsOywEZ1lJFLZE2SRDeSJeeG0xiErxUc5kA8eFFX7hiG-CFDxM3JwrS27QXKCcDxj06dZFhZJvKophM';

  /// True when the web app has enough configuration to initialise Firebase.
  static bool get hasWebConfig =>
      webApiKey.trim().isNotEmpty &&
      webAppId.trim().isNotEmpty &&
      messagingSenderId.trim().isNotEmpty;

  /// True when web push can request a token.
  static bool get hasWebPushConfig =>
      hasWebConfig && vapidKey.trim().isNotEmpty;
}
