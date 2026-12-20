// الأخطاء اللي كانت بتطلع «حدث خطأ غير متوقع.» لازم تقول السبب.
//
// أهمها تفعيل العهدة: `treasuries.cash_account_id` NOT NULL، والدالة كانت
// بتعمل insert من غيره، فالرسالة الخام كانت null value ... violates not-null
// constraint والمترجم مكانش عارفها فكان بيطلع الرسالة العامة.

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:hesabi/features/custody/data/custody_repository.dart';

void main() {
  test('نقص الحساب النقدي في تفعيل العهدة بيقول السبب', () {
    final String message = translateCustodyError(
      const PostgrestException(
        message: 'null value in column "cash_account_id" of relation '
            '"treasuries" violates not-null constraint',
        code: '23502',
      ),
    );
    expect(message, contains('حساب نقدي'));
    expect(message, isNot('حدث خطأ غير متوقع.'));
  });

  test('تكرار اسم المخزن بيقول السبب', () {
    final String message = translateCustodyError(
      const PostgrestException(
        message: 'duplicate key value violates unique constraint '
            '"warehouses_unique_name_per_company"',
        code: '23505',
      ),
    );
    expect(message, contains('مخزن بنفس الاسم'));
    expect(message, isNot('حدث خطأ غير متوقع.'));
  });

  test('مندوب مش تابع للشركة بيقول السبب', () {
    final String message = translateCustodyError(
      const PostgrestException(
        message: 'sales_rep 1441b09d not found for company b81c68cb',
      ),
    );
    expect(message, contains('مش تابع للشركة'));
  });

  test('الرسائل المعروفة القديمة زي ما هي', () {
    expect(
      translateCustodyError(const PostgrestException(message: 'Permission denied')),
      'لا تملك صلاحية لهذه العملية.',
    );
  });
}
