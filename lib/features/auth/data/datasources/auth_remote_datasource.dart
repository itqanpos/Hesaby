import 'dart:async';

// lib/features/auth/data/datasources/auth_remote_datasource.dart

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthException;

import '../../../../core/services/google_sign_in_bootstrap.dart';
import '../../domain/repositories/auth_repository.dart';
import '../models/auth_session_model.dart';

/// Thin wrapper around Supabase Auth.
class AuthRemoteDataSource {
  const AuthRemoteDataSource(this._client);

  final SupabaseClient? _client;

  bool get isAvailable => _client != null;

  AuthSessionModel? get currentSession {
    final SupabaseClient? client = _client;
    if (client == null) return null;
    final Session? session = client.auth.currentSession;
    if (session == null) return null;
    return AuthSessionModel.fromSupabaseSession(session);
  }

  Stream<AuthSessionModel?> authStateChanges() {
    final SupabaseClient? client = _client;
    if (client == null) {
      return const Stream<AuthSessionModel?>.empty();
    }
    return client.auth.onAuthStateChange.map((AuthState event) {
      final Session? session = event.session;
      if (session == null) return null;
      return AuthSessionModel.fromSupabaseSession(session);
    });
  }

  /// يسجّل محاولة دخول فاشلة للمراجعة الأمنية.
  ///
  /// Fire-and-forget: مش بنستنى الرد، وفشل النداء نفسه مش بيغيّر رسالة
  /// الخطأ اللي المستخدم شايفها. الدالة على القاعدة بتعمل التنضيف والتحقق
  /// وحدود السبام (لكل بريد ولكل IP وسقف عام)، فالتطبيق مش بيعيدها هنا.
  void logLoginFailure({required String email, String? reason}) {
    final SupabaseClient? client = _client;
    if (client == null) return;
    unawaited(_logLoginFailureQuietly(client, email, reason));
  }

  Future<void> _logLoginFailureQuietly(
    SupabaseClient client,
    String email,
    String? reason,
  ) async {
    try {
      await client
          .rpc<void>('log_login_failure', params: <String, dynamic>{
            'p_email': email,
            'p_reason': reason,
          })
          .timeout(const Duration(seconds: 5));
    } on Object {
      // مقصود: التسجيل للمراجعة، وفشله مش مشكلة المستخدم.
    }
  }

  /// Redirect target for links Supabase sends by email (confirmation /
  /// recovery). Same target as the Google flow: on web the current page, on
  /// mobile the app's deep link — so the session comes back into the app
  /// instead of landing on a web page the phone cannot use.
  String get _emailRedirectTo => kIsWeb
      ? '${Uri.base.scheme}://${Uri.base.host}${Uri.base.path}'
      : 'io.supabase.hesabi://login-callback';

