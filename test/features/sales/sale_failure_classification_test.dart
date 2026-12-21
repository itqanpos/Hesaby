// test/features/sales/sale_failure_classification_test.dart
//
// رسالة فشل البيع لازم تقول السبب الحقيقي. أهم حالة هنا: مندوب عهدته مالهاش
// رصيد كفاية — القاعدة بترفض الحركة برسالة "Insufficient custody stock"،
// وكانت بتقع على التصنيف العام لأن النص مش فيه "insufficient stock" ورا بعض.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/sales/data/repositories/sales_repository_impl.dart';
import 'package:hesabi/features/sales/domain/repositories/sales_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  PostgrestException failure(String message, {String? code}) =>
      PostgrestException(message: message, code: code);

  test('عهدة مش كفاية → رسالة «الكمية مش كافية»', () {
    expect(
      classifySalePostgrest(failure(
        'Insufficient custody stock for product 8f2c: available 1, attempted 3',
        code: '23514',
      )),
      SalesFailureType.insufficientStock,
    );
  });

  test('مخزون الفرع مش كفاية زي ما هو', () {
    expect(
      classifySalePostgrest(failure('insufficient stock for product x',
          code: '23514')),
      SalesFailureType.insufficientStock,
    );
  });

  test('فاتورة من غير بنود', () {
    expect(
      classifySalePostgrest(failure('Cannot confirm sale abc without items',
          code: '23514')),
      SalesFailureType.emptySale,
    );
  });

  test('الوردية مطلوبة للكاش', () {
    expect(
      classifySalePostgrest(failure('shift_required')),
      SalesFailureType.shiftRequired,
    );
  });

  test('رقم فاتورة مكرر', () {
    expect(
      classifySalePostgrest(failure('duplicate key', code: '23505')),
      SalesFailureType.invalidResponse,
    );
  });
}
