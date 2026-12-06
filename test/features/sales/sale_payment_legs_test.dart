// test/features/sales/sale_payment_legs_test.dart

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/sales/data/sale_rpc_capability.dart';
import 'package:hesabi/features/sales/domain/entities/sale_payment.dart';
import 'package:hesabi/features/sales/domain/sale_payment_legs.dart';

void main() {
  group('buildSalePaymentsPayload', () {
    test('keeps the amount and the method of every leg', () {
      final List<Map<String, dynamic>> payload = buildSalePaymentsPayload(
        const <SalePayment>[
          SalePayment(amount: 60, method: 'cash'),
          SalePayment(amount: 40, method: 'card'),
        ],
      );

      expect(payload, hasLength(2));
      expect(payload.first['amount'], 60.0);
      expect(payload.first['payment_method'], 'cash');
      expect(payload.last['amount'], 40.0);
      expect(payload.last['payment_method'], 'card');
    });

    test('drops the legs the payment table would reject', () {
      // sale_payments has check (amount > 0). A zero leg means "nothing paid",
      // not a payment method, and sending it would fail the whole invoice.
      final List<Map<String, dynamic>> payload = buildSalePaymentsPayload(
        const <SalePayment>[
          SalePayment(amount: 0, method: 'cash'),
          SalePayment(amount: -5, method: 'card'),
          SalePayment(amount: 25, method: 'instapay'),
        ],
      );

      expect(payload, hasLength(1));
      expect(payload.single['payment_method'], 'instapay');
    });

    test('rounds to the scale the payment table stores', () {
      // amount is numeric(14,2): a leg with more decimals is stored rounded,
      // so the sum sent as paid_amount has to round the same way or the two
      // disagree by a piaster.
      final List<Map<String, dynamic>> payload = buildSalePaymentsPayload(
        const <SalePayment>[SalePayment(amount: 12.3456, method: 'cash')],
      );

      expect(payload.single['amount'], 12.35);
    });

    test('is empty when there is nothing to pay', () {
      expect(buildSalePaymentsPayload(const <SalePayment>[]), isEmpty);
    });
  });

  group('salePaidAmount', () {
    test('is the sum of the legs when there are any', () {
      expect(
        salePaidAmount(
          payments: const <SalePayment>[
            SalePayment(amount: 33.33, method: 'cash'),
            SalePayment(amount: 33.33, method: 'card'),
            SalePayment(amount: 33.34, method: 'bank_transfer'),
          ],
          fallback: 0,
        ),
        100,
      );
    });

    test('keeps the caller amount when there are no legs', () {
      expect(
        salePaidAmount(payments: const <SalePayment>[], fallback: 75.5),
        75.5,
      );
    });

    test('falls back when every leg was dropped', () {
      expect(
        salePaidAmount(
          payments: const <SalePayment>[SalePayment(amount: 0, method: 'cash')],
          fallback: 12,
        ),
        12,
      );
    });

    test('leaves no double residue in the total', () {
      // 0.1 + 0.2 is 0.30000000000000004 in double arithmetic, and the database
      // would store the difference as a real amount.
      expect(
        salePaidAmount(
          payments: const <SalePayment>[
            SalePayment(amount: 0.1, method: 'cash'),
            SalePayment(amount: 0.2, method: 'card'),
          ],
          fallback: 0,
        ),
        0.3,
      );
    });
  });

  group('isMissingRpcCapability', () {
    test('recognises the code PostgREST returns for an unknown function', () {
      expect(isMissingRpcCapability(code: 'PGRST202'), isTrue);
    });

    test('recognises the message PostgREST returns', () {
      expect(
        isMissingRpcCapability(
          message: 'Could not find the function '
              'public.create_sale_draft(p_company_id, p_items, p_payments) '
              'in the schema cache',
        ),
        isTrue,
      );
    });

    test('recognises the Postgres wording for a missing function', () {
      expect(
        isMissingRpcCapability(
          code: '42883',
          message: 'function update_sale_draft(uuid, jsonb) does not exist',
        ),
        isTrue,
      );
    });

    test('leaves a real failure alone', () {
      // A rejected invoice is not a missing migration: falling back would write
      // the sale twice.
      expect(
        isMissingRpcCapability(
          code: '23514',
          message: 'new row for relation "sales" violates check constraint '
              '"sales_paid_amount_not_exceeding_total"',
        ),
        isFalse,
      );
      expect(
        isMissingRpcCapability(
          code: '42501',
          message: 'permission denied for function create_sale_draft',
        ),
        isFalse,
      );
      expect(isMissingRpcCapability(), isFalse);
    });
  });
}
