// test/core/telemetry/sale_failure_context_test.dart
//
// فشل البيعة بيتبعت للمراجعة عن بُعد بـSQLSTATE واسم العملية بس. أي بيانات
// عميل (اسم، معرّف، مبلغ) مش مسموح تطلع من هنا.

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:hesabi/core/telemetry/telemetry.dart';

void main() {
  test('a database rejection sends the SQLSTATE and the operation only', () {
    final PostgrestException error = PostgrestException(
      message: 'new row violates check constraint "sales_paid_amount_check"',
      code: '23514',
    );

    final Map<String, Object?> context =
        saleFailureContext(error, operation: 'create_sale_draft');

    expect(context, <String, Object?>{
      'operation': 'create_sale_draft',
      'sqlstate': '23514',
    });
    expect(context.keys, hasLength(2));
  });

  test('an error without a SQLSTATE sends a null one', () {
    final Map<String, Object?> context = saleFailureContext(
      StateError('boom'),
      operation: 'create_sale_draft',
    );
    expect(context['sqlstate'], isNull);
    expect(context['operation'], 'create_sale_draft');
  });

  test('the server message carries the constraint name, not row details', () {
    final PostgrestException error = PostgrestException(
      message: 'new row violates check constraint "x"',
      code: '23514',
    );
    expect(saleFailureServerMessage(error), contains('check constraint'));
    expect(saleFailureServerMessage(StateError('boom')), 'StateError');
  });
}
