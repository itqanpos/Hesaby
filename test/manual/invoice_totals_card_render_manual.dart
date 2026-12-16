// Manual harness — NOT named *_test.dart, so CI never runs it.
//
// بيرسم كارت حساب الفاتورة (`InvoiceTotalsCard`) قبل/بعد إعادة التسمية.
//
// **الأرقام من INV-2026-0054 الحقيقية** (15/12، شركة الديمو، من تقرير الـQA):
// الإجمالي 380.00 · الرصيد السابق 168.00 · المطلوب 548.00 · المدفوع 152.00
// (دفعة واحدة نقدي) · رصيد العميل الحالي 423.25 (فيه فاتورة آجل 28.00 بعدها).
// مفيش رقم مكتوب بالإيد.
//
//   SHOT_TAG=after flutter test --no-pub --update-goldens \
//     test/manual/invoice_totals_card_render_manual.dart

import 'dart:io';
import 'dart:typed_data';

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

final String _tag = Platform.environment['SHOT_TAG'] ?? 'after';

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
    '/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      icons.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
    await materialIcons.load();
  }
}

final Sale _sale = Sale(
  id: 'sale-0054',
  companyId: 'company-1',
  branchId: '',
  saleDate: DateTime(2025, 12, 15, 11, 20),
  status: 'confirmed',
  subtotal: 380,
  discount: 0,
  taxAmount: 0,
  total: 380,
  paidAmount: 152,
  paymentStatus: 'partial',
  createdAt: DateTime(2025, 12, 15, 11, 20),
  updatedAt: DateTime(2025, 12, 15, 11, 20),
  customerId: 'cust-1',
  invoiceNumber: 'INV-2026-0054',
  previousBalance: 168,
  totalRequired: 548,
  paidAtSale: 152,
  newBalance: 396,
  balanceSnapshotAt: DateTime(2025, 12, 15, 11, 20),
);

final Customer _customer = Customer(
  id: 'cust-1',
  companyId: 'company-1',
  name: 'كابيه النخيل',
  balance: 423.25,
  isActive: true,
  createdAt: DateTime(2025, 1, 1),
  updatedAt: DateTime(2025, 1, 1),
);

/// INV-2026-5357 (من تطبيق المندوب، أرقام الـQA): أرز × 2 = 64.00، خصم 5.00،
/// الصافي 59.00، مدفوع 59.00. عميل بدون رصيد سابق.
final Sale _saleWithDiscount = Sale(
  id: 'sale-5357',
  companyId: 'company-1',
  branchId: '',
  saleDate: DateTime(2026, 12, 16, 12, 40),
  status: 'confirmed',
  subtotal: 64,
  discount: 5,
  taxAmount: 0,
  total: 59,
  paidAmount: 59,
  paymentStatus: 'paid',
  createdAt: DateTime(2026, 12, 16, 12, 40),
  updatedAt: DateTime(2026, 12, 16, 12, 40),
  customerId: 'cust-2',
  invoiceNumber: 'INV-2026-5357',
  previousBalance: 0,
  totalRequired: 59,
  paidAtSale: 59,
  newBalance: 0,
  balanceSnapshotAt: DateTime(2026, 12, 16, 12, 40),
);

final Customer _paidCustomer = Customer(
  id: 'cust-2',
  companyId: 'company-1',
  name: 'عميل نقدي',
  balance: 0,
  isActive: true,
  createdAt: DateTime(2025, 1, 1),
  updatedAt: DateTime(2025, 1, 1),
);

/// INV-2026-0057 على الديمو: فاتورة 32.00 مدفوعة بالكامل، وعليها مرتجع
/// RET-2026-0003 بـ32.00 مؤكد بإشعار دائن. يعني العميل ليه 32.00 عندنا.
final Sale _saleWithCredit = Sale(
  id: 'sale-0057',
  companyId: 'company-1',
  branchId: '',
  saleDate: DateTime(2026, 12, 16, 9, 10),
  status: 'confirmed',
  subtotal: 32,
  discount: 0,
  taxAmount: 0,
  total: 32,
  paidAmount: 32,
  paymentStatus: 'paid',
  createdAt: DateTime(2026, 12, 16, 9, 10),
  updatedAt: DateTime(2026, 12, 16, 9, 10),
  customerId: 'cust-2',
  invoiceNumber: 'INV-2026-0057',
  previousBalance: 0,
  totalRequired: 32,
  paidAtSale: 32,
  newBalance: 0,
  balanceSnapshotAt: DateTime(2026, 12, 16, 9, 10),
);

