// شاشة «مرتجع شراء»: زر التسجيل لازم يكون متاح من غير تمرير، والجسم نفسه
// لازم يتمرر. الاختبار ده بيثبت الاتنين على مقاس 1600×813 اللي المشكلة ظهرت
// عليه.


import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/core/network/supabase_client_provider.dart';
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
import 'package:hesabi/features/purchases/presentation/pages/purchase_return_form_page.dart';
import 'package:hesabi/features/purchases/presentation/providers/purchase_providers.dart';
import 'package:hesabi/features/suppliers/domain/entities/supplier.dart';
import 'package:hesabi/features/suppliers/presentation/providers/supplier_providers.dart';

const String _companyId = 'c1e86976-6aa6-4878-bc82-5dbae0633848';
const String _purchaseId = 'po-1005';

final DateTime _day = DateTime(2026, 12, 10);

final Purchase _purchase = Purchase(
  id: _purchaseId,
  companyId: _companyId,
  branchId: 'b1',
  supplierId: 's1',
  purchaseDate: _day,
  status: PurchaseStatus.confirmed,
  subtotal: 4800,
  discount: 0,
  taxAmount: 0,
  total: 4800,
  paidAmount: 2000,
  invoiceNumber: 'PO-1005',
  createdAt: _day,
  updatedAt: _day,
  confirmedAt: _day,
);

final List<PurchaseItem> _items = <PurchaseItem>[
  PurchaseItem(
    id: 'pi-1',
    companyId: _companyId,
    purchaseId: _purchaseId,
    productId: 'p1',
    unitId: 'u1',
    quantity: 20,
    unitCost: 120,
    lineTotal: 2400,
    createdAt: _day,
    updatedAt: _day,
  ),
  PurchaseItem(
    id: 'pi-2',
    companyId: _companyId,
    purchaseId: _purchaseId,
    productId: 'p2',
    unitId: 'u1',
    quantity: 12,
    unitCost: 100,
    lineTotal: 1200,
    createdAt: _day,
    updatedAt: _day,
  ),
  PurchaseItem(
    id: 'pi-3',
    companyId: _companyId,
    purchaseId: _purchaseId,
    productId: 'p3',
    unitId: 'u2',
    quantity: 8,
    unitCost: 150,
    lineTotal: 1200,
    createdAt: _day,
    updatedAt: _day,
  ),
];

final List<Product> _products = <Product>[
  Product(
    id: 'p1',
    companyId: _companyId,
    name: 'أرز مصري 5 كيلو',
    sku: 'RICE-5',
    defaultUnitId: 'u1',
    costPrice: 120,
    sellingPrice: 145,
    isActive: true,
    createdAt: _day,
    updatedAt: _day,
  ),
  Product(
    id: 'p2',
    companyId: _companyId,
    name: 'سكر ناعم 1 كيلو',
    sku: 'SUG-1',
    defaultUnitId: 'u1',
    costPrice: 100,
    sellingPrice: 118,
    isActive: true,
    createdAt: _day,
    updatedAt: _day,
  ),
  Product(
    id: 'p3',
    companyId: _companyId,
    name: 'زيت عافية 2 لتر',
    sku: 'OIL-2',
    defaultUnitId: 'u2',
    costPrice: 150,
    sellingPrice: 176,
    isActive: true,
    createdAt: _day,
    updatedAt: _day,
  ),
];

final List<Unit> _units = <Unit>[
  Unit(
    id: 'u1',
    companyId: _companyId,
    name: 'كيس',
    symbol: 'كيس',
    isActive: true,
    createdAt: _day,
    updatedAt: _day,
  ),
  Unit(
    id: 'u2',
    companyId: _companyId,
    name: 'زجاجة',
    symbol: 'زج',
    isActive: true,
    createdAt: _day,
    updatedAt: _day,
  ),
];

