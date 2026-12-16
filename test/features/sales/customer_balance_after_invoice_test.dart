import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/sales/domain/sale_paid_totals.dart';

/// الأرقام من فاتورة الديمو الحقيقية INV-2026-0063:
/// إجمالي الفاتورة 106، رصيد سابق 312، المطلوب 418، المدفوع على الفاتورة
/// (`paid_amount`) 106، والعميل سدّد الـ312 من `customer_payments` فبقى
/// رصيده صفر. الشاشة كانت بتطلّع «الرصيد 312» لأنها كانت بتطرح من الإجمالي.
void main() {
  group('customerBalanceAfterInvoice', () {
    test('رصيد العميل الحالي بيكسب على الـsnapshot', () {
      // snapshot مخزّن غلط (312) ورصيد العميل الحقيقي صفر.
      expect(
        customerBalanceAfterInvoice(
          snapshotNewBalance: 312,
          customerBalance: 0,
          requiredTotal: 418,
          paidAmount: 106,
        ),
        0,
      );
    });

    test('من غير عميل: snapshot الفاتورة', () {
      expect(
        customerBalanceAfterInvoice(
          snapshotNewBalance: 0,
          customerBalance: null,
          requiredTotal: 418,
          paidAmount: 106,
        ),
        0,
      );
    });

    test('من غير عميل ولا snapshot: آخر حل اشتقاق', () {
      final double balance = customerBalanceAfterInvoice(
        snapshotNewBalance: null,
        customerBalance: null,
        requiredTotal: 418,
        paidAmount: 106,
      );
      expect(balance, 312);
    });
  });
}
