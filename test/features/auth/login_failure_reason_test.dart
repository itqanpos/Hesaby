// test/features/auth/login_failure_reason_test.dart
//
// كود سبب فشل الدخول اللي بيتسجل في log_login_failure: قصير، snake_case،
// وواحد لكل نوع فشل، عشان لوحة المراجعة تقدر تجمّع عليه.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/auth/domain/repositories/auth_repository.dart';

void main() {
  test('every failure type has its own short code', () {
    const Map<AuthFailureType, String> expected = <AuthFailureType, String>{
      AuthFailureType.invalidCredentials: 'invalid_credentials',
      AuthFailureType.emailNotConfirmed: 'email_not_confirmed',
      AuthFailureType.userNotFound: 'user_not_found',
      AuthFailureType.tooManyRequests: 'too_many_requests',
      AuthFailureType.weakPassword: 'weak_password',
      AuthFailureType.emailAlreadyInUse: 'email_already_in_use',
      AuthFailureType.network: 'network',
      AuthFailureType.serverError: 'server_error',
      AuthFailureType.googleOnlySignup: 'google_only_signup',
      AuthFailureType.unknown: 'unknown',
    };

    for (final AuthFailureType type in AuthFailureType.values) {
      expect(expected.containsKey(type), isTrue, reason: 'type $type');
      expect(loginFailureReason(type), expected[type], reason: 'type $type');
      expect(loginFailureReason(type).contains(' '), isFalse);
    }
  });
}
