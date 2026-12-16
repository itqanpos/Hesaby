import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';

/// INV-2026-0057 على الديمو: فاتورة 32.00 مدفوعة بالكامل وعليها مرتجع مؤكد
/// بإشعار دائن 32.00. المتبقي المستندي = 0، والصافي = −32 (دائن للعميل).
Sale _sale({required double total, required double paid}) => Sale(
      id: 'sale-0057',
      companyId: 'company-1',
      branchId: '',
      saleDate: DateTime(2026, 12, 16, 9, 10),
      status: 'confirmed',
      subtotal: total,
      discount: 0,
      taxAmount: 0,
      total: total,
      paidAmount: paid,
      paymentStatus: 'paid',
      createdAt: DateTime(2026, 12, 16, 9, 10),
      updatedAt: DateTime(2026, 12, 16, 9, 10),
    );

void main() {
  test('إشعار دائن أكبر من المدفوع = رصيد دائن للعميل مش متبقي سالب', () {
    final Sale sale = _sale(total: 32, paid: 32);

    // من غير مرتجع: الفاتورة مقفولة ومفيش دائن.
    const SalesMoneyMaps noReturn = SalesMoneyMaps(
      paid: <String, double>{'sale-0057': 32},
      returns: <String, double>{},
    );
    expect(noReturn.remainingFor(sale), 0);
    expect(noReturn.creditFor(sale), 0);

    // مرتجع 32 بإشعار دائن على فاتورة مدفوعة 32: العميل ليه 32 عندنا.
    const SalesMoneyMaps withCredit = SalesMoneyMaps(
      paid: <String, double>{'sale-0057': 32},
      returns: <String, double>{'sale-0057': 32},
    );
    expect(withCredit.remainingFor(sale), -32);
    expect(withCredit.creditFor(sale), 32);
  });
}
