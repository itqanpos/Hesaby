// رسايل السيرفر اللي بتيجي كنص مش ككود: تأكيد البريد، والتسجيل بحساب جوجل بس.
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:hesabi/features/auth/domain/repositories/auth_repository.dart';

void main() {
  test('Email is not confirmed yet → emailNotConfirmed', () {
    expect(
      classifyAuthServerMessage('Email is not confirmed yet'),
      AuthFailureType.emailNotConfirmed,
    );
    expect(
      classifyAuthServerMessage('postgrest error: EMAIL IS NOT CONFIRMED YET'),
      AuthFailureType.emailNotConfirmed,
    );
  });

  test('company_signup_google_only → googleOnlySignup', () {
    expect(
      classifyAuthServerMessage('company_signup_google_only'),
      AuthFailureType.googleOnlySignup,
    );
  });

  test('رسالة تانية مش بتتصنّف غلط', () {
    expect(classifyAuthServerMessage('relation does not exist'), isNull);
  });
}
