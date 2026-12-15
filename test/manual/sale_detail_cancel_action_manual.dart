// Manual render harness — NOT named *_test.dart, so CI never runs it.
//   flutter test --update-goldens test/manual/sale_detail_cancel_action_manual.dart
// بيرندر تفاصيل فاتورة بيع مؤكدة جوّه بانل الديسكتوب (382px) بعد ما زرار
// «إلغاء» بقى ظاهر في شريط الأدوات، وبرقم فاتورة طويل عشان نتأكد إن العنوان
// بينتهي بـ«…» والأزرار ما بتتقصّش بره البانل.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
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

const String _companyId = 'company-1';
final DateTime _day = DateTime(2026, 12, 14, 16, 10);

Future<void> _loadFonts() async {
  final FontLoader loader = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final ByteData data = await rootBundle.load(path);
    loader.addFont(Future<ByteData>.value(data));
  }
  await loader.load();

  final Uint8List iconBytes = File(
    '/home/sandbox/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ).readAsBytesSync();
  final FontLoader icons = FontLoader('MaterialIcons');
  icons.addFont(Future<ByteData>.value(ByteData.view(iconBytes.buffer)));
  await icons.load();
}

Sale _confirmedSale() => Sale(
      id: 'sale-1',
      companyId: _companyId,
      branchId: 'branch-1',
      saleDate: _day,
      status: SaleStatus.confirmed,
      subtotal: 320,
      discount: 0,
      taxAmount: 0,
      total: 320,
      paidAmount: 200,
      paymentStatus: PaymentStatus.partial,
      createdAt: _day,
      updatedAt: _day,
      customerId: 'customer-1',
      invoiceNumber: 'INV-2026-000515',
      createdBy: 'user-1',
      confirmedAt: _day,
    );

Customer _customer() => Customer(
      id: 'customer-1',
      companyId: _companyId,
      name: 'عميل نقدي',
      balance: 0,
      isActive: true,
      createdAt: _day,
      updatedAt: _day,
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
  Future<List<Product>> build() async => <Product>[
        Product(
          id: 'p1',
          companyId: _companyId,
          name: 'أرز مصري 5 كيلو',
          sku: 'RICE-5',
          defaultUnitId: 'u1',
          costPrice: 120,
          sellingPrice: 160,
          isActive: true,
          createdAt: _day,
          updatedAt: _day,
        ),
      ];
}

class _Units extends UnitsNotifier {
  @override
  Future<List<Unit>> build() async => <Unit>[
        Unit(
          id: 'u1',
          companyId: _companyId,
          name: 'كيس',
          symbol: 'كيس',
          isActive: true,
          createdAt: _day,
          updatedAt: _day,
        ),
      ];
}

class _Items extends SaleItemsNotifier {
  @override
  Future<List<SaleItem>> build(String saleId) async => <SaleItem>[
        SaleItem(
          id: 'item-1',
          companyId: _companyId,
          saleId: saleId,
          productId: 'p1',
          unitId: 'u1',
          quantity: 2,
          unitPrice: 160,
          lineTotal: 320,
          createdAt: _day,
          updatedAt: _day,
        ),
      ];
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
  testWidgets('render sale detail cancel action in the desktop panel', (
    WidgetTester tester,
  ) async {
    await _loadFonts();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity_status'),
      (MethodCall call) async => null,
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'),
      (MethodCall call) async => 'wifi',
    );
    tester.view.physicalSize = const Size(382 * 2, 760 * 2);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final Sale sale = _confirmedSale();

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          salesProvider.overrideWith(() => _Sales(<Sale>[sale])),
          saleByIdProvider.overrideWith(
            (ref, saleId) => Future<Sale>.value(sale),
          ),
          salePaymentsProvider.overrideWith((ref, saleId) async {
            return <SalePayment>[const SalePayment(amount: 200, method: 'cash')];
          }),
          saleItemsProvider.overrideWith(_Items.new),
          customersProvider.overrideWith(_Customers.new),
          productsProvider.overrideWith(_Products.new),
          unitsProvider.overrideWith(_Units.new),
          authProvider.overrideWith(_Auth.new),
          companyContextProvider.overrideWith(_CompanyContext.new),
          saleSellerNamesProvider.overrideWithValue(
            const <String, String>{'user-1': 'أحمد مصطفي'},
          ),
          notificationsLiveProvider.overrideWithValue(null),
          customersLiveProvider.overrideWithValue(null),
        ],
        child: MaterialApp(
          theme: ThemeData(fontFamily: 'Cairo'),
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar', 'EG'),
          supportedLocales: const <Locale>[Locale('ar', 'EG')],
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              backgroundColor: Color(0xFFF3F6F5),
              body: Padding(
                padding: EdgeInsets.all(12),
                child: ClipRRect(
                  borderRadius: BorderRadius.all(Radius.circular(12)),
                  child: SaleDetailContent(saleId: 'sale-1', embedded: true),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/sale-detail-cancel-panel-382x760.png'),
    );

    // وبعد الضغط: مربع التأكيد نفسه.
    await tester.tap(find.byKey(const Key('sale-detail-cancel-action')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/sale-detail-cancel-dialog-382x760.png'),
    );
  });

  testWidgets('render sale detail cancel action on a phone', (
    WidgetTester tester,
  ) async {
    await _loadFonts();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity_status'),
      (MethodCall call) async => null,
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'),
      (MethodCall call) async => 'wifi',
    );
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final Sale sale = _confirmedSale();

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          salesProvider.overrideWith(() => _Sales(<Sale>[sale])),
          saleByIdProvider.overrideWith(
            (ref, saleId) => Future<Sale>.value(sale),
          ),
          salePaymentsProvider.overrideWith((ref, saleId) async {
            return <SalePayment>[const SalePayment(amount: 200, method: 'cash')];
          }),
          saleItemsProvider.overrideWith(_Items.new),
          customersProvider.overrideWith(_Customers.new),
          productsProvider.overrideWith(_Products.new),
          unitsProvider.overrideWith(_Units.new),
          authProvider.overrideWith(_Auth.new),
          companyContextProvider.overrideWith(_CompanyContext.new),
          saleSellerNamesProvider.overrideWithValue(
            const <String, String>{'user-1': 'أحمد مصطفي'},
          ),
          notificationsLiveProvider.overrideWithValue(null),
          customersLiveProvider.overrideWithValue(null),
        ],
        child: MaterialApp(
          theme: ThemeData(fontFamily: 'Cairo'),
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar', 'EG'),
          supportedLocales: const <Locale>[Locale('ar', 'EG')],
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: SaleDetailPage(saleId: 'sale-1'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/sale-detail-cancel-phone-390x844.png'),
    );
  });
}
