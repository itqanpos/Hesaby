// lib/features/auth/presentation/providers/auth_provider.dart

import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';

import '../../../../core/utils/logger.dart';
import '../../data/datasources/auth_remote_datasource.dart';
import '../../data/offline_identity_store.dart';
import '../../data/repositories/auth_repository_impl.dart';
import '../../domain/entities/auth_session.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/usecases/get_current_session.dart';
import '../../domain/usecases/login.dart';
import '../../domain/usecases/logout.dart';

enum AuthStatus { unknown, authenticated, unauthenticated }

/// عدد محاولات استرجاع الجلسة عند الإقلاع قبل الحكم بـ«مفيش جلسة».
const int kSessionRestoreAttempts = 3;

/// مهلة كل محاولة. أطول من الخمس ثواني القديمة لأن إعادة تحميل الصفحة
/// بتعمل استرجاع جلسة + تجديد توكن على شبكة متغيرة، ومش طويلة لدرجة إن
/// المستخدم يسيب التطبيق على شاشة تحميل: أسوأ حالة ≈ ٣ × ٨ + ثانيتين.
const Duration kSessionRestoreTimeout = Duration(seconds: 8);

/// المدة بين المحاولة واللي بعدها.
const Duration kSessionRestoreRetryDelay = Duration(milliseconds: 500);

@immutable
class AuthState extends Equatable {
  const AuthState({
    required this.status,
    this.session,
    this.requiresPasswordReset = false,
    this.isOffline = false,
  });

  const AuthState.unknown() : this(status: AuthStatus.unknown);
  const AuthState.unauthenticated()
      : this(status: AuthStatus.unauthenticated);
  const AuthState.authenticated(
    AuthSession session, {
    bool requiresPasswordReset = false,
    bool isOffline = false,
  }) : this(
          status: AuthStatus.authenticated,
          session: session,
          requiresPasswordReset: requiresPasswordReset,
          isOffline: isOffline,
        );

  final AuthStatus status;
  final AuthSession? session;

  /// التطبيق فتح بهوية محفوظة لأن الشبكة مقطوعة والتوكن منتهي.
  ///
  /// مش جلسة سيرفر: مفيش توكن صالح في اليد، فمفيش أي طلب شبكة بيمشي بيها.
  /// المسموح: قراءة من الكاش، والبيع بيتسجل في الطابور. أي حاجة محتاجة
  /// السيرفر بتقول للمستخدم إنها محتاجة نت — بدل ما ترمي خطأ صلاحية.
  final bool isOffline;

  /// المستخدم داخل من لينك «إعادة تعيين كلمة المرور»: لازم يحدد باسورد
  /// جديد قبل ما يكمل في التطبيق.
  final bool requiresPasswordReset;

  bool get isUnknown => status == AuthStatus.unknown;
  bool get isAuthenticated => status == AuthStatus.authenticated;
  bool get isUnauthenticated => status == AuthStatus.unauthenticated;

  @override
  List<Object?> get props =>
      <Object?>[status, session, requiresPasswordReset, isOffline];
}

final Provider<AuthRemoteDataSource> authRemoteDataSourceProvider =
    Provider<AuthRemoteDataSource>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return AuthRemoteDataSource(client);
});

final Provider<AuthRepository> authRepositoryProvider =
    Provider<AuthRepository>(
  (ref) => AuthRepositoryImpl(ref.watch(authRemoteDataSourceProvider)),
);

final Provider<Login> loginUseCaseProvider = Provider<Login>(
  (ref) => Login(ref.watch(authRepositoryProvider)),
);

final Provider<Logout> logoutUseCaseProvider = Provider<Logout>(
  (ref) => Logout(ref.watch(authRepositoryProvider)),
);

final Provider<GetCurrentSession> getCurrentSessionUseCaseProvider =
    Provider<GetCurrentSession>(
  (ref) => GetCurrentSession(ref.watch(authRepositoryProvider)),
);

class AuthNotifier extends Notifier<AuthState> {
  bool _isDisposed = false;

