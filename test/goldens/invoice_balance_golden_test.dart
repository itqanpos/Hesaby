// شكل الرصيد في تفاصيل الفاتورة على 390:
//  * «الرصيد الجديد» snapshot زي الإيصال.
//  * تحته «رصيد العميل الحالي بعد المرتجعات» لما يختلف عنه بس.
//  * الرصيد السالب بصيغة «له − X» زي باقي الشاشات.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/domain/entities/sale_payment.dart';
import 'package:hesabi/features/sales/presentation/pages/sale_detail_page.dart';

import 'golden_harness.dart';

Sale _sale({required double newBalance}) {
  final DateTime at = DateTime(2026, 12, 26, 13, 45);
  return Sale(
    id: 'sale-1',
    companyId: 'company-1',
    branchId: 'branch-1',
    saleDate: at,
    status: SaleStatus.confirmed,
    subtotal: 250,
    discount: 0,
    taxAmount: 0,
    total: 250,
    paidAmount: 100,
    paymentStatus: PaymentStatus.partial,
    createdAt: at,
    updatedAt: at,
    customerId: 'customer-1',
    invoiceNumber: 'INV-2026-0163',
    createdBy: 'user-1',
    previousBalance: 0,
    newBalance: newBalance,
    balanceSnapshotAt: at,
  );
}

Customer _customer(double balance) => Customer(
      id: 'customer-1',
      companyId: 'company-1',
      name: 'أحمد عبد الرحمن',
      balance: balance,
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

Future<void> _open(WidgetTester tester, {required Sale sale, required Customer customer}) =>
    pumpGolden(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: InvoiceTotalsCard(
            sale: sale,
            payments: const <SalePayment>[],
            paymentsAsync: const AsyncValue<List<SalePayment>>.data(<SalePayment>[]),
            servedFromCache: false,
            customer: customer,
          ),
        ),
      ),
      overrides: <Override>[],
    );

void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('فاتورة عادية — الرصيد الحالي زي الـsnapshot فالسطر مخفي', (WidgetTester tester) async {
    await _open(tester, sale: _sale(newBalance: 150), customer: _customer(150));
    // الشاشة بتعرض الرصيد الحالي بس — مفيش «الرصيد الجديد» المتجمّد.
    expect(find.text('رصيد العميل الحالي'), findsOneWidget);
    expect(find.textContaining('عليه'), findsOneWidget);
    expect(find.text('الرصيد الجديد'), findsNothing);
    expect(find.text('المتبقي على الفاتورة'), findsNothing);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/invoice_balance_normal_390.png'),
    );
  });

  testWidgets('فاتورة اتغيرت بعدها مرتجع — السطر بيظهر', (WidgetTester tester) async {
    await _open(tester, sale: _sale(newBalance: 150), customer: _customer(90));
    expect(find.text('رصيد العميل الحالي'), findsOneWidget);
    expect(find.textContaining('90.00'), findsOneWidget);
    expect(find.text('الرصيد الجديد'), findsNothing);
    expect(find.text('المتبقي على الفاتورة'), findsNothing);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/invoice_balance_after_return_390.png'),
    );
  });

  testWidgets('رصيد لصالح العميل — «له −» مش «عليه»', (WidgetTester tester) async {
    await _open(tester, sale: _sale(newBalance: 150), customer: _customer(-40));
    expect(find.textContaining('له'), findsOneWidget);
    expect(find.text('رصيد العميل الحالي'), findsOneWidget);
  });
}
