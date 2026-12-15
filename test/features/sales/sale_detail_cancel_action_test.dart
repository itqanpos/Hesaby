// test/features/sales/sale_detail_cancel_action_test.dart
//
// زرار إلغاء فاتورة البيع لازم يفتح تأكيد الإلغاء — من غير ما نتكل على
// أيقونة صغيرة ممكن تطلع بره حدود البانل (382px) فتبقى مش قابلة للضغط.
// الاختبار بيفتح الشاشة جوّه بانل بعرض 382 وبيدوس «إلغاء» من شريط الأدوات
// وبالأيقونة، وبيتأكد إن الـAlertDialog بيظهر في الحالتين.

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

Sale _confirmedSale() {
  final DateTime at = DateTime(2026, 12, 14, 18);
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
    paidAmount: 250,
    paymentStatus: PaymentStatus.paid,
    createdAt: at,
    updatedAt: at,
    customerId: 'customer-1',
    invoiceNumber: 'INV-515-1',
    createdBy: 'user-1',
    confirmedAt: at,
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
  final List<String> cancelled = <String>[];
  @override
  Future<List<Sale>> build() async => rows;
  @override
  Future<Sale> cancelSale(String saleId) async {
    cancelled.add(saleId);
    return rows.first;
  }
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

/// Opens the invoice detail inside a 382px-wide panel, like the desktop panel.
Future<_Sales> _openInPanel(WidgetTester tester) async {
  final Sale sale = _confirmedSale();
  final _Sales notifier = _Sales(<Sale>[sale]);
  await tester.binding.setSurfaceSize(const Size(1400, 900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        salesProvider.overrideWith(() => notifier),
        saleByIdProvider.overrideWith((ref, saleId) => Future<Sale>.value(sale)),
        salePaymentsProvider.overrideWith((ref, saleId) async {
          return <SalePayment>[const SalePayment(amount: 250, method: 'cash')];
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
              child: ClipRect(
                child: SizedBox(
                  height: 800,
                  child: SaleDetailContent(saleId: 'sale-1', embedded: true),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  return notifier;
}

void main() {
  testWidgets('زرار «إلغاء» في شريط الأدوات بيفتح تأكيد الإلغاء',
      (WidgetTester tester) async {
    await _openInPanel(tester);

    final Finder toolbarCancel = find.byKey(const Key('sale-detail-cancel-action'));
    expect(toolbarCancel, findsOneWidget,
        reason: 'لازم يكون فيه زرار إلغاء واضح في شريط أدوات التفاصيل');

    // الزرار لازم يبقى جوّه حدود البانل عشان يتضغط فعلاً.
    final Rect toolbarBox = tester.getRect(toolbarCancel);
    expect(toolbarBox.right, lessThanOrEqualTo(382.0),
        reason: 'زرار الإلغاء ما يطلعش بره حدود البانل');

    await tester.tap(toolbarCancel);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(AlertDialog), findsOneWidget,
        reason: 'الضغط على «إلغاء» لازم يفتح مربع تأكيد');
  });

  testWidgets('تأكيد الإلغاء بينادي cancelSale على الفاتورة الصح',
      (WidgetTester tester) async {
    final _Sales notifier = await _openInPanel(tester);

    await tester.tap(find.byKey(const Key('sale-detail-cancel-action')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // جوه الـAlertDialog النص ده مرتين: العنوان وزرار التأكيد — الزرار هو الأخير.
    await tester.tap(
      find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.text('إلغاء الفاتورة'),
          )
          .last,
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(notifier.cancelled, <String>['sale-1'],
        reason: 'الإلغاء لازم يوصل للـnotifier بنفس رقم الفاتورة');
  });

  testWidgets('أيقونة الإلغاء في كارت الإجراءات بتفتح التأكيد في بانل 382px',
      (WidgetTester tester) async {
    await _openInPanel(tester);

    final Finder icon = find.byKey(const Key('sale-cancel-action'));
    expect(icon, findsOneWidget);

    final Rect box = tester.getRect(icon);
    expect(box.right, lessThanOrEqualTo(382.0),
        reason: 'الأيقونة ما تطلعش بره حدود البانل وإلا مش هتتضغط');

    await tester.tap(icon);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(AlertDialog), findsOneWidget);
  });
}