final List<Supplier> _suppliers = <Supplier>[
  Supplier(
    id: 's1',
    companyId: _companyId,
    name: 'شركة النيل للتجارة',
    phone: '01000000000',
    isActive: true,
    createdAt: _day,
    updatedAt: _day,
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

class _FakeProducts extends ProductsNotifier {
  @override
  Future<List<Product>> build() async => _products;
}

class _FakeUnits extends UnitsNotifier {
  @override
  Future<List<Unit>> build() async => _units;
}

class _FakeSuppliers extends SuppliersNotifier {
  @override
  Future<List<Supplier>> build() async => _suppliers;
}

class _FakeCompanyContext extends CompanyContextNotifier {
  @override
  CompanyContextState build() => CompanyContextState(
        companies: <Company>[
          Company(
            id: _companyId,
            name: 'سوبر ماركت الأمانة',
            currency: 'EGP',
            timezone: 'Africa/Cairo',
            subscriptionStatus: 'active',
            subscribedUntil: DateTime(2027, 12, 31),
            isActive: true,
            createdAt: _day,
            updatedAt: _day,
          ),
        ],
        currentCompany: Company(
          id: _companyId,
          name: 'سوبر ماركت الأمانة',
          currency: 'EGP',
          timezone: 'Africa/Cairo',
          subscriptionStatus: 'active',
          subscribedUntil: DateTime(2027, 12, 31),
          isActive: true,
          createdAt: _day,
          updatedAt: _day,
        ),
        branches: <Branch>[
          Branch(
            id: 'b1',
            companyId: _companyId,
            name: 'الفرع الرئيسي',
            isActive: true,
            createdAt: _day,
            updatedAt: _day,
          ),
        ],
        currentBranch: Branch(
          id: 'b1',
          companyId: _companyId,
          name: 'الفرع الرئيسي',
          isActive: true,
          createdAt: _day,
          updatedAt: _day,
        ),
      );
}


Widget _app() {
  return ProviderScope(
    overrides: <Override>[
      supabaseClientProvider.overrideWithValue(null),
      networkStatusStreamProvider.overrideWith(
        (Ref ref) => Stream<NetworkStatus>.value(NetworkStatus.online),
      ),
      companyContextProvider.overrideWith(_FakeCompanyContext.new),
      purchasesProvider.overrideWith(_FakePurchases.new),
      purchaseItemsProvider.overrideWith(_FakeItems.new),
      purchaseReturnedQuantitiesProvider
          .overrideWith((Ref ref, String id) async => <String, double>{'pi-2': 2}),
      productsProvider.overrideWith(_FakeProducts.new),
      unitsProvider.overrideWith(_FakeUnits.new),
      suppliersProvider.overrideWith(_FakeSuppliers.new),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: const PurchaseReturnFormPage(purchaseId: _purchaseId),
      ),
    ),
  );
}

void main() {
  testWidgets('زر «تسجيل المرتجع» ظاهر من غير تمرير على 1600×813',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1600, 813);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final Finder submit = find.text('تسجيل المرتجع');
    expect(submit, findsOneWidget, reason: 'الزر لازم يكون موجود في الشاشة');

    final Rect rect = tester.getRect(submit);
    expect(rect.bottom, lessThanOrEqualTo(813),
        reason: 'الزر كان عند y≈902 بره الشاشة، فلازم يبقى جواها');
    expect(rect.top, greaterThanOrEqualTo(0));
  });

  testWidgets('جسم الشاشة بيتمرر (scroll offset بيتحرك)', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1600, 813);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    final Finder scrollable = find.byType(Scrollable).first;
    final ScrollableState state = tester.state<ScrollableState>(scrollable);
    expect(state.position.maxScrollExtent, greaterThan(0),
        reason: 'المحتوى أطول من الشاشة، فلازم يكون فيه مدى تمرير');

    await tester.drag(scrollable, const Offset(0, -200));
    await tester.pump();
    expect(state.position.pixels, greaterThan(0),
        reason: 'السحب لأعلى لازم يحرّك المحتوى');
  });
}
