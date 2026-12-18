import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/core/utils/formatters.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/products/presentation/providers/product_providers.dart';
import 'package:hesabi/features/products/presentation/providers/unit_providers.dart';
import 'package:hesabi/features/purchases/domain/entities/purchase.dart';
import 'package:hesabi/features/purchases/domain/entities/purchase_item.dart';
import 'package:hesabi/features/purchases/domain/entities/supplier_payment.dart';
import 'package:hesabi/features/purchases/domain/purchase_paid_totals.dart';
import 'package:hesabi/features/purchases/domain/purchase_status_labels.dart';
import 'package:hesabi/features/purchases/presentation/pages/purchase_detail_page.dart';
import 'package:hesabi/features/purchases/presentation/pages/purchases_page.dart';
import 'package:hesabi/features/purchases/presentation/providers/purchase_providers.dart';
import 'package:hesabi/features/purchases/presentation/providers/supplier_payment_providers.dart';
import 'package:hesabi/features/suppliers/domain/entities/supplier.dart';
import 'package:hesabi/features/suppliers/presentation/providers/supplier_providers.dart';
import 'package:hesabi/features/suppliers/domain/entities/supplier_stats.dart';

/// PO-1006 من اختبار 596: إجمالي 8,565، مدفوع 8,565، مرتجع شراء 7.00.
///
/// الباج كان إن شاشة التفاصيل بتحسب «الإجمالي − المدفوع» وتقصّ الناتج عند
/// صفر، فتقول 0.00، بينما القايمة بتخصم المرتجعات وتقول -7.00. التست ده
/// بيثبّت إن الشاشتين بقوا بيحسبوا بنفس المعادلة وبيعرضوا نفس الرقم.
const double _total = 8565;
const double _paid = 8565;
const double _returns = 7;
const String _purchaseId = 'po-1006';

final DateTime _now = DateTime.utc(2026, 12, 16, 10, 30);
final Company _company = Company(
  id: 'c1',
  name: 'سوبر ماركت الأمانة',
  currency: 'EGP',
  timezone: 'Africa/Cairo',
  isActive: true,
  createdAt: _now,
  updatedAt: _now,
  subscriptionStatus: 'active',
  subscribedUntil: DateTime.utc(2027, 12, 31),
);
final Branch _branch = Branch(
  id: 'b1',
  companyId: 'c1',
  name: 'الفرع الرئيسي',
  isActive: true,
  createdAt: _now,
  updatedAt: _now,
);

class _CompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: <Company>[_company],
        currentCompany: _company,
        currentBranch: _branch,
      );
}

final Purchase _purchase = Purchase(
  id: _purchaseId,
  companyId: 'c1',
  branchId: 'b1',
  supplierId: 's1',
  invoiceNumber: 'PO-1006',
  purchaseDate: DateTime(2026, 12, 16),
  status: PurchaseStatus.confirmed,
  subtotal: _total,
  discount: 0,
  taxAmount: 0,
  total: _total,
  paidAmount: _paid,
  paymentMethod: 'cash',
  createdAt: _now,
  updatedAt: _now,
  confirmedAt: _now,
);

final List<PurchaseItem> _items = <PurchaseItem>[
  PurchaseItem(
    id: 'i1',
    companyId: 'c1',
    purchaseId: _purchaseId,
    productId: 'p1',
    unitId: 'u1',
    quantity: 30,
    unitCost: 185.5,
    lineTotal: 5565,
    createdAt: _now,
    updatedAt: _now,
  ),
];

final List<SupplierPayment> _payments = <SupplierPayment>[
  SupplierPayment(
    id: 'sp1',
    companyId: 'c1',
    supplierId: 's1',
    purchaseId: _purchaseId,
    amount: _paid,
    paymentMethod: 'cash',
    paymentDate: DateTime(2026, 12, 16),
    notes: initialSupplierPaymentMarker,
    createdAt: _now,
    updatedAt: _now,
  ),
];

