import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/domain/pos_payment_legs.dart';

void main() {
  group('buildPosPaymentLegs', () {
    test('10 نقدي + 22 بطاقة على فاتورة 32 → رجلين', () {
      final legs = buildPosPaymentLegs(
        entries: const <PosPaymentInput>[
          PosPaymentInput(method: 'cash', amount: 10),
          PosPaymentInput(method: 'card', amount: 22),
        ],
        appliedToSale: 32,
        cashShiftId: 'shift-1',
      );
      expect(legs.length, 2);
      expect(legs[0]['payment_method'], 'cash');
      expect(legs[0]['amount'], 10);
      expect(legs[0]['shift_id'], 'shift-1');
      expect(legs[1]['payment_method'], 'card');
      expect(legs[1]['amount'], 22);
      expect(legs[1].containsKey('shift_id'), isFalse);
    });

    test('الرجل الأخيرة بتاخد الباقي لما المبلغ أكبر من المكتوب', () {
      final legs = buildPosPaymentLegs(
        entries: const <PosPaymentInput>[
          PosPaymentInput(method: 'cash', amount: 10),
          PosPaymentInput(method: 'card', amount: 999),
        ],
        appliedToSale: 32,
      );
      expect(legs.length, 2);
      expect(legs[1]['amount'], 22);
    });

    test('المبلغ المحصّل أقل من مجموع الأرجل → بتتقص', () {
      final legs = buildPosPaymentLegs(
        entries: const <PosPaymentInput>[
          PosPaymentInput(method: 'cash', amount: 10),
          PosPaymentInput(method: 'card', amount: 22),
        ],
        appliedToSale: 15,
      );
      expect(legs.length, 2);
      expect(legs[0]['amount'], 10);
      expect(legs[1]['amount'], 5);
    });

    test('رجل بصفر بتتشال', () {
      final legs = buildPosPaymentLegs(
        entries: const <PosPaymentInput>[
          PosPaymentInput(method: 'cash', amount: 0),
          PosPaymentInput(method: 'card', amount: 32),
        ],
        appliedToSale: 32,
      );
      expect(legs.length, 1);
      expect(legs.single['payment_method'], 'card');
    });

    test('من غير أرجل → فاضي (والـreplay بيرجع للطريقة الواحدة)', () {
      expect(
        buildPosPaymentLegs(
          entries: const <PosPaymentInput>[],
          appliedToSale: 32,
        ),
        isEmpty,
      );
    });
  });
}
