// Manual render harness — NOT named *_test.dart, so CI never runs it.
//   flutter test test/manual/windows_tables_preview_manual.dart
//
// لقطات 1366×768 لشاشات الويندوز اللي اتوحّد شكل جداولها مع جدول الموبايل:
// تقييم المخزون · المخزون · المنتجات · تفاصيل الجرد · سجل الحركات · العهود.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/network/network_status_provider.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';
import 'package:hesabi/features/custody/domain/entities/custody_dashboard.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/custody/domain/entities/custody_ledger_entry.dart';
import 'package:hesabi/features/custody/domain/entities/stock_item.dart';
import 'package:hesabi/features/custody/presentation/pages/rep_custody_detail_page.dart';

import 'package:hesabi/features/custody/presentation/pages/custody_page.dart';
import 'package:hesabi/features/custody/presentation/providers/custody_providers.dart';
import 'package:hesabi/features/inventory/domain/entities/inventory_balance.dart';
import 'package:hesabi/features/inventory/domain/entities/stock_count.dart';
import 'package:hesabi/features/inventory/domain/entities/stock_movement.dart';
import 'package:hesabi/features/inventory/presentation/pages/inventory_desktop_layout.dart';
import 'package:hesabi/features/inventory/presentation/pages/stock_count_session_detail_desktop_layout.dart';
import 'package:hesabi/features/inventory/presentation/pages/stock_movements_desktop_layout.dart';
import 'package:hesabi/features/products/domain/entities/product.dart';
import 'package:hesabi/features/products/domain/repositories/product_repository.dart';
import 'package:hesabi/features/products/presentation/pages/products_desktop_layout.dart';
import 'package:hesabi/features/products/presentation/providers/product_providers.dart';
import 'package:hesabi/features/reports/domain/entities/inventory_reports.dart';
import 'package:hesabi/features/reports/presentation/pages/stock_valuation_page.dart';
import 'package:hesabi/features/reports/presentation/providers/reports_providers.dart';
import 'package:hesabi/shared/layouts/app_shell.dart';

final DateTime _t = DateTime(2026, 12, 24, 21, 40);

class _PreviewAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.unauthenticated();
}

class _FakeCtx extends CompanyContextNotifier {
  @override
  CompanyContextState build() => const CompanyContextState();
}

class _FakeValuation extends StockValuationNotifier {
  @override
  Future<StockValuationReport> build() async => _valuation();
}

class _FakeCustodyReps extends CustodyRepsNotifier {
  @override
  Future<List<CustodyRepSummary>> build() async => const <CustodyRepSummary>[
        CustodyRepSummary(
          salesRepId: 'r1',
          userId: 'u1',
          fullName: 'محمد عبد الله',
          repType: 'custody',
          isProvisioned: true,
          cashBalance: 2380,
          totalStockQty: 18,
          distinctProducts: 3,
        ),
        CustodyRepSummary(
          salesRepId: 'r2',
          userId: 'u2',
          fullName: 'أحمد سمير',
          repType: 'custody',
          isProvisioned: true,
          cashBalance: 0,
          totalStockQty: 42,
          distinctProducts: 6,
        ),
        CustodyRepSummary(
          salesRepId: 'r3',
          userId: 'u3',
          fullName: 'سيد إبراهيم',
          repType: 'custody',
          isProvisioned: true,
          cashBalance: 990,
          totalStockQty: 7,
          distinctProducts: 2,
        ),
      ];
}

Future<void> _loadFonts() async {
  final FontLoader cairo = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    cairo.addFont(
      File(path).readAsBytes().then(ByteData.sublistView),
    );
  }
  await cairo.load();
  final FontLoader icons = FontLoader('MaterialIcons')
    ..addFont(
      File('build/unit_test_assets/fonts/MaterialIcons-Regular.otf')
          .readAsBytes()
          .then(ByteData.sublistView),
    );
  await icons.load();
}

Widget _frame(Widget body) {
  return MaterialApp(
    locale: const Locale('ar'),
    supportedLocales: const <Locale>[Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    home: body,
  );
}

Widget _shell(Widget body) => AppShell(
      hideAppBar: true,
      constrainContentWidth: false,
      applyHorizontalPadding: false,
      body: body,
    );

Future<void> _pump(WidgetTester tester, Widget child) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1366, 768);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.runAsync(_loadFonts);
  await tester.pumpWidget(child);
  await tester.pumpAndSettle();
}

