// test/features/auth/profile_gate_test.dart
//
// بوابة البروفايل: القرار من نوع الخطأ، وسلوك البوابة نفسها.
//
// القاعدة اللي بيتحقق منها الملف: خطأ شبكة أو خطأ مش معروف نوعه ما بيسجّلش
// خروج للمستخدم، بيعيد المحاولة بعدد محدود وبعدها شاشة «تعذر التحميل». أما
// رد السيرفر المؤكد على البروفايل (مش مصرّح/مش موجود/مدخلات مرفوضة) فبيسجّل
// خروج. وقبل كده، أي خطأ من دول كان بيحبس المستخدم على /loading للأبد.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/auth/domain/entities/auth_session.dart';
import 'package:hesabi/features/auth/domain/repositories/auth_repository.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';
import 'package:hesabi/features/auth/presentation/providers/profile_gate.dart';
import 'package:hesabi/features/settings/domain/entities/user_profile.dart';
import 'package:hesabi/features/settings/domain/repositories/user_profile_repository.dart';
import 'package:hesabi/features/settings/presentation/providers/user_profile_providers.dart';

/// بروفايل بيرمي الخطأ اللي بنختبره بدل ما يقرا من السيرفر.
class _ThrowingProfileNotifier extends UserProfileNotifier {
  _ThrowingProfileNotifier(this.error);

  final Object error;

  @override
  Future<UserProfile?> build() async => throw error;
}

/// مستخدم مسجّل، بيسجّل عدد مرات تسجيل الخروج.
class _RecordingAuthNotifier extends AuthNotifier {
  int logoutCalls = 0;

  @override
  AuthState build() => const AuthState.authenticated(
        AuthSession(userId: 'user-1', email: 'user@example.com'),
      );

  @override
  Future<AuthFailureType?> logout() async {
    logoutCalls++;
    state = const AuthState.unauthenticated();
    return null;
  }
}

/// مستخدم مش مسجّل: الجلسة اختفت، فسجل الخروج مش خسارة.
class _SignedOutAuthNotifier extends AuthNotifier {
  int logoutCalls = 0;

  @override
  AuthState build() => const AuthState.unauthenticated();

  @override
  Future<AuthFailureType?> logout() async {
    logoutCalls++;
    return null;
  }
}

ProviderContainer _containerWith(Object error) {
  final ProviderContainer container = ProviderContainer(
    overrides: <Override>[
      userProfileProvider.overrideWith(() => _ThrowingProfileNotifier(error)),
      authProvider.overrideWith(_RecordingAuthNotifier.new),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  group('decideProfileGateAction', () {
    ProfileGateAction decide(UserProfileFailureType? type, {int attempts = 0}) {
      final Object error = type == null
          ? Exception('boom')
          : UserProfileException(type: type);
      return decideProfileGateAction(error, attempts: attempts);
    }

    test('a network failure never signs the user out', () {
      for (int attempts = 0; attempts <= kProfileGateMaxRetries + 2; attempts++) {
        expect(
          decide(UserProfileFailureType.network, attempts: attempts),
          isNot(ProfileGateAction.signOut),
        );
      }
    });

    test('a network failure retries, then offers a retry screen', () {
      expect(decide(UserProfileFailureType.network), ProfileGateAction.retry);
      expect(
        decide(UserProfileFailureType.network, attempts: kProfileGateMaxRetries),
        ProfileGateAction.showRetry,
      );
    });

    test('unclassified failures retry with a cap instead of signing out', () {
      for (final UserProfileFailureType type in <UserProfileFailureType>[
        UserProfileFailureType.unknown,
        UserProfileFailureType.invalidResponse,
      ]) {
        expect(decide(type), ProfileGateAction.retry);
        expect(
          decide(type, attempts: kProfileGateMaxRetries),
          ProfileGateAction.showRetry,
        );
      }
      expect(decide(null), ProfileGateAction.retry);
    });

    test('a server rejection of the profile signs the user out', () {
      for (final UserProfileFailureType type in <UserProfileFailureType>[
        UserProfileFailureType.unauthorized,
        UserProfileFailureType.notFound,
        UserProfileFailureType.invalidInput,
      ]) {
        expect(decide(type), ProfileGateAction.signOut);
        expect(decide(type, attempts: 99), ProfileGateAction.signOut);
      }
    });
  });

  group('ProfileGateNotifier', () {
    test('a profile network error moves to retry and keeps the session', () async {
      final ProviderContainer container = _containerWith(
        const UserProfileException(type: UserProfileFailureType.network),
      );

      expect(container.read(profileGateProvider), ProfileGateAction.loading);

      await expectLater(
        container.read(userProfileProvider.future),
        throwsA(isA<UserProfileException>()),
      );

      expect(container.read(profileGateProvider), ProfileGateAction.retry);
      expect(
        (container.read(authProvider.notifier) as _RecordingAuthNotifier)
            .logoutCalls,
        0,
      );
    });

    test('a rejected profile with a live session retries, never logs out',
        () async {
      // 401 عابر (توكن بيتجدد، أو طلب سبق استرجاع الجلسة) كان بيمسح جلسة
      // المستخدم من كل التابات. طالما الجلسة موجودة، الحل إعادة محاولة.
      final ProviderContainer container = _containerWith(
        const UserProfileException(type: UserProfileFailureType.unauthorized),
      );

      container.read(profileGateProvider);

      await expectLater(
        container.read(userProfileProvider.future),
        throwsA(isA<UserProfileException>()),
      );
      await Future<void>.delayed(Duration.zero);

      expect(container.read(profileGateProvider), ProfileGateAction.retry);
      expect(
        (container.read(authProvider.notifier) as _RecordingAuthNotifier)
            .logoutCalls,
        0,
      );
    });

    test('a rejected profile after the session is gone signs the user out',
        () async {
      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          userProfileProvider.overrideWith(
            () => _ThrowingProfileNotifier(
              const UserProfileException(
                type: UserProfileFailureType.unauthorized,
              ),
            ),
          ),
          authProvider.overrideWith(_SignedOutAuthNotifier.new),
        ],
      );
      addTearDown(container.dispose);

      container.read(profileGateProvider);

      await expectLater(
        container.read(userProfileProvider.future),
        throwsA(isA<UserProfileException>()),
      );
      await Future<void>.delayed(Duration.zero);

      expect(container.read(profileGateProvider), ProfileGateAction.signOut);
      expect(
        (container.read(authProvider.notifier) as _SignedOutAuthNotifier)
            .logoutCalls,
        1,
      );
    });

    test('retryNow restarts the budget instead of parking on the error screen',
        () async {
      final ProviderContainer container = _containerWith(
        const UserProfileException(type: UserProfileFailureType.network),
      );

      container.read(profileGateProvider);

      // كل إعادة تحميل بترجع نفس خطأ الشبكة، فالعدّاد بيوصل للسقف.
      for (int i = 0; i <= kProfileGateMaxRetries; i++) {
        container.invalidate(userProfileProvider);
        await expectLater(
          container.read(userProfileProvider.future),
          throwsA(isA<UserProfileException>()),
        );
      }
      expect(container.read(profileGateProvider), ProfileGateAction.showRetry);

      container.read(profileGateProvider.notifier).retryNow();

      // محاولة جديدة من الأول، مش واقف على شاشة الخطأ.
      expect(
        container.read(profileGateProvider),
        isNot(ProfileGateAction.showRetry),
      );
    });
  });
}
