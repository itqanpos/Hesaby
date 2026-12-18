import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:hesabi/features/sales/domain/repositories/sales_repository.dart';
import 'package:hesabi/features/sales/presentation/dialogs/customer_payment_dialog.dart';

void main() {
  group('رسالة فشل تحصيل العميل', () {
    test('رسالة القاعدة العربية بتوصل للمستخدم زي ما هي', () {
      final CustomerException error = CustomerException(
        type: CustomerFailureType.unknown,
        cause: const PostgrestException(
          message: 'لا يمكن تسجيل دفعة بطريقة البطاقة بدون وردية مفتوحة',
          code: 'P0001',
        ),
      );

      expect(
        customerPaymentErrorMessage(error),
        'تعذّر تسجيل الدفعة: لا يمكن تسجيل دفعة بطريقة البطاقة بدون وردية مفتوحة',
      );
    });

    test('رسالة إنجليزية تقنية مابتتعرضش — بترجع العامة', () {
      final CustomerException error = CustomerException(
        type: CustomerFailureType.unknown,
        cause: const PostgrestException(
          message: 'duplicate key value violates unique constraint',
          code: '23505',
        ),
      );

      expect(
        customerPaymentErrorMessage(error),
        'تعذّر تسجيل الدفعة. يرجى المحاولة مرة أخرى.',
      );
    });

    test('فشل من غير رسالة قاعدة بيفضل على الرسالة العامة', () {
      const CustomerException error =
          CustomerException(type: CustomerFailureType.unknown);

      expect(
        customerPaymentErrorMessage(error),
        'تعذّر تسجيل الدفعة. يرجى المحاولة مرة أخرى.',
      );
    });

    test('نوع معروف بياخد رسالته المفهومة', () {
      const CustomerException error =
          CustomerException(type: CustomerFailureType.shiftRequired);

      expect(
        customerPaymentErrorMessage(error),
        'لا يمكن تسجيل الحركة بدون وردية مفتوحة. افتح وردية ثم أعد المحاولة.',
      );
    });
  });
}
