// test/offline_session_test.dart
//
// فتح التطبيق بهوية محفوظة لما التوكن يبقى منتهي والنت مقطوع.
//
// المشكلة: صلاحية توكن الدخول ساعة. جهاز اتساب أكتر من كده، التطبيق بيحاول
// يجدّد، التجديد محتاج شبكة، بيفشل، والراجتر بيرمي الكاشير على شاشة الدخول
// وهو مسجّل. الحل: هوية محفوظة (userId/email، مش توكن) تفتح التطبيق في وضع
// أوفلاين — وأي رفض من السيرفر بيمسحها ويرجّعه للدخول.

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hesabi/features/auth/data/offline_identity_store.dart';
import 'package:hesabi/features/auth/domain/entities/auth_session.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('هوية أوفلاين محفوظة', () {
    test('بتتحفظ وتترجع', () async {
      await OfflineIdentityStore.save('u-1', 'm@example.com');

      final OfflineIdentity? loaded = await OfflineIdentityStore.load();

      expect(loaded?.userId, 'u-1');
      expect(loaded?.email, 'm@example.com');
    });

    test('الخروج بيمسحها — مفيش فتح أوفلاين بعد الخروج', () async {
      await OfflineIdentityStore.save('u-1', 'm@example.com');
      await OfflineIdentityStore.clear();

      expect(await OfflineIdentityStore.load(), isNull);
    });

    test('معرّف فاضي مايتحفظش', () async {
      await OfflineIdentityStore.save('   ', 'm@example.com');

      expect(await OfflineIdentityStore.load(), isNull);
    });

    test('محتوى تالف بيتمسح ويرجّع null', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'hesabi.auth.offline_identity.v1': '{not json',
      });

      expect(await OfflineIdentityStore.load(), isNull);
    });
  });

  group('حالة الدخول', () {
    test('وضع أوفلاين = داخل (يفتح الشاشات) ومعلّم كأوفلاين', () {
      const AuthState state = AuthState.authenticated(
        AuthSession(userId: 'u-1', email: 'm@example.com'),
        isOffline: true,
      );

      expect(state.isAuthenticated, isTrue);
      expect(state.isOffline, isTrue);
      expect(state.session?.userId, 'u-1');
    });

    test('جلسة حقيقية مش معلّمة أوفلاين', () {
      const AuthState state = AuthState.authenticated(
        AuthSession(userId: 'u-1', email: 'm@example.com'),
      );

      expect(state.isOffline, isFalse);
      expect(state.isAuthenticated, isTrue);
    });

    test('الخروج مش أوفلاين', () {
      const AuthState state = AuthState.unauthenticated();

      expect(state.isAuthenticated, isFalse);
      expect(state.isOffline, isFalse);
    });
  });
}
