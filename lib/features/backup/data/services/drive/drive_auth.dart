// lib/features/backup/data/services/drive/drive_auth.dart

import 'drive_oauth.dart';

/// How this build gets a Drive access token, per platform.
///
/// Two shapes exist behind this interface and the difference matters:
/// a desktop build keeps a refresh token in the keychain and renews silently,
/// while an Android build asks Google Sign-In for a short-lived token each
/// time, because that SDK does not hand out refresh tokens.
abstract class DriveAuth {
  /// False when this build cannot authorize Drive at all, with the reason the
  /// page shows instead of a button that cannot work.
  bool get isAvailable;

  String get unavailableReason;

  /// A token without showing the user anything, or null when interaction is
  /// needed. Must never prompt.
  Future<OAuthTokens?> silentToken();

  /// Interactive connect. Throws [DriveAuthException] with a message for the
  /// page when the user cancels or Google refuses.
  Future<OAuthTokens> connect();

  /// Forgets the connection on this device.
  Future<void> disconnect();
}

/// A platform where Drive authorization is not built yet.
class UnavailableDriveAuth implements DriveAuth {
  const UnavailableDriveAuth(this.unavailableReason);

  @override
  final String unavailableReason;

  @override
  bool get isAvailable => false;

  @override
  Future<OAuthTokens?> silentToken() async => null;

  @override
  Future<OAuthTokens> connect() async => throw DriveAuthException(
        unavailableReason,
        code: 'unavailable',
      );

  @override
  Future<void> disconnect() async {}
}
