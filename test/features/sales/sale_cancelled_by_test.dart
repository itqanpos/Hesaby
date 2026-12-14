// test/features/sales/sale_cancelled_by_test.dart
//
// إلغاء الفاتورة بقى مسجّل: القاعدة بتختم `cancelled_by` من `auth.uid()`،
// والشاشة بتقول «ألغاها: <الاسم>». الاختبارات دي بتفتح شاشة تفاصيل الفاتورة
// الحقيقية على فاتورة ملغاة، وبتتأكد من السطر ومن إنه ما بيظهرش لما الإلغاء
// اتعمل من غير مستخدم مسجّل (SQL Editor) — بدل ما نقول «غير معروف».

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
import 'package:hesabi/features/sales/data/models/sale_models.dart';
import 'package:hesabi/features/sales/data/models/sale_return_model.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/domain/entities/sale_payment.dart';
import 'package:hesabi/features/sales/domain/entities/sale_return.dart';
import 'package:hesabi/features/sales/presentation/pages/sale_detail_page.dart';
import 'package:hesabi/features/sales/presentation/providers/customers_live_provider.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';
import 'package:hesabi/features/sales/presentation/seller_names.dart';

const String _cancelledByUserId = 'user-9';
const String _cancelledByName = 'محمد السنباطي';

Sale _sale({required bool withCanceller}) {
  final DateTime at = DateTime(2026, 12, 12, 18);
  return Sale(
    id: 'sale-1',
    companyId: 'company-1',
    branchId: 'branch-1',
    saleDate: at,
    status: SaleStatus.cancelled,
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
    createdBy: 'user-1',
    cancelledAt: at,
    cancelledBy: withCanceller ? _cancelledByUserId : null,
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

Future<void> _openCancelledInvoice(
  WidgetTester tester, {
  required bool withCanceller,
}) async {
  final Sale sale = _sale(withCanceller: withCanceller);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        salesProvider.overrideWith(() => _Sales(<Sale>[sale])),
        saleByIdProvider.overrideWith((ref, saleId) => Future<Sale>.value(sale)),
        salePaymentsProvider.overrideWith((ref, saleId) async {
          return <SalePayment>[const SalePayment(amount: 100, method: 'cash')];
        }),
        saleItemsProvider.overrideWith(_Items.new),
        customersProvider.overrideWith(_Customers.new),
        productsProvider.overrideWith(_Products.new),
        unitsProvider.overrideWith(_Units.new),
        authProvider.overrideWith(_Auth.new),
        companyContextProvider.overrideWith(_CompanyContext.new),
        saleSellerNamesProvider.overrideWithValue(
          const <String, String>{_cancelledByUserId: _cancelledByName},
        ),
        notificationsLiveProvider.overrideWithValue(null),
        customersLiveProvider.overrideWithValue(null),
      ],
      child: const MaterialApp(home: SaleDetailPage(saleId: 'sale-1')),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  testWidgets('الفاتورة الملغاة بتقول مين لغاها', (WidgetTester tester) async {
    await _openCancelledInvoice(tester, withCanceller: true);

    expect(
      find.textContaining('ألغاها: $_cancelledByName'),
      findsOneWidget,
      reason: 'الاسم لازم يظهر على الفاتورة الملغاة',
    );
  });

  testWidgets('إلغاء من غير مستخدم مسجّل ما بيعرضش سطر «ألغاها»',
      (WidgetTester tester) async {
    await _openCancelledInvoice(tester, withCanceller: false);

    expect(find.textContaining('ألغاها'), findsNothing);
    expect(find.textContaining('غير معروف'), findsNothing);
  });

  test('الفاتورة بتقرا cancelled_by وتحتفظ بيه في الـentity', () {
    final SaleModel model = SaleModel.fromMap(<String, dynamic>{
      'id': 'sale-1',
      'company_id': 'company-1',
      'branch_id': 'branch-1',
      'customer_id': null,
      'invoice_number': 'INV-1',
      'sale_date': '2026-12-12T18:00:00Z',
      'status': SaleStatus.cancelled,
      'subtotal': 100,
      'discount': 0,
      'tax_amount': 0,
      'total': 100,
      'paid_amount': 100,
      'payment_status': PaymentStatus.paid,
      'notes': null,
      'created_by': 'user-1',
      'confirmed_at': '2026-12-12T18:00:00Z',
      'cancelled_at': '2026-12-12T19:00:00Z',
      'cancelled_by': _cancelledByUserId,
      'created_at': '2026-12-12T18:00:00Z',
      'updated_at': '2026-12-12T19:00:00Z',
    });

    expect(model.cancelledBy, _cancelledByUserId);
    expect(model.toEntity().cancelledBy, _cancelledByUserId);
  });

  test('صف قديم من غير العمود (كاش) بيقرا null مش بيقع', () {
    final SaleModel model = SaleModel.fromMap(<String, dynamic>{
      'id': 'sale-1',
      'company_id': 'company-1',
      'branch_id': 'branch-1',
      'customer_id': null,
      'invoice_number': 'INV-1',
      'sale_date': '2026-12-12T18:00:00Z',
      'status': SaleStatus.cancelled,
      'subtotal': 100,
      'discount': 0,
      'tax_amount': 0,
      'total': 100,
      'paid_amount': 100,
      'payment_status': PaymentStatus.paid,
      'notes': null,
      'created_by': 'user-1',
      'confirmed_at': null,
      'cancelled_at': '2026-12-12T19:00:00Z',
      'created_at': '2026-12-12T18:00:00Z',
      'updated_at': '2026-12-12T19:00:00Z',
    });

    expect(model.cancelledBy, isNull);
  });

  test('المرتجع كمان بيقرا cancelled_by', () {
    final SaleReturnModel model = SaleReturnModel.fromMap(<String, dynamic>{
      'id': 'return-1',
      'company_id': 'company-1',
      'branch_id': 'branch-1',
      'sale_id': 'sale-1',
      'customer_id': null,
      'return_number': 'RET-1',
      'return_date': '2026-12-12',
      'status': ReturnStatus.cancelled,
      'subtotal': 50,
      'discount': 0,
      'tax_amount': 0,
      'total': 50,
      'refund_method': RefundMethod.cash,
      'notes': null,
      'created_by': 'user-1',
      'confirmed_at': '2026-12-12T18:00:00Z',
      'cancelled_at': '2026-12-12T19:00:00Z',
      'cancelled_by': _cancelledByUserId,
      'created_at': '2026-12-12T18:00:00Z',
      'updated_at': '2026-12-12T19:00:00Z',
    });

    expect(model.cancelledBy, _cancelledByUserId);
    expect(model.toEntity().cancelledBy, _cancelledByUserId);
  });
}