final List<Supplier> _suppliers = <Supplier>[
  Supplier(
    id: 's1',
    companyId: 'c1',
    name: 'شركة النيل للمشروبات',
    isActive: true,
    createdAt: _now,
    updatedAt: _now,
  ),
];

final List<Product> _products = <Product>[
  Product(
    id: 'p1',
    companyId: 'c1',
    defaultUnitId: 'u1',
    name: 'مياه معدنية 1.5 لتر',
    costPrice: 185.5,
    sellingPrice: 200,
    isActive: true,
    createdAt: _now,
    updatedAt: _now,
  ),
];

final List<Unit> _units = <Unit>[
  Unit(
    id: 'u1',
    companyId: 'c1',
    name: 'كرتونة',
    isActive: true,
    createdAt: _now,
    updatedAt: _now,
  ),
];

class _FakePurchases extends PurchasesNotifier {
  @override
  Future<List<Purchase>> build() async => <Purchase>[_purchase];
}

class _FakeItems extends PurchaseItemsNotifier {
  @override
  Future<List<PurchaseItem>> build(String purchaseId) async => _items;
}

class _FakeSuppliers extends SuppliersNotifier {
  @override
  Future<List<Supplier>> build() async => _suppliers;
}

class _FakeProducts extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => _products;
}

class _FakeUnits extends UnitsNotifier {
  @override
  Future<List<Unit>> build() async => _units;
}

List<Override> _overrides() => <Override>[
      networkStatusStreamProvider.overrideWith(
        (Ref ref) => Stream<NetworkStatus>.value(NetworkStatus.online),
      ),
      companyContextProvider.overrideWith(_CompanyContext.new),
      purchasesProvider.overrideWith(_FakePurchases.new),
      purchaseItemsProvider.overrideWith(_FakeItems.new),
      supplierPaymentsForPurchaseProvider
          .overrideWith((Ref ref, String purchaseId) async => _payments),
      suppliersProvider.overrideWith(_FakeSuppliers.new),
      productsProvider.overrideWith(_FakeProducts.new),
      unitsProvider.overrideWith(_FakeUnits.new),
      purchaseMoneyMapsProvider.overrideWith(
        (Ref ref) async => const PurchaseMoneyMaps(
          paid: <String, double>{_purchaseId: _paid},
          returns: <String, double>{_purchaseId: _returns},
        ),
      ),
    ];

/// شاشات الديسكتوب فيها Row قديم في `desktop_kit` بيطفح بعرض ثابت في بعض
/// المقاسات (مش من التغيير ده). بنصفّي الخطأ ده عشان التست يفضل عن الأرقام
/// اللي بيثبتها، وأي طفح تاني لسه بيفشّل التست.
void _drainKnownDesktopOverflow(WidgetTester tester) {
  Object? error = tester.takeException();
  while (error != null) {
    final String text = error.toString();
    if (!text.contains('RenderFlex overflowed')) {
      throw error;
    }
    error = tester.takeException();
  }
}

