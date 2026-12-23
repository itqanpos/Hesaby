// test/features/companies/device_error_message_test.dart
//
// نص الخطأ الخام ما يوصلش للمستخدم. اللي بيوصل رسالة عربية مفهومة.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/companies/presentation/widgets/plan_limit_dialog.dart';

void main() {
  test('خطأ صلاحيات القاعدة بيطلع رسالة عربية', () {
    final String message = PlanLimitDialog.messageFor(
      'PostgresException(message: admin only, code: 42501, details: , hint: null)',
    );
    expect(message, contains('مش مسموح'));
    expect(message, contains('جهازك'));
    expect(message, isNot(contains('42501')));
    expect(message, isNot(contains('PostgresException')));
  });

  test('جهاز مش موجود', () {
    final String message = PlanLimitDialog.messageFor(
      'PostgrestException(message: NOT_FOUND: الجهاز مش موجود, code: P0002)',
    );
    expect(message, contains('مش موجود'));
    expect(message, isNot(contains('P0002')));
  });

  test('مشكلة شبكة', () {
    final String message = PlanLimitDialog.messageFor(
      'SocketException: Connection refused',
    );
    expect(message, contains('اتصال'));
  });

  test('أي خطأ تاني ليه رسالة عامة مش نص خام', () {
    final String message = PlanLimitDialog.messageFor(
      'Exception: something exploded at line 42',
    );
    expect(message, contains('مقدرناش'));
    expect(message, isNot(contains('exploded')));
  });
}