final SaleReturn _creditReturn = SaleReturn(
  id: 'ret-3',
  companyId: 'company-1',
  branchId: '',
  saleId: 'sale-0057',
  returnDate: DateTime(2026, 12, 16, 10, 0),
  status: ReturnStatus.confirmed,
  subtotal: 32,
  discount: 0,
  taxAmount: 0,
  total: 32,
  refundMethod: RefundMethod.creditNote,
  createdAt: DateTime(2026, 12, 16, 10, 0),
  updatedAt: DateTime(2026, 12, 16, 10, 0),
  returnNumber: 'RET-2026-0003',
);

/// INV-2026-0065 على الديمو (حسابي): صنف 2 × 32 = 64، خصم 5، الصافي 59،
/// مدفوع 59. نفس شكل اللي الـQA قفشه على شاشة التفاصيل.
final Sale _sale0065 = Sale(
  id: 'sale-0065',
  companyId: 'company-1',
  branchId: '',
  saleDate: DateTime(2026, 12, 16, 13, 5),
  status: 'confirmed',
  subtotal: 64,
  discount: 5,
  taxAmount: 0,
  total: 59,
  paidAmount: 59,
  paymentStatus: 'paid',
  createdAt: DateTime(2026, 12, 16, 13, 5),
  updatedAt: DateTime(2026, 12, 16, 13, 5),
  customerId: 'cust-2',
  invoiceNumber: 'INV-2026-0065',
  previousBalance: 0,
  totalRequired: 59,
  paidAtSale: 59,
  newBalance: 0,
  balanceSnapshotAt: DateTime(2026, 12, 16, 13, 5),
);

class _FakeReturns extends SaleReturnsNotifier {
  @override
  Future<List<SaleReturn>> build(String saleId) async =>
      saleId == 'sale-0057' ? <SaleReturn>[_creditReturn] : const <SaleReturn>[];
}

Widget _app({Sale? sale, Customer? customer, List<SalePayment>? payments}) {
  final Sale s = sale ?? _sale;
  final Customer c = customer ?? _customer;
  final List<SalePayment> pays =
      payments ?? const <SalePayment>[SalePayment(amount: 152, method: 'cash')];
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
          body: Center(
            child: SizedBox(
              width: 420,
              child: InvoiceTotalsCard(
                sale: s,
                payments: pays,
                paymentsAsync: AsyncValue<List<SalePayment>>.data(pays),
                servedFromCache: false,
                customer: c,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('invoice totals card', (WidgetTester tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(
      const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
      MockStreamHandler.inline(
          onListen: (Object? args, MockStreamHandlerEventSink sink) {}),
    );
    tester.view.physicalSize = const Size(900, 1100);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/invoice_totals_${_tag}.png'),
    );
  });

  testWidgets('invoice totals card — INV-2026-0065', (WidgetTester tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(
      const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
      MockStreamHandler.inline(
          onListen: (Object? args, MockStreamHandlerEventSink sink) {}),
    );
    tester.view.physicalSize = const Size(900, 1100);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app(
        sale: _sale0065,
        customer: _paidCustomer,
        payments: const <SalePayment>[SalePayment(amount: 59, method: 'cash')],
      ),
    );
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/invoice_totals_0065_${_tag}.png'),
    );
  });

  testWidgets('invoice totals card — with credit note', (WidgetTester tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(
      const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
      MockStreamHandler.inline(
          onListen: (Object? args, MockStreamHandlerEventSink sink) {}),
    );
    tester.view.physicalSize = const Size(900, 1100);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app(
        sale: _saleWithCredit,
        customer: _paidCustomer,
        payments: const <SalePayment>[SalePayment(amount: 32, method: 'cash')],
      ),
    );
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/invoice_totals_credit_${_tag}.png'),
    );
  });

  testWidgets('invoice totals card — with discount', (WidgetTester tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(
      const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
      MockStreamHandler.inline(
          onListen: (Object? args, MockStreamHandlerEventSink sink) {}),
    );
    tester.view.physicalSize = const Size(900, 1100);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _app(
        sale: _saleWithDiscount,
        customer: _paidCustomer,
        payments: const <SalePayment>[SalePayment(amount: 59, method: 'cash')],
      ),
    );
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/invoice_totals_discount_${_tag}.png'),
    );
  });
}
