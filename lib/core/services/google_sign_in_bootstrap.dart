// lib/core/services/google_sign_in_bootstrap.dart

import 'package:google_sign_in/google_sign_in.dart';

import 'google_client_id.dart';

/// The one call site for `GoogleSignIn.instance.initialize`.
///
/// The plugin documents that `initialize` runs exactly once per process and
/// that calling it again is undefined behaviour. Two features use Google
/// Sign-In — Drive backup and the Google sign-in button — and one user can hit
/// both in the same run (sign in with Google, then switch Drive backup on), so
/// the initialization is shared here rather than owned by either feature.
///
/// The web client id it needs lives in `google_client_id.dart`, a plain Dart
/// file, because the AOT environment check compiles the Drive configuration
/// without Flutter and this file imports the plugin.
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
