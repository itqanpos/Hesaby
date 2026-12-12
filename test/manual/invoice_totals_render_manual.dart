// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
// Renders the invoice totals card from the shipped widget with frozen-snapshot
// fixtures, so the numbers Mohamed reads on screen can be eyeballed before the
// branch is merged:
//
//   flutter test --update-goldens test/manual/invoice_totals_render_manual.dart
//
// PNGs land in test/manual/goldens/.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/domain/entities/sale_payment.dart';
import 'package:hesabi/features/sales/presentation/pages/sale_detail_page.dart';

const String _companyId = 'c1e86976-6aa6-4878-bc82-5dbae0633848';

Customer _customer() => Customer(
      id: '1',
      companyId: _companyId,
      name: 'أحمد محمود السيد',
      code: 'C-1',
      phone: '01000000001',
      balance: 226.03,
      isActive: true,
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 9),
    );

Sale _sale({
  required String invoiceNumber,
  required double total,
  required double paidAmount,
  double? previousBalance,
  double? totalRequired,
  double? paidAtSale,
  double? newBalance,
  bool frozen = true,
  String? customerId = '1',
}) {
  return Sale(
    id: 'sale-$invoiceNumber',
    companyId: _companyId,
    branchId: 'b1',
    customerId: customerId,
    invoiceNumber: invoiceNumber,
    saleDate: DateTime(2026, 12, 10, 8, 37),
    status: SaleStatus.confirmed,
    subtotal: total,
    discount: 0,
    taxAmount: 0,
    total: total,
    paidAmount: paidAmount,
    paymentStatus: 'paid',
    createdAt: DateTime(2026, 12, 10, 8, 37),
    updatedAt: DateTime(2026, 12, 10, 8, 37),
    previousBalance: previousBalance,
    totalRequired: totalRequired,
    paidAtSale: paidAtSale,
    newBalance: newBalance,
    balanceSnapshotAt: frozen ? DateTime(2026, 12, 10, 8, 37) : null,
  );
}

void main() {
  testWidgets('render invoice totals cards', (WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(430, 1400));
    tester.view.devicePixelRatio = 1.0;

    // Payments come from sale_payments in the app; the card prints «آجل» only
    // when a sale really has none. Every fixture here is a paid sale, so each
    // one carries the payment rows the database holds for it.
    final List<(Sale, List<SalePayment>)> rows = <(Sale, List<SalePayment>)>[
      (
        _sale(
          invoiceNumber: 'INV-2026-0127',
          total: 82.35,
          paidAmount: 82.35,
          previousBalance: 0,
          totalRequired: 82.35,
          paidAtSale: 82.35,
          newBalance: 0,
        ),
        <SalePayment>[const SalePayment(amount: 82.35, method: 'cash')],
      ),
      (
        _sale(
          invoiceNumber: 'INV-2026-0126',
          total: 85.73,
          paidAmount: 85.73,
          previousBalance: 32.35,
          totalRequired: 118.08,
          paidAtSale: 85.73,
          newBalance: 32.35,
        ),
        <SalePayment>[const SalePayment(amount: 85.73, method: 'cash')],
      ),
      (
        _sale(
          invoiceNumber: 'INV-2026-0100',
          total: 82.35,
          paidAmount: 50,
          frozen: false,
        ),
        <SalePayment>[const SalePayment(amount: 50, method: 'cash')],
      ),
      (
        _sale(
          invoiceNumber: 'INV-2026-0128',
          total: 85.73,
          paidAmount: 85.73,
          previousBalance: 0,
          totalRequired: 85.73,
          paidAtSale: 85.73,
          newBalance: 0,
          customerId: null,
        ),
        <SalePayment>[const SalePayment(amount: 85.73, method: 'cash')],
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        debugShowCheckedModeBanner: false,
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            backgroundColor: const Color(0xFFF5F6F8),
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: <Widget>[
                  for (final (Sale sale, List<SalePayment> payments) in rows)
                    ...<Widget>[
                      InvoiceTotalsCard(
                        sale: sale,
                        payments: payments,
                        paymentsAsync: AsyncData<List<SalePayment>>(payments),
                        servedFromCache: false,
                        customer: sale.customerId == null ? null : _customer(),
                      ),
                    const SizedBox(height: 12),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/hesaby_invoice_totals_snapshot.png'),
    );

    final File file =
        File('test/manual/goldens/hesaby_invoice_totals_snapshot.png');
    // ignore: avoid_print
    print('golden: ${file.absolute.path} exists=${file.existsSync()}');
  });
}
