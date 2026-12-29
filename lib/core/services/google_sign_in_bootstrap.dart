// lib/core/services/google_sign_in_bootstrap.dart

import 'package:google_sign_in/google_sign_in.dart';

/// Build-time values, read where the language allows it: in constant
/// initializers.
///
/// `String.fromEnvironment` is a const constructor. Called from anywhere else it
/// throws at runtime on some targets instead of returning the value the build
/// was compiled with, which is how the export screen broke on a release APK.
/// Every environment read belongs in a `const` like these.
///
/// Web OAuth client ID of the Hesaby Google Cloud project, passed to Google
/// Sign-In on Android as the `serverClientId`.
///
/// Android does not take a client ID from the code: the plugin asks Google's
/// Credential Manager, which needs the *web* client of the same Google Cloud
/// project. Without it the SDK fails with
/// `GoogleSignInExceptionCode.clientConfigurationError`
/// ("serverClientId must be provided on Android"), which is what a backup to
/// Drive hit on Android even though the package name and signing SHA-1 were
/// registered correctly. Google sign-in needs the same value, which is why it
/// lives here instead of inside the Drive feature.
///
/// Injected, never hardcoded: a web client ID is public, but it belongs to the
/// build, not to the source.
const String kGoogleServerClientId =
    String.fromEnvironment('GOOGLE_SERVER_CLIENT_ID');

/// The one call site for `GoogleSignIn.instance.initialize`.
///
/// The plugin documents that `initialize` runs exactly once per process and
/// that calling it again is undefined behaviour. Two features use Google
/// Sign-In — Drive backup and the Google sign-in button — and one user can hit
/// both in the same run (sign in with Google, then switch Drive backup on), so
/// the initialization is shared here rather than owned by either feature.
abstract final class GoogleSignInBootstrap {
  static Future<void>? _initialization;

  /// Starts the SDK on the first call and returns the same future afterwards,
  /// so the second caller waits for the first instead of initializing again.
  static Future<void> ensureInitialized() {
    return _initialization ??= GoogleSignIn.instance.initialize(
      serverClientId:
          kGoogleServerClientId.isEmpty ? null : kGoogleServerClientId,
    );
  }
}
