// Manual harness — NOT named *_test.dart, so CI never runs it.
//
// بيرسم كارت حساب الفاتورة لـ INV-2026-0183 بأرقام الفاتورة الحقيقية من
// جهاز محمد، والرصيد المتجمّد وقت البيع (102.00) مقابل رصيد العميل اللحظي
// في القاعدة (3.00 عليه) — عشان الفرق يبان في صورة واحدة.
//
//   flutter test --no-pub --update-goldens test/manual/invoice_frozen_balance_manual.dart

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/domain/entities/sale_payment.dart';
import 'package:hesabi/features/sales/domain/entities/sale_return.dart';
import 'package:hesabi/features/sales/presentation/pages/sale_detail_page.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';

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
      file.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
  }
  await cairo.load();
  final File icons = File(
    '/home/sandbox/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      icons.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
    await materialIcons.load();
  }
}

/// INV-2026-0183 زي ما هي على الجهاز: إجمالي 606.00، رصيد سابق 4.00 له
/// (يعني -4.00)، المطلوب 602.00، مدفوع 500.00 (بطاقة 100 + نقدي 400).
/// وقت البيع اتجمّد رصيد العميل على 102.00 عليه، وبعدها فاتورة 0184
/// غيّرت الرصيد اللحظي لـ3.00 عليه.
final Sale _sale0183 = Sale(
  id: 'sale-0183',
  companyId: 'company-1',
  branchId: '',
  saleDate: DateTime(2026, 12, 26, 11, 18),
  status: 'confirmed',
  subtotal: 606,
  discount: 0,
  taxAmount: 0,
  total: 606,
  paidAmount: 500,
  paymentStatus: 'partial',
  createdAt: DateTime(2026, 12, 26, 11, 18),
  updatedAt: DateTime(2026, 12, 26, 11, 18),
  customerId: 'cust-1',
  invoiceNumber: 'INV-2026-0183',
  previousBalance: -4,
  totalRequired: 602,
  paidAtSale: 500,
  newBalance: 102,
  balanceSnapshotAt: DateTime(2026, 12, 26, 11, 18),
);

/// الرصيد اللحظي في القاعدة النهارده (بعد فاتورة 0184).
final Customer _customerLive = Customer(
  id: 'cust-1',
  companyId: 'company-1',
  name: 'عميل تجريبي',
  balance: 3,
  isActive: true,
  createdAt: DateTime(2025, 1, 1),
  updatedAt: DateTime(2026, 12, 26, 11, 30),
);

class _FakeReturns extends SaleReturnsNotifier {
  @override
  Future<List<SaleReturn>> build(String saleId) async => const <SaleReturn>[];
}

Widget _app() {
  const List<SalePayment> pays = <SalePayment>[
    SalePayment(amount: 100, method: 'card'),
    SalePayment(amount: 400, method: 'cash'),
  ];
  return ProviderScope(
    overrides: <Override>[
      saleReturnsProvider.overrideWith(_FakeReturns.new),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: const Color(0xFFF7F7F7),
          body: SingleChildScrollView(
            child: Column(
              children: <Widget>[
                // سطر تشخيص من الـharness مش جزء من التطبيق: بيبيّن الرقم
                // اللحظي اللي الشاشة كانت بتقراه غلط.
                Container(
                  width: double.infinity,
                  color: const Color(0xFFFFF3CD),
                  padding: const EdgeInsets.all(8),
                  child: const Text(
                    'تشخيص (خارج شاشة التطبيق): رصيد العميل اللحظي في القاعدة = 3.00 عليه — '
                    'الفاتورة لازم تعرض 102.00 المتجمّد وقت البيع',
                    textDirection: TextDirection.rtl,
                    style: TextStyle(fontSize: 11, color: Color(0xFF664D03)),
                  ),
                ),
                SizedBox(
                  width: 390,
                  child: InvoiceTotalsCard(
                    sale: _sale0183,
                    payments: pays,
                    paymentsAsync: const AsyncValue<List<SalePayment>>.data(pays),
                    servedFromCache: false,
                    customer: _customerLive,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('invoice totals — frozen balance 0183',
      (WidgetTester tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(
      const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
      MockStreamHandler.inline(
          onListen: (Object? args, MockStreamHandlerEventSink sink) {}),
    );
    tester.view.physicalSize = const Size(430, 780);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/invoice_frozen_0183.png'),
    );
  });
}