  /// يبعت لينك إعادة تعيين كلمة المرور على إيميل المستخدم.
  Future<void> requestPasswordReset(String email) async {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw const AuthException(
        type: AuthFailureType.unknown,
        cause: _supabaseUnavailableMessage,
      );
    }
    await client.auth.resetPasswordForEmail(
      email,
      redirectTo: _emailRedirectTo,
    );
  }

  /// بينبعث لما الجلسة تيجي من لينك إعادة تعيين كلمة المرور.
  ///
  /// السوپابيس بتبعت الحدث `passwordRecovery` لما المستخدم يفتح اللينك،
  /// والتطبيق بيستخدمه إنه يوديه على شاشة الباسورد الجديد بدل ما يدخّله
  /// التطبيق عادي بكلمة مرور قديمة هو أصلًا ناسيها.
  Stream<bool> passwordRecoveryEvents() {
    final SupabaseClient? client = _client;
    if (client == null) return const Stream<bool>.empty();
    return client.auth.onAuthStateChange
        .where((AuthState event) =>
            event.event == AuthChangeEvent.passwordRecovery)
        .map((AuthState _) => true);
  }

  Future<AuthSessionModel> signInWithPassword({
    required String email,
    required String password,
  }) async {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw const AuthException(
        type: AuthFailureType.unknown,
        cause: _supabaseUnavailableMessage,
      );
    }

    final AuthResponse response = await client.auth.signInWithPassword(
      email: email,
      password: password,
    );

    final Session? session = response.session;
    if (session == null) {
      throw const AuthException(
        type: AuthFailureType.unknown,
        cause: _emptySessionMessage,
      );
    }

    return AuthSessionModel.fromSupabaseSession(session);
  }

  /// Registers a new user.
  ///
  /// Extra metadata is passed to Supabase Auth and becomes
  /// `auth.users.raw_user_meta_data`. The database trigger
  /// `handle_new_user` reads `company_name` from that metadata to
  /// bootstrap a company + owner membership for the new user.
  ///
  /// Returns `null` when Supabase is configured to require email
  /// confirmation: in that case no session is created until the user
  /// confirms their address.
  Future<AuthSessionModel?> signUp({
    required String email,
    required String password,
    String? fullName,
    String? companyName,
  }) async {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw const AuthException(
        type: AuthFailureType.unknown,
        cause: _supabaseUnavailableMessage,
      );
    }

    final Map<String, dynamic> metadata = <String, dynamic>{};
    final String? name = fullName?.trim();
    if (name != null && name.isNotEmpty) {
      metadata['full_name'] = name;
    }
    final String? company = companyName?.trim();
    if (company != null && company.isNotEmpty) {
      metadata['company_name'] = company;
    }

    final AuthResponse response = await client.auth.signUp(
      email: email,
      password: password,
      data: metadata.isEmpty ? null : metadata,
      emailRedirectTo: _emailRedirectTo,
    );

    final Session? session = response.session;
    if (session == null) {
      return null;
    }

    return AuthSessionModel.fromSupabaseSession(session);
  }

  /// Whether Google sign-in can run without a browser on this platform.
  ///
  /// Android and iOS draw the account picker themselves and hand the app a
  /// Google ID token, so the user never leaves the app. Web and Windows keep
  /// the browser flow.
  static bool get _signsInWithGoogleNatively =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Starts the Google OAuth flow.
  ///
  /// On Android and iOS the flow is native: no browser tab opens and nothing
  /// has to redirect back, because the ID token comes from the plugin itself
  /// and is exchanged for a Supabase session on the spot.
  ///
  /// This used to be the browser flow on every platform. On the APK that flow
  /// cannot finish: it ends on `io.supabase.hesabi://login-callback`, and a
  /// custom scheme only reaches the app when the manifest declares it. It did
  /// not, so the user completed Google inside the browser and the app stayed
  /// signed out.
  ///
  /// On web, [Uri.base] resolves to the current page URL, which is exactly the
  /// redirect target Supabase needs to send the user back to.
  ///
  /// [LaunchMode.externalApplication] keeps the OAuth screen in the system
  /// browser on the platforms that still use it and in a full-page redirect on
  /// web, so the user can complete the flow without the app interfering.
  Future<void> signInWithOAuth() async {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw const AuthException(
        type: AuthFailureType.unknown,
        cause: _supabaseUnavailableMessage,
      );
    }

    if (_signsInWithGoogleNatively) {
      await _signInWithGoogleIdToken(client);
      return;
    }

    await client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: _emailRedirectTo,
      authScreenLaunchMode: LaunchMode.externalApplication,
    );
  }

  /// Signs in with the Google account the user picks on the device.
  ///
  /// Returns without a session when the user dismisses the account picker:
  /// cancelling is not a failure, and the screen must not show an error for
  /// it. Every other plugin error is a real one and is surfaced.
  Future<void> _signInWithGoogleIdToken(SupabaseClient client) async {
    final GoogleSignInAccount account;
    try {
      await GoogleSignInBootstrap.ensureInitialized();
      account = await GoogleSignIn.instance.authenticate();
    } on GoogleSignInException catch (error, stackTrace) {
      if (error.code == GoogleSignInExceptionCode.canceled) return;
      final String detail = error.description?.trim() ?? '';
      throw AuthException(
        type: AuthFailureType.unknown,
        cause: 'Google sign-in failed (${error.code.name})'
            '${detail.isEmpty ? '' : ': $detail'}',
        stackTrace: stackTrace,
      );
    }

    final String? idToken = account.authentication.idToken;
    if (idToken == null || idToken.isEmpty) {
      throw const AuthException(
        type: AuthFailureType.unknown,
        cause: _missingGoogleIdTokenMessage,
      );
    }

    // The session this returns is the one the router acts on; it also reaches
    // [authStateChanges], exactly like a password sign-in.
    await client.auth.signInWithIdToken(
      provider: OAuthProvider.google,
      idToken: idToken,
    );
  }

  /// Re-sends the sign-up confirmation email.
  ///
  /// Used from the «اتأكد من بريدك» screen so a user whose mail never
  /// arrived is not stuck. Supabase rate-limits this per user (60s window),
  /// and the send itself is limited by the project's SMTP quota.
  Future<void> resendConfirmationEmail({required String email}) async {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw const AuthException(
        type: AuthFailureType.unknown,
        cause: _supabaseUnavailableMessage,
      );
    }

    await client.auth.resend(
      email: email,
      type: OtpType.signup,
      emailRedirectTo: _emailRedirectTo,
    );
  }

  Future<void> signOut() async {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw const AuthException(
        type: AuthFailureType.unknown,
        cause: _supabaseUnavailableMessage,
      );
    }
    await client.auth.signOut();
  }

  Future<void> updatePassword({required String newPassword}) async {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw const AuthException(
        type: AuthFailureType.unknown,
        cause: _supabaseUnavailableMessage,
      );
    }

    final UserResponse response = await client.auth.updateUser(
      UserAttributes(password: newPassword),
    );

    if (response.user == null) {
      throw const AuthException(
        type: AuthFailureType.unknown,
        cause: _emptyUserMessage,
      );
    }
  }

  static const String _supabaseUnavailableMessage =
      'Supabase client is not initialised.';
  static const String _emptySessionMessage =
      'Supabase returned no session after a successful sign-in.';
  static const String _emptyUserMessage =
      'Supabase returned no user after a successful password update.';
  static const String _missingGoogleIdTokenMessage =
      'Google returned no ID token. The Android OAuth client for '
      'com.itqanpos.hesabi and the release signing SHA-1 have to exist in the '
      'same Google Cloud project as the web client this build was given.';
}
