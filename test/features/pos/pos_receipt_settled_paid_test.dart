import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/domain/receipt_balance.dart';

void main() {
  group('pos receipt paid amount', () {
    test('prints what was collected, not what the customer handed over', () {
      // INV-2026-0125: فاتورة 610، العميل سلّم 1,000، ورجع له 390 باقي.
      expect(
        settledPaidAmount(tendered: 1000, changeDue: 390),
        610,
      );
    });

    test('no change given: the two are the same', () {
      expect(settledPaidAmount(tendered: 610, changeDue: 0), 610);
    });

    test('balance line keeps the invoice snapshot', () {
      // الرصيد الجديد = snapshot الفاتورة، من غير أي خصم: الـ390 كان باقي
      // مرتجع للعميل، مش دفعة على رصيده القديم.
      final ReceiptBalance balance = receiptBalanceFor(
        hasCustomer: true,
        confirmedSale: null,
        cartCustomerBalance: 655,
        saleTotal: 610,
        settledAmount: 610,
        balancePaidInThisSale: 0,
      );
      expect(balance.newBalance, 655);
    });
  });
}