  @override
  AuthState build() {
    _isDisposed = false;
    final AuthRepository repository = ref.watch(authRepositoryProvider);

    final StreamSubscription<AuthSession?> subscription =
        repository.authStateChanges.listen(
      _applySession,
      onError: (Object error, StackTrace stackTrace) {
        // خطأ في تجديد التوكن (شبكة/سيرفر مش متاح): مش دليل على إن الحساب
        // خرج. لو فيه هوية محفوظة بنفتح بوضع أوفلاين؛ الرفض المؤكد من
        // السيرفر بييجي كـ`signedOut` مش كخطأ.
        AppLogger.error('Auth stream error', error, stackTrace);
        if (_isDisposed) return;
        unawaited(_fallBackToOfflineOrSignedOut());
      },
    );

    final StreamSubscription<bool> recoverySubscription =
        repository.passwordRecoveryEvents.listen(
      (bool _) {
        if (_isDisposed) return;
        state = AuthState(
          status: state.status,
          session: state.session,
          requiresPasswordReset: true,
        );
      },
      onError: (Object error, StackTrace stackTrace) {
        AppLogger.error('Password recovery stream error', error, stackTrace);
      },
    );

    ref.onDispose(() {
      _isDisposed = true;
      subscription.cancel();
      recoverySubscription.cancel();
    });

    // Fire-and-forget session restoration — must never block the app.
    // We wrap in unawaited so a failure here cannot prevent init.
    unawaited(_restoreSession());

    return const AuthState.unknown();
  }

  Future<AuthFailureType?> login({
    required String email,
    required String password,
  }) async {
    try {
      final AuthSession session = await ref.read(loginUseCaseProvider)(
        email: email,
        password: password,
      );
      if (_isDisposed) return null;
      unawaited(OfflineIdentityStore.save(session.userId, session.email));
      state = AuthState.authenticated(session);
      return null;
    } on AuthException catch (error) {
      // محاولة فاشلة بالإيميل/الباسورد (مش جوجل): بتتسجل للمراجعة الأمنية
      // من غير ما نستنى الرد، ورسالة الخطأ بتوصل للمستخدم زي ما هي.
      ref.read(authRemoteDataSourceProvider).logLoginFailure(
            email: email,
            reason: loginFailureReason(error.type),
          );
      return error.type;
    }
  }

  Future<Object?> signUp({
    required String email,
    required String password,
    String? fullName,
    String? companyName,
  }) async {
    try {
      final AuthSession? session =
          await ref.read(authRepositoryProvider).signUp(
                email: email,
                password: password,
                fullName: fullName,
                companyName: companyName,
              );

      if (_isDisposed) return null;

      if (session == null) {
        return AuthSignUpResult.needsEmailConfirmation;
      }

      unawaited(OfflineIdentityStore.save(session.userId, session.email));
      state = AuthState.authenticated(session);
      return null;
    } on AuthException catch (error) {
      return error.type;
    }
  }

  Future<AuthFailureType?> signInWithGoogle() async {
    try {
      await ref.read(authRepositoryProvider).signInWithGoogle();
      return null;
    } on AuthException catch (error) {
      return error.type;
    }
  }

  Future<AuthFailureType?> logout() async {
    try {
      await ref.read(logoutUseCaseProvider)();
      // خروج مقصود: الهوية المحفوظة بتتمسح، فمفيش فتح أوفلاين بعد كده.
      await OfflineIdentityStore.clear();
      if (_isDisposed) return null;
      state = const AuthState.unauthenticated();
      return null;
    } on AuthException catch (error) {
      return error.type;
    }
  }

  /// يبعت لينك إعادة تعيين كلمة المرور على إيميل المستخدم.
  Future<AuthFailureType?> requestPasswordReset(String email) async {
    try {
      await ref
          .read(authRepositoryProvider)
          .requestPasswordReset(email: email);
      return null;
    } on AuthException catch (error) {
      return error.type;
    }
  }

  /// يحفظ كلمة المرور الجديدة بعد ما المستخدم يفتح لينك إعادة التعيين،
  /// وبعدها يفضل داخل عادي من غير ما يحتاج يسجّل دخول تاني.
  Future<AuthFailureType?> completePasswordReset({
    required String newPassword,
  }) async {
    final AuthFailureType? failure =
        await changePassword(newPassword: newPassword);
    if (failure != null) return failure;
    if (_isDisposed) return null;
    state = AuthState(status: state.status, session: state.session);
    return null;
  }

  Future<AuthFailureType?> changePassword({
    required String newPassword,
  }) async {
    try {
      await ref.read(authRepositoryProvider).changePassword(
            newPassword: newPassword,
          );
      return null;
    } on AuthException catch (error) {
      return error.type;
    }
  }