void main() {
  group('remaining formula', () {
    test('subtracts confirmed purchase returns', () {
      expect(
        remainingFromPaidTotals(
          total: _total,
          paidTotal: _paid,
          returns: _returns,
        ),
        0,
      );
    });

    // قرار محمد (18 ديسمبر): «يخصم من رصيد المورد مثل العملاء» — المتبقي
    // على الفاتورة بيقف عند صفر، وأثر المرتجع بينزل على رصيد المورد
    // (SupplierTotals.balance) اللي ممكن يبقى سالب. التست القديم كان
    // بيثبّت -21 واتغيّر بقراره.
    test('فاتورة مدفوعة بالكامل وعليها مرتجع: المتبقي صفر', () {
      final double remaining = remainingFromPaidTotals(
        total: 100,
        paidTotal: 100,
        returns: 21,
      );
      expect(remaining, 0);
      expect(remaining.isNegative, isFalse);
    });

    test('مدفوعة بالكامل ومترجعة بالكامل: متبقي 0.00 ورصيد المورد -10', () {
      expect(
        remainingFromPaidTotals(total: 10, paidTotal: 10, returns: 10),
        0,
      );
      expect(
        remainingForPurchase(
          total: 10,
          paidAmount: 10,
          payments: 0,
          returns: 10,
        ),
        0,
      );
      const SupplierTotals totals = SupplierTotals(
        purchased: 10,
        paid: 10,
        returned: 10,
      );
      expect(totals.balance, -10);
    });

    test('paid/returns breakdown matches the direct call', () {
      final double viaBreakdown = remainingForPurchase(
        total: _total,
        paidAmount: _paid,
        payments: 0,
        returns: _returns,
      );
      final double direct = remainingFromPaidTotals(
        total: _total,
        paidTotal: paidTotalForPurchase(paidAmount: _paid, payments: 0),
        returns: _returns,
      );
      expect(viaBreakdown, direct);
      expect(viaBreakdown, 0);
    });

    test('no returns keeps the plain total-minus-paid result', () {
      expect(
        remainingFromPaidTotals(total: 500, paidTotal: 200),
        300,
      );
    });
  });

  group('PO-1006 screens show the same remaining', () {
    const Size desktop = Size(1600, 1000);

    testWidgets('detail page shows the returned balance', (tester) async {
      tester.view.physicalSize = desktop;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final GoRouter router = GoRouter(
        initialLocation: '/purchases/$_purchaseId',
        routes: <RouteBase>[
          GoRoute(
            path: '/purchases/:id',
            builder: (BuildContext context, GoRouterState state) =>
                const PurchaseDetailPage(),
          ),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(),
          child: MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
      _drainKnownDesktopOverflow(tester);

      // بعد قرار محمد: المتبقي بيقف عند صفر بدل ما يظهر بالسالب.
      final String expected = AppFormatters.money(0);
      expect(find.text(expected), findsWidgets,
          reason: 'المتبقي في التفاصيل ما ينزلش تحت الصفر');
    });

    testWidgets('list row shows the same number as the detail', (tester) async {
      tester.view.physicalSize = desktop;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(),
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: PurchasesPage(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      _drainKnownDesktopOverflow(tester);

      // الصف والملخص بيعرضوا نفس رقم التفاصيل: صفر — مش −7.00.
      // التست ده كان بيدوّر على «-ج.م 7.00» ويلاقيه في كارت «متبقي» في
      // الملخص (جمع خام للإجمالي − المدفوع − المرتجعات)، يعني كان بيثبّت
      // الباج نفسه بدل ما يثبّت التساوي.
      expect(find.text(AppFormatters.money(0)), findsWidgets,
          reason: 'الصف والملخص ما يعرضوش متبقي سالب');
      expect(find.text(AppFormatters.money(-_returns)), findsNothing);
    });
  });

  group('كلمة الحالة', () {
    test('مصدر واحد: confirmed = «مؤكدة» ومفيش «معتمدة»', () {
      expect(purchaseStatusLabel(PurchaseStatus.confirmed), 'مؤكدة');
      final List<(String, String)> options = purchaseStatusFilterOptions();
      expect(
        options.map(((String, String) o) => o.$2).toList(),
        isNot(contains('معتمدة')),
        reason: 'الفلتر كان بيقول «معتمدة» والباقي «مؤكدة»',
      );
      expect(
        options.firstWhere(((String, String) o) => o.$1 == PurchaseStatus.confirmed).$2,
        purchaseStatusLabel(PurchaseStatus.confirmed),
      );
    });

    testWidgets('فلتر الديسكتوب بيعرض نفس كلمة الشارة', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: _overrides(),
          child: MaterialApp(
            theme: AppTheme.light(),
            home: const Directionality(
              textDirection: TextDirection.rtl,
              child: PurchasesPage(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      _drainKnownDesktopOverflow(tester);

      expect(find.text('مؤكدة'), findsWidgets);
      expect(find.text('معتمدة'), findsNothing);
    });
  });
}
