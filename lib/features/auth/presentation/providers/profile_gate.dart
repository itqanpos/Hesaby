// lib/features/auth/presentation/providers/profile_gate.dart
//
// بوابة البروفايل: الراوتر بيمنع الوصول لشاشات التطبيق لحد ما بروفايل
// المستخدم يتحمّل. قبل كده كان بيستنى `hasValue` بس، فأي خطأ في تحميل
// البروفايل (مفيش صف في profiles، أو RLS، أو نت) كان بيحبس المستخدم على
// /loading للأبد من غير أي مخرج.
//
// القرار مفصول عن الواجهة عشان يتختبر لوحده: خطأ مؤكد في الحساب (مش مصرّح،
// أو مش موجود) → تسجيل خروج ورجوع لصفحة الدخول. خطأ شبكة أو خطأ مش معروف
// نوعه → إعادة محاولة بعدد محدود، وبعد كده شاشة «تعذر التحميل» بزر إعادة
// محاولة، من غير ما نخرج المستخدم لمجرد إن النت فصل.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../settings/domain/entities/user_profile.dart';
import '../../../settings/domain/repositories/user_profile_repository.dart';
import '../../../settings/presentation/providers/user_profile_providers.dart';
import 'auth_provider.dart';

/// أقصى عدد محاولات إعادة تحميل البروفايل قبل شاشة «تعذر التحميل».
const int kProfileGateMaxRetries = 5;

/// المدة بين المحاولة واللي بعدها.
const Duration kProfileGateRetryDelay = Duration(seconds: 2);

/// اللي الراوتر بيعمله وهو مستني البروفايل.
enum ProfileGateAction {
  /// لسه بنحمّل: شاشة التحميل.
  loading,

  /// فشل، وهنعيد المحاولة.
  retry,

  /// فشل مؤكد في الحساب: تسجيل خروج والرجوع للدخول.
  signOut,

  /// فشل متكرر بدون سبب مؤكد: شاشة خطأ بزر إعادة محاولة.
  showRetry,
}

/// القرار من نوع الخطأ وعدد المحاولات اللي اتعملت.
///
/// `network` و`unknown` و`invalidResponse` مش أدلة على إن الحساب فيه مشكلة،
/// فمش بنسجّل خروج بسببها. `unauthorized` و`notFound` و`invalidInput` ردود
/// مؤكدة من السيرفر على البروفايل نفسه.
ProfileGateAction decideProfileGateAction(
  Object? error, {
  required int attempts,
  int maxRetries = kProfileGateMaxRetries,
}) {
  final UserProfileFailureType? type =
      error is UserProfileException ? error.type : null;

  final bool accountProblem = switch (type) {
    UserProfileFailureType.unauthorized ||
    UserProfileFailureType.notFound ||
    UserProfileFailureType.invalidInput =>
      true,
    UserProfileFailureType.network ||
    UserProfileFailureType.invalidResponse ||
    UserProfileFailureType.unknown =>
      false,
    null => false,
  };

  if (accountProblem) return ProfileGateAction.signOut;

  return attempts < maxRetries
      ? ProfileGateAction.retry
      : ProfileGateAction.showRetry;
}

/// بيتابع حالة البروفايل وبيقرر الراوتر يعمل إيه.
class ProfileGateNotifier extends Notifier<ProfileGateAction> {
  int _attempts = 0;
  bool _signingOut = false;
  Timer? _timer;

  @override
  ProfileGateAction build() {
    ref.onDispose(() => _timer?.cancel());

    ref.listen<AsyncValue<UserProfile?>>(
      userProfileProvider,
      (AsyncValue<UserProfile?>? previous, AsyncValue<UserProfile?> next) {
        if (next.hasValue) {
          _attempts = 0;
          _signingOut = false;
          if (state != ProfileGateAction.loading) {
            state = ProfileGateAction.loading;
          }
          return;
        }
        if (next.hasError) {
          _handle(next.error);
        }
      },
    );

    return ProfileGateAction.loading;
  }

  void _handle(Object? error) {
    final ProfileGateAction action =
        decideProfileGateAction(error, attempts: _attempts);

    switch (action) {
      case ProfileGateAction.signOut:
        _timer?.cancel();
        // 401 عابر (توكن بيتجدد، أو طلب سبق استرجاع الجلسة) مش دليل إن
        // الحساب فيه مشكلة. لو الجلسة نفسها لسه موجودة، بنعيد المحاولة
        // بدل ما نمسح جلسة المستخدم من كل التابات. تسجيل الخروج بيحصل بس
        // لما الجلسة تكون اختفت فعلًا أو المحاولات تخلص.
        if (ref.read(authProvider).isAuthenticated &&
            _attempts < kProfileGateMaxRetries) {
          _attempts++;
          _timer?.cancel();
          _timer = Timer(kProfileGateRetryDelay, () {
            ref.invalidate(userProfileProvider);
          });
          if (state != ProfileGateAction.retry) {
            state = ProfileGateAction.retry;
          }
          return;
        }
        // مرة واحدة: الراوتر بينادي الـredirect كذا مرة، ومش عايزين نعمل
        // logout متكرر أو نخسر سبب الخروج.
        if (!_signingOut) {
          _signingOut = true;
          unawaited(ref.read(authProvider.notifier).logout());
        }
        if (state != ProfileGateAction.signOut) {
          state = ProfileGateAction.signOut;
        }
      case ProfileGateAction.retry:
        _attempts++;
        _timer?.cancel();
        _timer = Timer(kProfileGateRetryDelay, () {
          ref.invalidate(userProfileProvider);
        });
        if (state != ProfileGateAction.retry) {
          state = ProfileGateAction.retry;
        }
      case ProfileGateAction.showRetry:
        _timer?.cancel();
        if (state != ProfileGateAction.showRetry) {
          state = ProfileGateAction.showRetry;
        }
      case ProfileGateAction.loading:
        break;
    }
  }

  /// زر «حاول تاني» في شاشة التحميل: بيصفّر العدّاد ويجرّب من الأول.
  void retryNow() {
    _attempts = 0;
    _signingOut = false;
    _timer?.cancel();
    if (state != ProfileGateAction.loading) {
      state = ProfileGateAction.loading;
    }
    ref.invalidate(userProfileProvider);
  }
}

final NotifierProvider<ProfileGateNotifier, ProfileGateAction>
    profileGateProvider =
    NotifierProvider<ProfileGateNotifier, ProfileGateAction>(
  ProfileGateNotifier.new,
);
