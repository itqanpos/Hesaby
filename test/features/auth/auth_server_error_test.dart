// test/features/auth/auth_server_error_test.dart
//
// 500 من signIn معناها خدمة المصادقة نفسها وقعت (زي فشل استعلام الـschema
// وقت محاولة دخول حساب محظور). التطبيق لازم يميّزها عن خطأ بيانات المستخدم،
// ويعرض رسالة عامة بدل «البيانات غلط» أو «حسابك موقوف» من غير دليل.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/auth/data/repositories/auth_repository_impl.dart';

void main() {
  group('isAuthServerError', () {
    test('5xx is treated as a server error', () {
      for (final String status in <String>['500', '501', '502', '503', '599']) {
        expect(isAuthServerError(statusCode: status), isTrue, reason: status);
      }
    });

    test('client errors and unknown statuses are not server errors', () {
      for (final String status in <String>[
        '400',
        '401',
        '403',
        '404',
        '422',
        '429',
        '0',
      ]) {
        expect(isAuthServerError(statusCode: status), isFalse, reason: status);
      }
      expect(isAuthServerError(statusCode: null), isFalse);
      expect(isAuthServerError(statusCode: 'not-a-number'), isFalse);
    });
  });
}
