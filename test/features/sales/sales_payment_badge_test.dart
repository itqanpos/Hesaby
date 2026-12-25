// الفاتورة الملغاة مكانت بتظهر «ملغاة» في عمود الحالة و«مدفوعة» في عمود الدفع
// في نفس الصف، لأن القاعدة بتحتفظ بـpayment_status من وقت ما كانت سارية.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/presentation/widgets/sales_payment_badge.dart';
import 'package:hesabi/shared/desktop/desktop_kit.dart';

Sale _sale({
  required String status,
  required String paymentStatus,
  double paidAmount = 250,
}) {
  final DateTime at = DateTime(2026, 12, 14, 18);
  return Sale(
    id: 'sale-1',
    companyId: 'company-1',
    branchId: 'branch-1',
    saleDate: at,
    status: status,
    subtotal: 250,
    discount: 0,
    taxAmount: 0,
    total: 250,
    paidAmount: paidAmount,
    paymentStatus: paymentStatus,
    createdAt: at,
    updatedAt: at,
    invoiceNumber: 'INV-515-1',
    confirmedAt: at,
  );
}

void main() {
  test('الفاتورة الملغاة مكانش ليها شارة «مدفوعة»', () {
    final ({String label, Color foreground, Color background}) badge =
        salesPaymentBadge(_sale(
      status: SaleStatus.cancelled,
      paymentStatus: PaymentStatus.paid,
    ));
    expect(badge.label, '—');
    expect(badge.label, isNot('مدفوعة'));
    expect(badge.foreground, DeskColors.neutral);
  });

  test('السارية بتعرض حالة السداد بتاعتها', () {
    expect(
      salesPaymentBadge(_sale(
        status: SaleStatus.confirmed,
        paymentStatus: PaymentStatus.paid,
      )).label,
      'مدفوعة',
    );
    expect(
      salesPaymentBadge(
        _sale(
          status: SaleStatus.confirmed,
          paymentStatus: PaymentStatus.partial,
          paidAmount: 100,
        ),
        remaining: 150,
      ).label,
      'جزئية',
    );
    expect(
      salesPaymentBadge(
        _sale(
          status: SaleStatus.confirmed,
          paymentStatus: PaymentStatus.unpaid,
          paidAmount: 0,
        ),
        remaining: 250,
      ).label,
      'غير مدفوعة',
    );
  });

  // قبل ما خرائط المدفوعات والمرتجعات توصل، `payment_status` لوحده مش كفاية:
  // فاتورة اترجعت كلها بتفضل `unpaid` في القاعدة، فكان الصف يقول «غير مدفوعة»
  // وبعد ثواني يبقى «مسددة بمرتجع».
  test('الأرقام لسه بتحمّل: «—» بدل حالة سداد مش معروفة', () {
    for (final String status in <String>[
      PaymentStatus.unpaid,
      PaymentStatus.partial,
    ]) {
      expect(
        salesPaymentBadge(_sale(
          status: SaleStatus.confirmed,
          paymentStatus: status,
          paidAmount: status == PaymentStatus.partial ? 100 : 0,
        )).label,
        '—',
        reason: 'حالة $status من غير أرقام مرتجعات',
      );
    }
    // المدفوعة مابتتأثرش: المرتجع مابيرجّعش فاتورة مدفوعة لحالة تانية.
    expect(
      salesPaymentBadge(_sale(
        status: SaleStatus.confirmed,
        paymentStatus: PaymentStatus.paid,
      )).label,
      'مدفوعة',
    );
  });

  // الفاتورة اللي المرتجع غطاها كلها: صافي المستحق صفر، والشارة بتقول كده.
  test('صافي المستحق صفر على فاتورة غير مدفوعة = «مسددة بمرتجع»', () {
    expect(
      salesPaymentBadge(
        _sale(
          status: SaleStatus.confirmed,
          paymentStatus: PaymentStatus.unpaid,
          paidAmount: 0,
        ),
        remaining: 0,
      ).label,
      'مسددة بمرتجع',
    );
  });

  test('المسودة سايبينها «غير مدفوعة»', () {
    expect(
      salesPaymentBadge(_sale(
        status: SaleStatus.draft,
        paymentStatus: PaymentStatus.unpaid,
        paidAmount: 0,
      )).label,
      'غير مدفوعة',
    );
  });
}
