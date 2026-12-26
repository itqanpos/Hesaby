// «إعادة طباعة الإيصال» من شيت إجراءات نقطة البيع.
//
// الزرار كان بيفتح ديالوج «آخر إيصال» وبعدين TODO: يقفل وميطبعش حاجة. التستات
// دي بتغطي الحالات اللي القرار فيها: مفيش فاتورة، فيه فاتورة والطباعة نجحت،
// والطباعة فشلت (المحرك رجّع false أو رمى).

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/presentation/services/sale_print_actions.dart';

Sale _sale({String id = 'sale-1'}) {
  final DateTime now = DateTime(2026, 12, 26, 11, 30);
  return Sale(
    id: id,
    companyId: 'company-1',
    branchId: 'branch-1',
    saleDate: now,
    status: 'confirmed',
    subtotal: 100,
    discount: 0,
    taxAmount: 0,
    total: 100,
    paidAmount: 100,
    paymentStatus: 'paid',
    createdAt: now,
    updatedAt: now,
  );
}

void main() {
  group('posHasReprintableSale', () {
    test('مفيش فواتير خالص → الزرار مقفول', () {
      expect(posHasReprintableSale(null), isFalse);
      expect(posHasReprintableSale(const <Sale>[]), isFalse);
    });

    test('فيه فاتورة واحدة → الزرار شغال', () {
      expect(posHasReprintableSale(<Sale>[_sale()]), isTrue);
    });
  });

  group('reprintOutcome', () {
    test('مفيش طابعة محفوظة → noPrinter والمحرك مايتنداش', () async {
      bool called = false;
      final PosReprintResult result = await reprintOutcome(
        hasPrinter: false,
        send: () async {
          called = true;
          return true;
        },
      );

      expect(result, PosReprintResult.noPrinter);
      expect(called, isFalse, reason: 'مفيش طابعة يعني مفيش محاولة طباعة');
    });

    test('الطباعة نجحت → printed', () async {
      final PosReprintResult result = await reprintOutcome(
        hasPrinter: true,
        send: () async => true,
      );
      expect(result, PosReprintResult.printed);
    });

    test('المحرك رجّع false → printFailed', () async {
      final PosReprintResult result = await reprintOutcome(
        hasPrinter: true,
        send: () async => false,
      );
      expect(result, PosReprintResult.printFailed);
    });

    test('المحرك رمى استثناء → printFailed من غير ما يطلع للشاشة', () async {
      final PosReprintResult result = await reprintOutcome(
        hasPrinter: true,
        send: () async => throw StateError('printer gone'),
      );
      expect(result, PosReprintResult.printFailed);
    });
  });
}
