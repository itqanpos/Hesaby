// lib/features/backup/data/services/drive/drive_config.dart

import 'drive_platform.dart';

/// The one Google scope this app asks for.
///
/// `drive.file` is a per-file grant: the app can only see and touch files it
/// created itself, never the rest of the user's Drive. It is also a
/// non-sensitive scope, so Google does not require an app verification review
/// for it. Never widen this.
const String kDriveFileScope = 'https://www.googleapis.com/auth/drive.file';

/// Name of the folder the app creates in the user's Drive on first upload.
///
/// A visible folder, not `appDataFolder`: a backup the user cannot find in his
/// own Drive is a worse backup. `drive.file` already limits the app to what it
/// created, so the folder being visible costs nothing.
const String kDriveFolderName = 'Hesaby Backups';

/// Build-time values, read where the language allows it: in constant
/// initializers.
///
/// `String.fromEnvironment` is a const constructor. Called from anywhere else it
/// throws at runtime on some targets instead of returning the value the build
/// was compiled with, which is how the export screen broke on a release APK.
/// Every environment read belongs in a `const` like these.
/// Web OAuth client ID, passed to Google Sign-In on Android as the
/// `serverClientId`.
///
/// Android does not take a client ID from the code: the plugin asks Google's
/// Credential Manager, which needs the *web* client of the same Google Cloud
/// project. Without it the SDK fails with
/// `GoogleSignInExceptionCode.clientConfigurationError`
/// ("serverClientId must be provided on Android"), which is what a backup to
/// Drive hit on Android even though the package name and signing SHA-1 were
/// registered correctly.
///
/// Injected, never hardcoded: a web client ID is public, but it belongs to the
/// build, not to the source.
const String kGoogleServerClientId =
    String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

/// The Android application id. Only used to name it in an error message, so a
/// configuration failure points at the exact package that has to be registered
/// with Google next to the signing SHA-1.
const String kDriveAndroidPackageHint = 'com.itqanpos.hesabi';

const String _clientIdFromEnvironment =
    String.fromEnvironment('GOOGLE_DRIVE_CLIENT_ID');
const String _clientSecretFromEnvironment =
    String.fromEnvironment('GOOGLE_DRIVE_CLIENT_SECRET');

/// Where Google's OAuth and Drive endpoints live.
///
/// Injected so the whole flow can be exercised against a local server that
/// speaks the same protocol, without a Google account.
class GoogleEndpoints {
  const GoogleEndpoints({
    this.authorization = 'https://accounts.google.com/o/oauth2/v2/auth',
    this.token = 'https://oauth2.googleapis.com/token',
    this.driveApi = 'https://www.googleapis.com/drive/v3',
    this.driveUpload = 'https://www.googleapis.com/upload/drive/v3',
  });

  final String authorization;
  final String token;
  final String driveApi;
  final String driveUpload;

  static const GoogleEndpoints google = GoogleEndpoints();
}

/// OAuth client for this build.
///
/// The values arrive through `--dart-define` so no credential is committed:
///
/// ```sh
/// flutter build apk \
///   --dart-define=GOOGLE_DRIVE_CLIENT_ID=....apps.googleusercontent.com
/// ```
///
/// A desktop client also carries a "client secret". For installed apps that
/// value is not confidential: it ships inside the binary by design, and Google
/// treats installed apps as public clients. It is still injected, not hardcoded.
class DriveConfig {
  const DriveConfig({
    required this.clientId,
    this.clientSecret = '',
    this.scope = kDriveFileScope,
    this.endpoints = GoogleEndpoints.google,
    this.platformMatchesApp = false,
  });

  factory DriveConfig.fromEnvironment() => DriveConfig(
        clientId: _clientIdFromEnvironment,
        clientSecret: _clientSecretFromEnvironment,
        platformMatchesApp: drivePlatformMatchesApp,
      );

  final String clientId;
  final String clientSecret;
  final String scope;
  final GoogleEndpoints endpoints;

  /// True on a platform that identifies the app by package name and signing
  /// certificate, where no client ID is involved: Android. There Drive works
  /// with no build configuration at all, and asking for a client ID anyway
  /// would hide a working feature behind "not available".
  final bool platformMatchesApp;

  /// Without a client ID, or a platform that matches the app itself, there is
  /// no Drive at all, and the page says so instead of offering a button that
  /// cannot work.
  bool get isConfigured => clientId.trim().isNotEmpty || platformMatchesApp;
}
