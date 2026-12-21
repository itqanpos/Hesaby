// test/features/custody/custody_error_message_test.dart
//
// رسالة خطأ العهدة لازم تقول نوع المشكلة، مش «حدث خطأ غير متوقع».
// النص الخام بيفضل في اللوج؛ اللي بيوصل للمستخدم عربي مفهوم.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/custody/data/custody_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('not null بيقول بيانات ناقصة', () {
    expect(
      translateCustodyError(
        const PostgrestException(message: 'null value in column "x"', code: '23502'),
      ),
      contains('بيانات ناقصة'),
    );
  });

  test('unique من غير نص معروف بيقول مكرر', () {
    expect(
      translateCustodyError(
        const PostgrestException(message: 'unique violation elsewhere', code: '23505'),
      ),
      contains('مكرر'),
    );
  });

  test('unique بتاع اسم المخزن بيفضل برسالته الأخص', () {
    expect(
      translateCustodyError(
        const PostgrestException(
            message: 'duplicate key value violates unique constraint', code: '23505'),
      ),
      contains('بنفس الاسم'),
    );
  });

  test('foreign key بيقول مرجع ناقص', () {
    expect(
      translateCustodyError(
        const PostgrestException(message: 'fk violation', code: '23503'),
      ),
      contains('مربوطة'),
    );
  });

  test('check بيقول قيمة مرفوضة', () {
    expect(
      translateCustodyError(
        const PostgrestException(message: 'check violation', code: '23514'),
      ),
      contains('مرفوضة'),
    );
  });

  test('نص معروف بيفضل يغلب الكود', () {
    expect(
      translateCustodyError(
        const PostgrestException(
          message: 'null value in column "cash_account_id" violates not-null constraint',
          code: '23502',
        ),
      ),
      contains('حساب نقدي'),
    );
  });

  test('خطأ مالوش كود لسه بيرجع النص العام', () {
    expect(
      translateCustodyError(StateError('boom')),
      'حدث خطأ غير متوقع.',
    );
  });
}
