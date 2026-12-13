// test/features/sales/sale_detail_payment_states_test.dart
//
// الشاشة كانت بتعرض «آجل» في تلات حالات مختلفة: مفيش سطور دفع، الطلب لسه
// شغال، والطلب فشل. والتحذير «أرقام الرصيد مش محفوظة» كان بيطلع كمان لما
// الفاتورة جاية من نسخة محفوظة على الجهاز — يعني بيقول للمستخدم إن السيرفر
// مفيهوش أرقام وهو عنده.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/domain/entities/sale_payment.dart';
import 'package:hesabi/features/sales/presentation/pages/sale_detail_page.dart';

Sale _sale({bool withSnapshot = false}) {
  final DateTime at = DateTime(2026, 12, 12, 18);
  return Sale(
    id: 'sale-1',
    companyId: 'company-1',
    branchId: 'branch-1',
    saleDate: at,
    status: SaleStatus.confirmed,
    subtotal: 100,
    discount: 0,
    taxAmount: 0,
    total: 100,
    paidAmount: 100,
    paymentStatus: PaymentStatus.paid,
    createdAt: at,
    updatedAt: at,
    customerId: 'customer-1',
    previousBalance: withSnapshot ? 50 : null,
    totalRequired: withSnapshot ? 150 : null,
    newBalance: withSnapshot ? 50 : null,
    balanceSnapshotAt: withSnapshot ? at : null,
  );
}

Customer _customer() => Customer(
      id: 'customer-1',
      companyId: 'company-1',
      name: 'عميل',
      balance: 50,
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

Widget _wrap(Widget child) => ProviderScope(
      child: MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child))),
    );

void main() {
  testWidgets('a loading payment read is not shown as credit',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(InvoiceTotalsCard(
      sale: _sale(withSnapshot: true),
      payments: const <SalePayment>[],
      paymentsAsync: const AsyncLoading<List<SalePayment>>(),
      servedFromCache: false,
      customer: _customer(),
    )));

    expect(find.text('جارٍ التحميل…'), findsOneWidget);
  });

  testWidgets('a failed payment read says so instead of claiming credit',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(InvoiceTotalsCard(
      sale: _sale(withSnapshot: true),
      payments: const <SalePayment>[],
      paymentsAsync: AsyncError<List<SalePayment>>(
        Exception('network'),
        StackTrace.empty,
      ),
      servedFromCache: false,
      customer: _customer(),
    )));

    expect(find.text('تعذّر تحميل تفاصيل الدفع'), findsOneWidget);
  });

  testWidgets('a cached row without a snapshot is not reported as unsaved',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(InvoiceTotalsCard(
      sale: _sale(),
      payments: const <SalePayment>[],
      paymentsAsync: const AsyncData<List<SalePayment>>(<SalePayment>[]),
      servedFromCache: true,
      customer: _customer(),
    )));

    expect(find.textContaining('نسخة محفوظة'), findsOneWidget);
  });

  testWidgets('paid money with no recorded tender is not shown as credit',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(InvoiceTotalsCard(
      sale: _sale(withSnapshot: true),
      payments: const <SalePayment>[],
      paymentsAsync: const AsyncData<List<SalePayment>>(<SalePayment>[]),
      servedFromCache: false,
      customer: _customer(),
    )));

    expect(find.text('طريقة الدفع غير مسجّلة'), findsOneWidget);
  });

  group('which row the details screen shows', () {
    test('the freshly read invoice wins over a cached list row', () {
      final Sale cached = _sale();
      final Sale fresh = _sale(withSnapshot: true);

      final Sale? shown = resolveDisplayedSale(
        fresh: fresh,
        list: <Sale>[cached],
        saleId: fresh.id,
      );

      expect(shown, same(fresh));
      expect(shown!.hasBalanceSnapshot, isTrue,
          reason: 'الصف الطازج هو اللي بيحدد إن الـsnapshot موجود');
    });

    test('the list is used only while the fresh read has no value', () {
      final Sale cached = _sale();

      expect(
        resolveDisplayedSale(
          fresh: null,
          list: <Sale>[cached],
          saleId: cached.id,
        ),
        same(cached),
      );
    });

    test('no row anywhere yields null, not a made-up invoice', () {
      expect(
        resolveDisplayedSale(
          fresh: null,
          list: const <Sale>[],
          saleId: 'missing',
        ),
        isNull,
      );
    });
  });
}
