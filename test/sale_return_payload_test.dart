// test/sale_return_payload_test.dart
//
// حمولة المرتجع الأوفلاين.
//
// الدالة الحيّة على السيرفر (`create_sale_return_draft`) بتقرا `line_total`
// من البند زي ما هو، فلو الحمولة بعتته ناقص أو غلط المرتجع يتسجل بمبلغ غلط.
// الاختبار بيثبّت الحساب والحقول الاختيارية والتاريخ (العمود `date` مش
// `timestamptz`).

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/sales/domain/sale_return_payload.dart';

void main() {
  group('بند المرتجع', () {
    test('line_total = الكمية × السعر', () {
      final Map<String, Object?> item = saleReturnItemPayload(
        saleItemId: 'si-1',
        productId: 'p-1',
        unitId: 'u-1',
        quantity: 3,
        unitPrice: 12.5,
      );

      expect(item['line_total'], 37.5);
      expect(item['sale_item_id'], 'si-1');
    });

    test('sale_item_id الفاضي بيتشال (مرتجع مستقل)', () {
      final Map<String, Object?> item = saleReturnItemPayload(
        saleItemId: '   ',
        productId: 'p-1',
        unitId: 'u-1',
        quantity: 1,
        unitPrice: 10,
      );

      expect(item.containsKey('sale_item_id'), isFalse);
    });
  });

  group('الحمولة', () {
    test('تاريخ بس من غير وقت', () {
      final Map<String, Object?> payload = saleReturnPayload(
        branchId: 'b-1',
        saleId: 's-1',
        returnDate: DateTime(2027, 1, 2, 21, 30),
        items: <Map<String, Object?>>[],
      );

      expect(payload['return_date'], '2027-01-02');
    });

    test('فاتورة ومرتجع مستقل: sale_id بيتشال', () {
      final Map<String, Object?> payload = saleReturnPayload(
        branchId: 'b-1',
        saleId: null,
        customerId: 'c-1',
        returnDate: DateTime(2027, 1, 2),
        items: <Map<String, Object?>>[],
      );

      expect(payload.containsKey('sale_id'), isFalse);
      expect(payload['customer_id'], 'c-1');
    });

    test('طريقة الاسترداد الفاضية بترجع للافتراضي', () {
      final Map<String, Object?> payload = saleReturnPayload(
        branchId: 'b-1',
        saleId: 's-1',
        returnDate: DateTime(2027, 1, 2),
        items: <Map<String, Object?>>[],
        refundMethod: '  ',
      );

      expect(payload['refund_method'], 'credit_note');
    });

    test('ملاحظات فاضية بتتشال', () {
      final Map<String, Object?> payload = saleReturnPayload(
        branchId: 'b-1',
        saleId: 's-1',
        returnDate: DateTime(2027, 1, 2),
        items: <Map<String, Object?>>[],
        notes: '   ',
      );

      expect(payload.containsKey('notes'), isFalse);
    });

    test('البنود بتوصل زي ما هي', () {
      final Map<String, Object?> payload = saleReturnPayload(
        branchId: 'b-1',
        saleId: 's-1',
        returnDate: DateTime(2027, 1, 2),
        items: <Map<String, Object?>>[
          saleReturnItemPayload(
            productId: 'p-1',
            unitId: 'u-1',
            quantity: 2,
            unitPrice: 15,
          ),
        ],
      );

      final List<Object?> items = payload['items']! as List<Object?>;
      expect(items, hasLength(1));
      expect((items.first! as Map<String, Object?>)['line_total'], 30.0);
    });
  });
}
