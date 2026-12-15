// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
// يرسم شاشة «مرتجع شراء» على main الحالي ببيانات وهمية، عشان الشكل والتدفق
// يتراجعوا بالعين قبل أي دمج:
//
//   flutter test --update-goldens test/manual/purchase_return_render_manual.dart
//
// الـPNG بينزل في test/manual/goldens/.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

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
import 'package:hesabi/features/purchases/domain/entities/supplier_payment.dart';
import 'package:hesabi/features/purchases/presentation/pages/purchase_detail_desktop_layout.dart';
import 'package:hesabi/features/purchases/presentation/pages/purchase_return_form_page.dart';
import 'package:hesabi/features/purchases/presentation/pages/purchases_page.dart';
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

Future<void> _loadFonts() async {
  GoogleFonts.config.allowRuntimeFetching = false;

  final FontLoader cairo = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final File file = File(path);
    if (!file.existsSync()) continue;
    cairo.addFont(
      file.readAsBytes().then(
            (Uint8List bytes) => ByteData.sublistView(bytes),
          ),
    );
  }
  await cairo.load();

  for (final String root in <String>[
    '${Platform.environment['HOME']}/flutter-sdk/flutter',
    '${Platform.environment['HOME']}/flutter-sdk',
    '${Platform.environment['HOME']}/flutter',
  ]) {
    final File icons = File(
      '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (icons.existsSync()) {
      final FontLoader materialIcons = FontLoader('MaterialIcons');
      materialIcons.addFont(
        icons.readAsBytes().then(
              (Uint8List bytes) => ByteData.sublistView(bytes),
            ),
      );
      await materialIcons.load();
      break;
    }
  }
}

Widget _app({Widget? page}) {
  return ProviderScope(
    overrides: <Override>[
      supabaseClientProvider.overrideWithValue(null),
      // الشاشة بتقعد جوه AppShell اللي بيراقب الشبكة؛ في التيست مفيش plugin.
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
        child: page ??
            const PurchaseReturnFormPage(purchaseId: _purchaseId),
      ),
    ),
  );
}

Future<void> _render(
  WidgetTester tester,
  Size size,
  String name, {
  Widget? page,
  bool scrollToBottom = false,
  bool openCardMenu = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(_app(page: page));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));

  if (openCardMenu) {
    final Finder more = find.byIcon(Icons.more_vert).first;
    await tester.tap(more);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  if (scrollToBottom) {
    final Finder scrollable = find.byType(Scrollable).first;
    await tester.drag(scrollable, const Offset(0, -1200));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  await expectLater(
    find.byType(MaterialApp),
    matchesGoldenFile('goldens/$name.png'),
  );
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('مرتجع شراء — موبايل 390×844', (WidgetTester tester) async {
    await _render(tester, const Size(390, 844), 'purchase_return_390x844');
  });

  testWidgets('مرتجع شراء — ويندوز 1366×768', (WidgetTester tester) async {
    await _render(tester, const Size(1366, 768), 'purchase_return_1366x768');
  });

  testWidgets('مرتجع شراء — أسفل الشاشة (الاسترداد والحفظ)', (
    WidgetTester tester,
  ) async {
    await _render(
      tester,
      const Size(390, 844),
      'purchase_return_bottom_390x844',
      scrollToBottom: true,
    );
  });

  testWidgets('قائمة المشتريات — إجراء مرتجع شراء على الفاتورة المؤكدة', (
    WidgetTester tester,
  ) async {
    await _render(
      tester,
      const Size(390, 844),
      'purchases_list_return_action_390x844',
      page: const PurchasesPage(),
    );
  });

  testWidgets('قائمة المشتريات — قائمة الإجراءات مفتوحة', (
    WidgetTester tester,
  ) async {
    await _render(
      tester,
      const Size(390, 844),
      'purchases_list_menu_open_390x844',
      page: const PurchasesPage(),
      openCardMenu: true,
    );
  });

  testWidgets('مرتجع شراء — شريط الحفظ الثابت على 1600×813', (
    WidgetTester tester,
  ) async {
    await _render(
      tester,
      const Size(1600, 813),
      'purchase_return_1600x813',
    );
  });

  testWidgets('فاتورة شراء مؤكدة — زرار مرتجع الشراء في شريط الإجراءات', (
    WidgetTester tester,
  ) async {
    await _render(
      tester,
      const Size(1600, 813),
      'purchase_detail_return_action_1600x813',
      page: Scaffold(
        body: PurchaseDetailDesktopLayout(
        purchase: _purchase,
        supplierName: 'شركة النيل للتجارة',
        items: _items,
        productNames: <String, String>{
          for (final Product p in _products) p.id: p.name,
        },
        unitNames: <String, String>{
          for (final Unit u in _units) u.id: u.name,
        },
        manualPayments: const <SupplierPayment>[],
        totalPaid: 2000,
        remaining: 2800,
        isBusy: false,
        onBack: () {},
        onPrint: () {},
        onEdit: () {},
        onConfirm: () {},
        onCancel: () {},
        onAddPayment: () {},
        onReturn: () {},
        ),
      ),
    );
  });
}
