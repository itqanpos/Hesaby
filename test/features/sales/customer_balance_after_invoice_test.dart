import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/sales/domain/sale_paid_totals.dart';

/// الأرقام من فاتورة تجريبية حقيقية (INV-2026-0063، شركة تجريبية):
/// إجمالي الفاتورة 106، رصيد سابق 312، المطلوب 418، المدفوع على الفاتورة
/// (`paid_amount`) 106، والعميل سدّد الـ312 من `customer_payments` فبقى
/// رصيده صفر. الشاشة كانت بتطلّع «الرصيد 312» لأنها كانت بتطرح من الإجمالي.
void main() {
  group('customerBalanceAfterInvoice', () {
    test('snapshot الفاتورة بيكسب على أي حاجة تانية', () {
      expect(
        customerBalanceAfterInvoice(
          snapshotNewBalance: 0,
          customerBalance: 999,
          requiredTotal: 418,
          paidAmount: 106,
        ),
        0,
      );
    });

    test('من غير snapshot: رصيد العميل الفعلي، مش الاشتقاق من paid_amount', () {
      final double balance = customerBalanceAfterInvoice(
        snapshotNewBalance: null,
        customerBalance: 0,
        requiredTotal: 418,
        paidAmount: 106,
      );
      expect(balance, 0);
      expect(balance, isNot(312));
    });

    test('من غير snapshot ولا عميل: آخر حل اشتقاق', () {
      expect(
        customerBalanceAfterInvoice(
          snapshotNewBalance: null,
          customerBalance: null,
          requiredTotal: 418,
          paidAmount: 106,
        ),
        312,
      );
    });
  });
}