Future<void> _shoot(WidgetTester tester, GlobalKey key, String path) async {
  expect(tester.takeException(), isNull);
  await tester.runAsync(() async {
    final RenderRepaintBoundary boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final ui.Image image = await boundary.toImage();
    final ByteData? bytes =
        await image.toByteData(format: ui.ImageByteFormat.png);
    await File(path).writeAsBytes(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

// ---------------------------------------------------------------------------
// بيانات تجريبية
// ---------------------------------------------------------------------------

typedef _Row = ({String name, String category, double qty, double cost, double price});

const List<_Row> _catalog = <_Row>[
  (name: 'زيت عافية 1 لتر', category: 'زيوت', qty: 18, cost: 62.5, price: 74.0),
  (name: 'سكر الأسرة 1 كجم', category: 'بقالة', qty: 40, cost: 33.0, price: 39.5),
  (name: 'أرز مصري 1 كجم', category: 'بقالة', qty: 12, cost: 28.0, price: 34.0),
  (name: 'شاي العروسة 250 جم', category: 'مشروبات', qty: 6, cost: 41.0, price: 49.0),
  (name: 'نسكافيه جولد 100 جم', category: 'مشروبات', qty: 0, cost: 148.0, price: 176.0),
  (name: 'جبنة رومي كجم', category: 'ألبان', qty: 3, cost: 210.0, price: 249.0),
  (name: 'لبن جهينة 1 لتر', category: 'ألبان', qty: 24, cost: 32.5, price: 38.0),
  (name: 'مكرونة إيطاليانو 400 جم', category: 'بقالة', qty: 55, cost: 12.75, price: 16.0),
  (name: 'صابون سافو 6 قطع', category: 'منظفات', qty: 9, cost: 58.0, price: 69.0),
  (name: 'كلوركس 1 لتر', category: 'منظفات', qty: 0, cost: 27.0, price: 33.5),
  (name: 'بسكوت شاي 3 قطع', category: 'بسكويت', qty: 31, cost: 14.0, price: 18.0),
  (name: 'عصير جهينة برتقال 1 لتر', category: 'مشروبات', qty: 14, cost: 19.5, price: 24.0),
];

List<Product> _products() => <Product>[
      for (int i = 0; i < _catalog.length; i++)
        Product(
          id: 'p${i + 1}',
          companyId: 'c1',
          defaultUnitId: 'u1',
          name: _catalog[i].name,
          costPrice: _catalog[i].cost,
          sellingPrice: _catalog[i].price,
          isActive: i != 4,
          categoryId: 'cat${i % 4}',
          sku: i.isEven ? 'SKU-${1000 + i}' : null,
          createdAt: _t,
          updatedAt: _t,
        ),
    ];

List<InventoryBalance> _balances() => <InventoryBalance>[
      for (int i = 0; i < _catalog.length; i++)
        InventoryBalance(
          id: 'b${i + 1}',
          companyId: 'c1',
          branchId: 'br1',
          productId: 'p${i + 1}',
          quantityOnHand: _catalog[i].qty,
          averageCost: _catalog[i].cost,
          lastMovementAt: _t.subtract(Duration(hours: i + 1)),
          createdAt: _t,
          updatedAt: _t,
        ),
    ];

StockValuationReport _valuation() {
  double total = 0;
  final List<StockValuationItem> items = <StockValuationItem>[];
  for (int i = 0; i < _catalog.length; i++) {
    final double qty = _catalog[i].qty;
    final double cost = _catalog[i].cost;
    final double custody = i % 3 == 0 ? (qty * 0.2).roundToDouble() : 0;
    total += qty * cost;
    items.add(
      StockValuationItem(
        productId: 'p${i + 1}',
        productName: _catalog[i].name,
        quantityOnHand: qty,
        warehouseQty: qty - custody,
        custodyQty: custody,
        averageCost: cost,
        totalValue: qty * cost,
        unitName: 'قطعة',
      ),
    );
  }
  return StockValuationReport(
    items: items,
    totalValue: total,
    totalQuantity: 262,
  );
}

void main() {
  testWidgets('stock valuation 1366', (WidgetTester tester) async {
    final GlobalKey key = GlobalKey();
    await _pump(
      tester,
      RepaintBoundary(
        key: key,
        child: ProviderScope(
          overrides: <Override>[
            authProvider.overrideWith(_PreviewAuth.new),
            networkStatusStreamProvider
                .overrideWith((Ref ref) => const Stream<NetworkStatus>.empty()),
            stockValuationProvider.overrideWith(_FakeValuation.new),
          ],
          child: _frame(const StockValuationPage()),
        ),
      ),
    );
    await _shoot(tester, key, '/downloads/win-stock-valuation-1366.png');
  });

  testWidgets('inventory 1366', (WidgetTester tester) async {
    final GlobalKey key = GlobalKey();
    final List<Product> products = _products();
    await _pump(
      tester,
      RepaintBoundary(
        key: key,
        child: ProviderScope(
          overrides: <Override>[
            authProvider.overrideWith(_PreviewAuth.new),
            networkStatusStreamProvider
                .overrideWith((Ref ref) => const Stream<NetworkStatus>.empty()),
          ],
          child: _frame(
            _shell(
              InventoryDesktopLayout(
                branchName: 'الفرع الرئيسي',
                balances: _balances(),
                productsById: <String, Product>{
                  for (final Product p in products) p.id: p,
                },
                unitNames: const <String, String>{'u1': 'قطعة'},
                categoryNames: const <String, String>{
                  'cat0': 'زيوت',
                  'cat1': 'بقالة',
                  'cat2': 'مشروبات',
                  'cat3': 'ألبان',
                },
                splitById: <String, StockValuationItem>{
                  for (final StockValuationItem i in _valuation().items)
                    i.productId: i,
                },
                canAdjust: true,
                onRefresh: () async {},
                onMovements: (String? id) {},
                onTransfer: () {},
                onQuote: () {},
                onStockCount: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await _shoot(tester, key, '/downloads/win-inventory-1366.png');
  });

  testWidgets('products 1366', (WidgetTester tester) async {
    final GlobalKey key = GlobalKey();
    await _pump(
      tester,
      RepaintBoundary(
        key: key,
        child: ProviderScope(
          overrides: <Override>[
            authProvider.overrideWith(_PreviewAuth.new),
            networkStatusStreamProvider
                .overrideWith((Ref ref) => const Stream<NetworkStatus>.empty()),
          ],
          child: _frame(
            _shell(
              ProductsDesktopLayout(
                products: _products(),
                counts: const ProductCounts(total: 12, active: 11, inactive: 1),
                filter: const ProductsFilter(),
                categories: const <({String id, String name})>[
                  (id: 'cat0', name: 'زيوت'),
                  (id: 'cat1', name: 'بقالة'),
                  (id: 'cat2', name: 'مشروبات'),
                  (id: 'cat3', name: 'ألبان'),
                ],
                unitNames: const <String, String>{'u1': 'قطعة'},
                hasMore: false,
                isLoadingMore: false,
                onSearch: (String q) {},
                onCategory: (String? id) {},
                onStatus: (bool? active) {},
                onSort: (ProductSortField field, bool asc) {},
                onRefresh: () async {},
                onLoadMore: () async {},
                onAdd: () {},
                onEdit: (Product p) {},
                onUnits: (Product p) {},
                onToggleActive: (Product p) {},
                onDelete: (Product p) {},
              ),
            ),
          ),
        ),
      ),
    );
    await _shoot(tester, key, '/downloads/win-products-1366.png');
  });

  testWidgets('stock count detail 1366', (WidgetTester tester) async {
    final GlobalKey key = GlobalKey();
    final StockCountSession session = StockCountSession(
      id: 's1',
      companyId: 'c1',
      branchId: 'br1',
      status: StockCountStatus.draft,
      startedAt: _t,
      itemCount: _catalog.length,
      countedItemCount: 8,
      varianceItemCount: 3,
    );
    final List<StockCountItem> items = <StockCountItem>[
      for (int i = 0; i < _catalog.length; i++)
        StockCountItem(
          id: 'i${i + 1}',
          companyId: 'c1',
          sessionId: 's1',
          productId: 'p${i + 1}',
          expectedQuantity: _catalog[i].qty,
          actualQuantity: i < 8 ? _catalog[i].qty + (i % 3 == 0 ? -2 : 0) : null,
          productName: _catalog[i].name,
          unitName: 'قطعة',
        ),
    ];
    await _pump(
      tester,
      RepaintBoundary(
        key: key,
        child: ProviderScope(
          overrides: <Override>[
            authProvider.overrideWith(_PreviewAuth.new),
            networkStatusStreamProvider
                .overrideWith((Ref ref) => const Stream<NetworkStatus>.empty()),
          ],
          child: _frame(
            _shell(
              StockCountSessionDetailDesktopLayout(
                session: session,
                items: items,
                onRefresh: () async {},
                onEdit: (StockCountItem i) {},
                onConfirm: () {},
                onCancel: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await _shoot(tester, key, '/downloads/win-stock-count-1366.png');
  });

  testWidgets('stock movements 1366', (WidgetTester tester) async {
    final GlobalKey key = GlobalKey();
    final List<Product> products = _products();
    final List<StockMovement> movements = <StockMovement>[
      for (int i = 0; i < 14; i++)
        StockMovement(
          id: 'm${i + 1}',
          companyId: 'c1',
          branchId: 'br1',
          productId: 'p${(i % _catalog.length) + 1}',
          movementType: i % 3 == 0
              ? StockMovementType.saleOut
              : (i % 3 == 1
                  ? StockMovementType.purchaseIn
                  : StockMovementType.adjustmentOut),
          quantity: i % 3 == 1 ? 12 : -3,
          unitCost: _catalog[i % _catalog.length].cost,
          createdAt: _t.subtract(Duration(hours: i * 3)),
        ),
    ];
    await _pump(
      tester,
      RepaintBoundary(
        key: key,
        child: ProviderScope(
          overrides: <Override>[
            authProvider.overrideWith(_PreviewAuth.new),
            networkStatusStreamProvider
                .overrideWith((Ref ref) => const Stream<NetworkStatus>.empty()),
          ],
          child: _frame(
            _shell(
              StockMovementsDesktopLayout(
                branchName: 'الفرع الرئيسي',
                movements: movements,
                productsById: <String, Product>{
                  for (final Product p in products) p.id: p,
                },
                onRefresh: () async {},
                onBack: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await _shoot(tester, key, '/downloads/win-stock-movements-1366.png');
  });

  testWidgets('custody 1366', (WidgetTester tester) async {
    final GlobalKey key = GlobalKey();
    await _pump(
      tester,
      RepaintBoundary(
        key: key,
        child: ProviderScope(
          overrides: <Override>[
            authProvider.overrideWith(_PreviewAuth.new),
            networkStatusStreamProvider
                .overrideWith((Ref ref) => const Stream<NetworkStatus>.empty()),
            custodyRepsProvider.overrideWith(_FakeCustodyReps.new),
            mainTreasuryBalanceProvider.overrideWith((Ref ref) async => 48250.0),
          ],
          child: _frame(_shell(const CustodyPage())),
        ),
      ),
    );
    await _shoot(tester, key, '/downloads/win-custody-1366.png');
  });

  testWidgets('rep custody detail 1366', (WidgetTester tester) async {
    final GlobalKey key = GlobalKey();
    const CustodyRepSummary rep = CustodyRepSummary(
      salesRepId: 'r1',
      userId: 'u1',
      fullName: 'محمد عبد الله',
      repType: 'custody',
      warehouseId: 'w1',
      isProvisioned: true,
      cashBalance: 2380,
      totalStockQty: 18,
      distinctProducts: 3,
    );
    await _pump(
      tester,
      RepaintBoundary(
        key: key,
        child: ProviderScope(
          overrides: <Override>[
            authProvider.overrideWith(_PreviewAuth.new),
            networkStatusStreamProvider
                .overrideWith((Ref ref) => const Stream<NetworkStatus>.empty()),
            companyContextProvider.overrideWith(_FakeCtx.new),
            custodyRepsProvider.overrideWith(_FakeCustodyReps.new),
            stockValuationProvider.overrideWith(_FakeValuation.new),
            custodyRepLedgerProvider.overrideWith(
              (Ref ref, String id) async => <CustodyLedgerEntry>[
                CustodyLedgerEntry(
                  id: 'l1',
                  transactionDate: _t,
                  direction: 'in',
                  amount: 4200,
                  sourceType: 'custody_transfer_in',
                ),
                CustodyLedgerEntry(
                  id: 'l2',
                  transactionDate: _t.subtract(const Duration(days: 1)),
                  direction: 'out',
                  amount: 1250,
                  sourceType: 'customer_payment',
                ),
                CustodyLedgerEntry(
                  id: 'l3',
                  transactionDate: _t.subtract(const Duration(days: 2)),
                  direction: 'in',
                  amount: 570,
                  sourceType: 'opening',
                ),
              ],
            ),
            warehouseStockProvider.overrideWith(
              (Ref ref, String id) async => const <WarehouseStockItem>[
                WarehouseStockItem(
                  productId: 'p1',
                  productName: 'زيت عافية 1 لتر',
                  unitName: 'زجاجة',
                  quantityOnHand: 12,
                ),
                WarehouseStockItem(
                  productId: 'p2',
                  productName: 'سكر الأسرة 1 كجم',
                  unitName: 'كيس',
                  quantityOnHand: 4,
                ),
                WarehouseStockItem(
                  productId: 'p3',
                  productName: 'لبن جهينة 1 لتر',
                  unitName: 'علبة',
                  quantityOnHand: 2,
                ),
              ],
            ),
          ],
          // الصفحة عندها Scaffold/AppBar بتاعها، فمش بتتحط جوه AppShell.
          child: _frame(const RepCustodyDetailPage(rep: rep)),
        ),
      ),
    );
    await _shoot(tester, key, '/downloads/win-rep-custody-1366.png');
  });
}
