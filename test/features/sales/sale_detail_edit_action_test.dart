// test/features/sales/sale_detail_edit_action_test.dart
//
// «تعديل» إجراء ثانوي مكانه جوه قائمة ⋮، وهو مسموح للمسودة بس
// (`Sale.canEdit => isDraft`). الاختبار ده بيقفل الحالتين اللي محمد سأل
// عنهم: مسودة يظهر فيها «تعديل»، وفاتورة مدفوعة/مؤكدة مايظهرش فيها.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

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
import 'package:hesabi/shared/widgets/row_actions.dart';

Sale _sale({required String status, required String paymentStatus}) {
  final DateTime at = DateTime(2026, 12, 14, 18);
  final bool draft = status == SaleStatus.draft;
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
    paidAmount: paymentStatus == PaymentStatus.paid ? 250 : 0,
    paymentStatus: paymentStatus,
    createdAt: at,
    updatedAt: at,
    customerId: 'customer-1',
    invoiceNumber: 'INV-2026-0065',
    createdBy: 'user-1',
    confirmedAt: draft ? null : at,
  );
}

Customer _customer() => Customer(
      id: 'customer-1',
      companyId: 'company-1',
      name: 'عميل',
      balance: 0,
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

class _Sales extends SalesNotifier {
  _Sales(this.rows);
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

Future<void> _open(WidgetTester tester, Sale sale) async {
  await tester.binding.setSurfaceSize(const Size(1400, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        salesProvider.overrideWith(() => _Sales(<Sale>[sale])),
        saleByIdProvider.overrideWith((ref, saleId) => Future<Sale>.value(sale)),
        salePaymentsProvider.overrideWith((ref, saleId) async {
          return <SalePayment>[
            if (sale.paymentStatus == PaymentStatus.paid)
              const SalePayment(amount: 250, method: 'cash'),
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
      child: MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(
              width: 382,
              height: 800,
              child: ClipRect(
                child: SaleDetailContent(saleId: 'sale-1', embedded: true),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byType(RowActionsButton));
    await tester.pumpAndSettle();
  }

  testWidgets('مسودة: «تعديل» موجود جوه قائمة ⋮',
      (WidgetTester tester) async {
    final Sale draft = _sale(
      status: SaleStatus.draft,
      paymentStatus: PaymentStatus.unpaid,
    );
    expect(draft.canEdit, isTrue, reason: 'الافتراض: المسودة قابلة للتعديل');

    await _open(tester, draft);
    await openMenu(tester);

    expect(find.text('تعديل'), findsOneWidget);
  });

  testWidgets('فاتورة مدفوعة مؤكدة: «تعديل» مش موجود (مقصود)',
      (WidgetTester tester) async {
    final Sale paid = _sale(
      status: SaleStatus.confirmed,
      paymentStatus: PaymentStatus.paid,
    );
    expect(paid.canEdit, isFalse);

    await _open(tester, paid);
    await openMenu(tester);

    expect(find.text('تعديل'), findsNothing);
    // القائمة نفسها شغالة — فيها طباعة ومشاركة.
    expect(find.text('طباعة'), findsOneWidget);
  });
}