  /// Restores the current session on startup.
  ///
  /// Must NEVER leave the state in `unknown`:
  /// * On success, apply the session.
  /// * On ANY failure (network, storage, plugin), fall back to
  ///   `unauthenticated` so the router can proceed to the login screen.
  /// * A timeout guards against a hanging plugin call.
  Future<void> _restoreSession() async {
    // إعادة تحميل الصفحة على لينك مباشر = استرجاع جلسة وتجديد توكن من جديد.
    // مهلة واحدة قصيرة كانت بتحوّل أي بطء في الشبكة إلى `unauthenticated`،
    // والراوتر يطرد المستخدم لصفحة الدخول وهو مسجّل. بنحاول كذا مرة بمهلة
    // أطول، وبعد آخر محاولة بس بنقول «مفيش جلسة» — الشاشة ما تقفش على
    // التحميل للأبد.
    for (int attempt = 1; attempt <= kSessionRestoreAttempts; attempt++) {
      try {
        final AuthSession? session = await ref
            .read(getCurrentSessionUseCaseProvider)()
            .timeout(kSessionRestoreTimeout);

        if (_isDisposed || !state.isUnknown) return;
        _applySession(session);
        return;
      } on Object catch (error, stackTrace) {
        // Covers AuthException, TimeoutException, MissingPluginException,
        // storage failures, and any other unexpected error.
        AppLogger.error(
          'Session restore failed (attempt $attempt/$kSessionRestoreAttempts)',
          error,
          stackTrace,
        );
        if (_isDisposed || !state.isUnknown) return;
        if (attempt >= kSessionRestoreAttempts) {
          await _fallBackToOfflineOrSignedOut();
          return;
        }
        await Future<void>.delayed(kSessionRestoreRetryDelay);
        if (_isDisposed || !state.isUnknown) return;
      }
    }
  }

  /// مفيش جلسة حقيقية: نفتح بهوية محفوظة (أوفلاين) ولا نوديه الدخول؟
  ///
  /// الفرق بين الحالتين هو **مصدر الفشل**: الشبكة مقطوعة أو التوكن منتهي
  /// ومش قادرين نجدده → الهوية المحفوظة تفتح التطبيق في وضع أوفلاين.
  /// السيرفر رفض الجلسة (توكن ملغي/محظور/خروج) → الهوية بتتمسح وبنروح
  /// الدخول. الرفض بييجي كـ`signedOut`، واللي بيوصل هنا خطأ مش رفض.
  Future<void> _fallBackToOfflineOrSignedOut() async {
    if (_isDisposed) return;
    final OfflineIdentity? identity = await OfflineIdentityStore.load();
    if (_isDisposed) return;
    if (identity == null) {
      state = const AuthState.unauthenticated();
      return;
    }
    AppLogger.warning(
      'Auth: no live session — opening in offline mode for ${identity.userId}.',
    );
    state = AuthState.authenticated(
      AuthSession(userId: identity.userId, email: identity.email),
      isOffline: true,
      requiresPasswordReset: state.requiresPasswordReset,
    );
  }

  void _applySession(AuthSession? session) {
    if (_isDisposed) return;
    if (session != null) {
      unawaited(OfflineIdentityStore.save(session.userId, session.email));
    } else if (!state.isOffline) {
      // `signedOut` من السيرفر (توكن ملغي/محظور): الهوية المحفوظة بتتمسح،
      // والفتح الأوفلاين اللي بعدها مرفوض.
      unawaited(OfflineIdentityStore.clear());
    }
    // علامة إعادة التعيين بتفضل شغّالة عبر تحديثات الجلسة: السوپابيس بتبعت
    // signedIn وpasswordRecovery ورا بعض في نفس اللينك، فلو مسحناها مع
    // signedIn المستخدم كان هيعدّي شاشة الباسورد الجديد.
    final bool recovery = state.requiresPasswordReset;
    state = session == null
        ? AuthState(
            status: AuthStatus.unauthenticated,
            requiresPasswordReset: recovery,
          )
        : AuthState.authenticated(
            session,
            requiresPasswordReset: recovery,
          );
  }
}

/// Result marker returned by [AuthNotifier.signUp] when Supabase is
/// configured to require email confirmation.
enum AuthSignUpResult {
  needsEmailConfirmation,
}

final NotifierProvider<AuthNotifier, AuthState> authProvider =
    NotifierProvider<AuthNotifier, AuthState>(AuthNotifier.new);
