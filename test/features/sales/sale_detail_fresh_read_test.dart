// test/features/sales/sale_detail_fresh_read_test.dart
//
// اختبار تكاملي للشاشة نفسها (مش للكارت): بيفتح صفحة تفاصيل الفاتورة على صف
// قديم جاي من الكاش — زي ما بيحصل بعد البيع مباشرة لما القايمة تكون لسه
// متحدّثتش — وبيتأكد إن:
//   1. الشاشة بتطلب الفاتورة من السيرفر (getSale) لما تتفتح.
//   2. اللي بيتعرض هو الصف الطازج: الـsnapshot والدفعة الكاش.
//   3. الكارت مابيقولش «آجل» ولا «مفيش snapshot» على بيانات موجودة.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/utils/formatters.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/notifications/presentation/providers/notifications_live_provider.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/products/presentation/providers/product_providers.dart';
import 'package:hesabi/features/products/presentation/providers/unit_providers.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/domain/entities/sale_payment.dart';
import 'package:hesabi/features/sales/presentation/pages/sale_detail_page.dart';
import 'package:hesabi/features/sales/presentation/providers/customers_live_provider.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';
import 'package:hesabi/features/sales/presentation/seller_names.dart';

Sale _sale({required bool withSnapshot}) {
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
    invoiceNumber: 'INV-TEST-1',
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

class _StaleSales extends SalesNotifier {
  _StaleSales(this.rows);
  final List<Sale> rows;
  @override
  Future<List<Sale>> build() async => rows;
}

class _Customers extends CustomersNotifier {
  @override
  Future<List<Customer>> build() async => <Customer>[_customer()];
}

class _Products extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => const <Product>[];
}

class _Units extends UnitsNotifier {
  @override
  Future<List<Unit>> build() async => const <Unit>[];
}

class _Items extends SaleItemsNotifier {
  @override
  Future<List<SaleItem>> build(String saleId) async => const <SaleItem>[];
}

class _Auth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

class _CompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => const CompanyContextState(
        status: CompanyContextStatus.ready,
      );
}

void main() {
  testWidgets('opening the invoice re-reads it and shows the fresh figures',
      (WidgetTester tester) async {
    final List<String> requested = <String>[];
    final Sale stale = _sale(withSnapshot: false);
    final Sale fresh = _sale(withSnapshot: true);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          salesProvider.overrideWith(() => _StaleSales(<Sale>[stale])),
          saleByIdProvider.overrideWith((ref, saleId) {
            requested.add(saleId);
            return Future<Sale>.value(fresh);
          }),
          salePaymentsProvider.overrideWith((ref, saleId) async {
            return <SalePayment>[
              const SalePayment(amount: 100, method: 'cash'),
            ];
          }),
          saleItemsProvider.overrideWith(_Items.new),
          customersProvider.overrideWith(_Customers.new),
          productsProvider.overrideWith(_Products.new),
          unitsProvider.overrideWith(_Units.new),
          authProvider.overrideWith(_Auth.new),
          companyContextProvider.overrideWith(_CompanyContext.new),
          saleSellerNamesProvider.overrideWithValue(const <String, String>{}),
          notificationsLiveProvider.overrideWithValue(null),
          customersLiveProvider.overrideWithValue(null),
        ],
        child: const MaterialApp(
          home: SaleDetailPage(saleId: 'sale-1'),
        ),
      ),
    );

    await tester.pump(); // first frame
    await tester.pump(const Duration(milliseconds: 100));

    expect(requested, contains('sale-1'),
        reason: 'الشاشة لازم تطلب الفاتورة من السيرفر لما تتفتح');
    expect(find.text('طريقة الدفع غير مسجّلة'), findsNothing);
    expect(find.textContaining('نسخة محفوظة'), findsNothing);

    // الأرقام المعروضة جاية من الصف الطازج: المطلوب 150 والرصيد الجديد 50.
    expect(find.text(AppFormatters.money(150)), findsWidgets,
        reason: 'المطلوب من الـsnapshot الطازج');
    expect(find.text(AppFormatters.money(50)), findsWidgets,
        reason: 'الرصيد الجديد من الـsnapshot الطازج');
  });
}
