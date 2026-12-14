// Manual render harness — NOT named *_test.dart, so CI never runs it.
//   flutter test --update-goldens test/manual/cancelled_invoice_render_manual.dart
// بيرندر شاشة تفاصيل فاتورة ملغاة على 390×844، وفيها سطر «ألغاها: <الاسم>»
// ووقت الإلغاء — الشكل اللي محمد طلبه في قراره على إلغاء الفاتورة.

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

Sale _cancelledSale() {
  final DateTime at = DateTime(2026, 12, 14, 17, 40);
  return Sale(
    id: 'sale-1',
    companyId: 'company-1',
    branchId: 'branch-1',
    saleDate: DateTime(2026, 12, 14, 16, 10),
    status: SaleStatus.cancelled,
    subtotal: 320,
    discount: 0,
    taxAmount: 0,
    total: 320,
    paidAmount: 320,
    paymentStatus: PaymentStatus.paid,
    createdAt: DateTime(2026, 12, 14, 16, 10),
    updatedAt: at,
    customerId: 'customer-1',
    invoiceNumber: 'INV-0104',
    createdBy: 'user-1',
    cancelledAt: at,
    cancelledBy: 'user-9',
  );
}

Customer _customer() => Customer(
      id: 'customer-1',
      companyId: 'company-1',
      name: 'عميل نقدي',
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
  Future<List<SaleItem>> build(String saleId) async => <SaleItem>[
        SaleItem(
          id: 'item-1',
          companyId: 'company-1',
          saleId: 'sale-1',
          productId: 'product-1',
          unitId: 'unit-1',
          quantity: 2,
          unitPrice: 160,
          lineTotal: 320,
          createdAt: DateTime(2026, 12, 14, 16, 10),
          updatedAt: DateTime(2026, 12, 14, 16, 10),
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
  testWidgets('render a cancelled invoice with who cancelled it', (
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

    final Sale sale = _cancelledSale();

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          salesProvider.overrideWith(() => _Sales(<Sale>[sale])),
          saleByIdProvider.overrideWith(
            (ref, saleId) => Future<Sale>.value(sale),
          ),
          salePaymentsProvider.overrideWith((ref, saleId) async {
            return <SalePayment>[const SalePayment(amount: 320, method: 'cash')];
          }),
          saleItemsProvider.overrideWith(_Items.new),
          customersProvider.overrideWith(_Customers.new),
          productsProvider.overrideWith(_Products.new),
          unitsProvider.overrideWith(_Units.new),
          authProvider.overrideWith(_Auth.new),
          companyContextProvider.overrideWith(_CompanyContext.new),
          saleSellerNamesProvider.overrideWithValue(
            const <String, String>{
              'user-1': 'أحمد مصطفي',
              'user-9': 'محمد السنباطي',
            },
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
      matchesGoldenFile('/downloads/cancelled-invoice-390x844.png'),
    );
  });
}
