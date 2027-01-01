// lib/features/auth/domain/repositories/auth_repository.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

import '../entities/auth_session.dart';

/// Categories of authentication failures that the presentation layer can
/// safely translate into localized user messages.
enum AuthFailureType {
  invalidCredentials,
  emailNotConfirmed,
  userNotFound,
  tooManyRequests,
  weakPassword,
  emailAlreadyInUse,
  network,

  /// خدمة المصادقة نفسها رجّعت 5xx (مش خطأ في بيانات المستخدم).
  serverError,

  /// السيرفر رفض إنشاء شركة بحساب إيميل: التسجيل بحساب جوجل بس.
  googleOnlySignup,
  unknown,
}

/// كود قصير لمحاولة الدخول الفاشلة، بيتسجل في `log_login_failure` وبيظهر
/// في لوحة المراجعة الأمنية. snake_case عن قصد عشان يتقرا من غير التطبيق.
String loginFailureReason(AuthFailureType type) => switch (type) {
      AuthFailureType.invalidCredentials => 'invalid_credentials',
      AuthFailureType.emailNotConfirmed => 'email_not_confirmed',
      AuthFailureType.userNotFound => 'user_not_found',
      AuthFailureType.tooManyRequests => 'too_many_requests',
      AuthFailureType.weakPassword => 'weak_password',
      AuthFailureType.emailAlreadyInUse => 'email_already_in_use',
      AuthFailureType.network => 'network',
      AuthFailureType.serverError => 'server_error',
      AuthFailureType.googleOnlySignup => 'google_only_signup',
      AuthFailureType.unknown => 'unknown',
    };

@immutable
class AuthException extends Equatable implements Exception {
  const AuthException({
    required this.type,
    this.cause,
    this.stackTrace,
  });

  final AuthFailureType type;
  final Object? cause;
  final StackTrace? stackTrace;

  @override
  List<Object?> get props => <Object?>[type];

  @override
  String toString() => 'AuthException(type: ${type.name})';
}

/// Contract for authentication operations.
abstract interface class AuthRepository {
  Stream<AuthSession?> get authStateChanges;
  Future<AuthSession?> getCurrentSession();
  Future<AuthSession> login({
    required String email,
    required String password,
  });
  Future<void> logout();
  Future<void> changePassword({required String newPassword});

  /// Registers a new user and, when [companyName] is provided, bootstraps
  /// a company owned by the new user.
  ///
  /// * When Supabase is configured to require email confirmation, the
  ///   returned session may be `null`; in that case the caller should
  ///   show a "check your email" message.
  /// * When email confirmation is disabled, the user is signed in
  ///   immediately and a session is returned.
  Future<AuthSession?> signUp({
    required String email,
    required String password,
    String? fullName,
    String? companyName,
  });

  /// Starts the Google OAuth flow.
  ///
  /// On Android and iOS the flow is native — the OS account picker, then a
  /// Google ID token exchanged for a session — so it finishes inside the app
  /// and [authStateChanges] carries the session, exactly like a password
  /// sign-in. On web the current page is redirected to Google and back.
  ///
  /// Throws [AuthException] when the flow cannot be started. A user who
  /// cancels the account picker, or closes the browser without completing the
  /// flow, receives no session and no error: the app remains in its previous
  /// authentication state.
  Future<void> signInWithGoogle();

  /// Re-sends the sign-up confirmation email for an account that has not
  /// been confirmed yet.
  Future<void> resendConfirmationEmail({required String email});

  /// يبعت لينك إعادة تعيين كلمة المرور على إيميل المستخدم.
  Future<void> requestPasswordReset({required String email});

  /// بينبعث لما الجلسة تيجي من لينك إعادة تعيين كلمة المرور.
  Stream<bool> get passwordRecoveryEvents;
}
