// Manual render harness — NOT named *_test.dart, so CI never runs it.
//   flutter test test/manual/sale_snapshot_render_manual.dart
//
// الأرقام من وصف الـCTO للصف الحقيقي INV-2026-5356 (مش قراءة مباشرة من
// القاعدة): إجمالي الفاتورة 95.00، الرصيد السابق 603.00، المطلوب 698.00،
// المدفوع 698.00، الرصيد الجديد 0.00. الهارنس بيبني كائن Sale بالأرقام دي
// عشان يرندر الشكل — مش بيسحب الصف من القاعدة.
//   1) شاشة تفاصيل الفاتورة — لازم تعرض الأرقام الأربعة ومفيش سطر أحمر.
//   2) الإيصال المطبوع اللي `buildReprintReceipt` بيبنيه — نفس الأرقام.
// الاتنين من نفس الـSale، فلو الإصلاح بيرجّع الصف بعد التريجر الشاشة
// والإيصال هيوروا الرصيد بدل 0.00.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/notifications/presentation/providers/notifications_live_provider.dart';
import 'package:hesabi/features/pos/domain/entities/receipt.dart';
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
import 'package:hesabi/features/sales/presentation/services/sale_print_actions.dart';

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

/// أرقام الصف الحقيقي INV-2026-5356 كما وردت من الـCTO:
/// total 95، previous 603، paid 698، new 0 (المطلوب = 603 + 95 = 698).
Sale _saleWithSnapshot() => Sale(
      id: 'sale-5356',
      companyId: 'company-1',
      branchId: 'branch-1',
      saleDate: DateTime(2026, 12, 16, 10, 8),
      status: SaleStatus.confirmed,
      subtotal: 95,
      discount: 0,
      taxAmount: 0,
      total: 95,
      paidAmount: 698,
      paymentStatus: PaymentStatus.paid,
      createdAt: DateTime(2026, 12, 16, 10, 8),
      updatedAt: DateTime(2026, 12, 16, 10, 8),
      customerId: 'customer-1',
      invoiceNumber: 'INV-2026-5356',
      createdBy: 'user-1',
      previousBalance: 603,
      newBalance: 0,
      balanceSnapshotAt: DateTime(2026, 12, 16, 10, 8),
    );

Customer _customer() => Customer(
      id: 'customer-1',
      companyId: 'company-1',
      name: 'أحمد السيد',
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
          saleId: 'sale-5356',
          productId: 'product-1',
          unitId: 'unit-1',
          quantity: 1,
          unitPrice: 95,
          lineTotal: 95,
          createdAt: DateTime(2026, 12, 16, 10, 8),
          updatedAt: DateTime(2026, 12, 16, 10, 8),
          productName: 'سكر أبيض 1 كجم',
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
  testWidgets('sale with a balance snapshot: screen + printed receipt', (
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

    final Sale sale = _saleWithSnapshot();
    WidgetRef? capturedRef;

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          salesProvider.overrideWith(() => _Sales(<Sale>[sale])),
          saleByIdProvider.overrideWith(
            (ref, saleId) => Future<Sale>.value(sale),
          ),
          salePaymentsProvider.overrideWith((ref, saleId) async {
            return <SalePayment>[const SalePayment(amount: 698, method: 'cash')];
          }),
          saleItemsProvider.overrideWith(_Items.new),
          customersProvider.overrideWith(_Customers.new),
          productsProvider.overrideWith(_Products.new),
          unitsProvider.overrideWith(_Units.new),
          authProvider.overrideWith(_Auth.new),
          companyContextProvider.overrideWith(_CompanyContext.new),
          saleSellerNamesProvider.overrideWithValue(
            const <String, String>{'user-1': 'محمد السنباطي'},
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
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Consumer(
              builder: (BuildContext context, WidgetRef ref, Widget? child) {
                capturedRef = ref;
                return const SaleDetailPage(saleId: 'sale-5356');
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/sale-snapshot-390x844.png'),
    );

    // الإيصال اللي زرار «طباعة» بيبنيه من نفس البيعة.
    final WidgetRef ref = capturedRef!;
    final Receipt receipt = buildReceiptFromSale(
      ref: ref,
      sale: sale,
      items: <SaleItem>[
        SaleItem(
          id: 'item-1',
          companyId: 'company-1',
          saleId: 'sale-5356',
          productId: 'product-1',
          unitId: 'unit-1',
          quantity: 1,
          unitPrice: 95,
          lineTotal: 95,
          createdAt: DateTime(2026, 12, 16, 10, 8),
          updatedAt: DateTime(2026, 12, 16, 10, 8),
        ),
      ],
      payments: const <ReceiptPayment>[
        ReceiptPayment(method: 'cash', amount: 698),
      ],
      customerName: 'أحمد السيد',
      productNames: const <String, String>{'product-1': 'سكر أبيض 1 كجم'},
      unitNames: const <String, String>{'unit-1': 'كرتونة'},
      previousBalance: sale.hasBalanceSnapshot ? sale.previousBalance : null,
      newBalance: sale.hasBalanceSnapshot ? sale.newBalance : null,
    );

    expect(receipt.previousBalance, 603);
    expect(receipt.newBalance, 0);

    expect(capturedRef, isNotNull);

  });
}
