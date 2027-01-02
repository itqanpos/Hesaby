// استرجاع الجلسة عند الإقلاع.
//
// إعادة تحميل الصفحة على لينك مباشر = استرجاع جلسة + تجديد توكن. مهلة واحدة
// قصيرة كانت بتحوّل أي بطء إلى `unauthenticated` فيطرد المستخدم لصفحة الدخول
// وهو مسجّل. الاختبار ده بيثبت إن المحاولة بتتكرر، وإن الحكم بـ«مفيش جلسة»
// بيحصل بعد آخر محاولة بس (مش نقعد على التحميل للأبد).

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hesabi/features/auth/domain/entities/auth_session.dart';
import 'package:hesabi/features/auth/domain/usecases/get_current_session.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';

const AuthSession _session =
    AuthSession(userId: 'user-1', email: 'user@example.com');

class _ScriptedGetCurrentSession implements GetCurrentSession {
  _ScriptedGetCurrentSession(this._failuresBeforeSuccess);

  /// كام مرة يفشل قبل ما يرجّع الجلسة. `null` = يفشل دايمًا.
  final int? _failuresBeforeSuccess;
  int calls = 0;

  @override
  Future<AuthSession?> call() async {
    calls++;
    final int? limit = _failuresBeforeSuccess;
    if (limit == null || calls <= limit) {
      throw Exception('boom');
    }
    return _session;
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('محاولة فاشلة واحدة مش بتطلّع المستخدم — بيتجرب تاني وينجح',
      () async {
    final _ScriptedGetCurrentSession useCase = _ScriptedGetCurrentSession(1);
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        getCurrentSessionUseCaseProvider.overrideWithValue(useCase),
      ],
    );
    addTearDown(container.dispose);

    expect(container.read(authProvider).isUnknown, isTrue);

    // محاولة أولى فاشلة + مهلة صغيرة + محاولة تانية ناجحة.
    await Future<void>.delayed(
      kSessionRestoreRetryDelay + const Duration(milliseconds: 400),
    );

    expect(useCase.calls, greaterThanOrEqualTo(2));
    expect(container.read(authProvider).isAuthenticated, isTrue);
  });

  test('لو كل المحاولات فشلت: «مفيش جلسة» بعد آخر محاولة، مش تعليق',
      () async {
    final _ScriptedGetCurrentSession useCase = _ScriptedGetCurrentSession(null);
    final ProviderContainer container = ProviderContainer(
      overrides: <Override>[
        getCurrentSessionUseCaseProvider.overrideWithValue(useCase),
      ],
    );
    addTearDown(container.dispose);

    container.read(authProvider);

    // ٣ محاولات × مهلة صغيرة بينهم.
    await Future<void>.delayed(
      kSessionRestoreRetryDelay * (kSessionRestoreAttempts + 2),
    );

    expect(useCase.calls, kSessionRestoreAttempts);
    expect(container.read(authProvider).isUnauthenticated, isTrue);
    expect(container.read(authProvider).isUnknown, isFalse);
  });
}
