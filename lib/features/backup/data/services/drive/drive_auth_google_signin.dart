// lib/features/backup/data/services/drive/drive_auth_google_signin.dart

import 'package:google_sign_in/google_sign_in.dart';

import 'drive_auth.dart';
import 'drive_config.dart';
import 'drive_oauth.dart';

/// Android authorization through Google Sign-In.
///
/// On Android the OAuth client is matched by package name and signing
/// certificate, not by a client ID in the build, so this path needs no
/// `--dart-define`. It also has no refresh token: the SDK hands out a
/// short-lived access token, and asking again for the same scope is silent once
/// the user has consented.
class GoogleSignInDriveAuth implements DriveAuth {
  GoogleSignInDriveAuth({required DriveConfig config}) : _config = config;

  final DriveConfig _config;
  bool _initialized = false;

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    await GoogleSignIn.instance.initialize();
    _initialized = true;
  }

  @override
  bool get isAvailable => true;

  @override
  String get unavailableReason => '';

  @override
  Future<OAuthTokens?> silentToken() async {
    try {
      await _ensureInitialized();
      final GoogleSignInClientAuthorization? authorization =
          await GoogleSignIn.instance.authorizationClient
              .authorizationForScopes(<String>[_config.scope]);
      if (authorization == null) return null;
      return _wrap(authorization.accessToken);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<OAuthTokens> connect() async {
    try {
      await _ensureInitialized();
      await GoogleSignIn.instance.authenticate();
      final GoogleSignInClientAuthorization authorization =
          await GoogleSignIn.instance.authorizationClient
              .authorizeScopes(<String>[_config.scope]);
      return _wrap(authorization.accessToken);
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        throw const DriveAuthException('لغيت الربط، فمفيش حاجة اتغيرت.',
            code: 'canceled');
      }
      throw DriveAuthException(
        'Google رفض الربط (${error.code.name}). لو المشكلة مستمرة، '
        'ممكن تكون بصمة التطبيق (package + SHA-1) مش مسجّلة عند Google.',
        code: error.code.name,
      );
    }
  }

  @override
  Future<void> disconnect() async {
    try {
      await GoogleSignIn.instance.disconnect();
    } catch (_) {
      // Nothing stored on this side: the SDK keeps the grant.
    }
  }

  /// Google Sign-In does not say when the token expires. An hour is the
  /// documented lifetime, so treat it as 50 minutes and ask again after that;
  /// the re-ask is silent.
  static OAuthTokens _wrap(String accessToken) => OAuthTokens(
        accessToken: accessToken,
        expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 50)),
        scope: kDriveFileScope,
      );
}
