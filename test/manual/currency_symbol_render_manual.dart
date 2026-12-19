// Manual render harness — NOT named *_test.dart, so CI never runs it.
//
// بيرسم نفس الشاشات/المستندات مرتين: مرة وإعداد «رمز العملة» مفعّل، ومرة
// وهو مقفول، عشان محمد يشوف الفرق قبل الدمج.
//
//   SHOW_SYMBOL=on  flutter test --no-pub --update-goldens \
//     test/manual/currency_symbol_render_manual.dart
//   SHOW_SYMBOL=off flutter test --no-pub --update-goldens \
//     test/manual/currency_symbol_render_manual.dart
//
// الصور في test/manual/goldens/currency_symbol/، وملفات الـPDF في
// /downloads/currency-symbol/.
//
// **البيانات مصنوعة** — نفس أرقام الفواتير التجريبية المستخدمة في بقية
// الـharnesses، مفيش رقم من قاعدة الإنتاج.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/utils/formatters.dart';
import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/domain/entities/receipt.dart';
import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart';
import 'package:hesabi/features/pos/presentation/state/pos_cart_notifier.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_bottom_panel.dart';
import 'package:hesabi/features/purchases/data/services/pdf_purchase_receipt_builder.dart';
import 'package:hesabi/features/purchases/domain/entities/purchase_receipt.dart';
import 'package:hesabi/features/reports/data/services/pdf_report_builder.dart';
import 'package:hesabi/features/reports/domain/entities/report_document.dart';
import 'package:hesabi/features/sales/data/services/pdf_statement_builder.dart';
import 'package:hesabi/features/sales/domain/entities/customer_statement.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/domain/entities/sale_payment.dart';
import 'package:hesabi/features/sales/domain/entities/sale_return.dart';
import 'package:hesabi/features/sales/presentation/pages/sale_detail_page.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';
import 'package:hesabi/features/settings/presentation/providers/company_settings_providers.dart';

final String _mode = Platform.environment['SHOW_SYMBOL'] ?? 'on';
final bool _show = _mode != 'off';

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

  final String home = Platform.environment['HOME'] ?? '/home/sandbox';
  final File icons = File(
    '$home/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      icons.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
    await materialIcons.load();
  }
}

// ============================================================================
// نقطة البيع
// ============================================================================

const PosCart _cart = PosCart(
  customerId: 'c1',
  customerName: 'منى عبد الرحمن',
  customerBalance: 240,
  lines: <PosCartLine>[
    PosCartLine(
      productId: 'p1',
      productName: 'أرز مصري 5 كيلو',
      unitId: 'u1',
      unitName: 'شيكارة',
      conversionFactor: 1,
      quantity: 2,
      unitPrice: 850,
    ),
    PosCartLine(
      productId: 'p2',
      productName: 'زيت عافية 1 لتر',
      unitId: 'u2',
      unitName: 'زجاجة',
      conversionFactor: 1,
      quantity: 3,
      unitPrice: 310,
    ),
  ],
);

const PosTotals _totals = PosTotals(
  lineCount: 2,
  subtotal: 2653.83,
  discount: 50,
  taxAmount: 150,
  total: 2753.83,
);

class _FakeCart extends PosCartNotifier {
  @override
  PosCart build() => _cart;
}

Widget _posApp() => ProviderScope(
      overrides: <Override>[
        posCartProvider.overrideWith(_FakeCart.new),
        posTotalsProvider.overrideWithValue(_totals),
        maxDiscountPercentProvider.overrideWithValue(10),
      ],
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        locale: const Locale('ar'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            backgroundColor: const Color(0xFFF7F7F7),
            body: Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                width: 390,
                child: const PosBottomPanel(),
              ),
            ),
          ),
        ),
      ),
    );

// ============================================================================
// الفاتورة
// ============================================================================

final Sale _sale = Sale(
  id: 'sale-0054',
  companyId: 'company-1',
  branchId: '',
  saleDate: DateTime(2026, 12, 15, 11, 20),
  status: 'confirmed',
  subtotal: 380,
  discount: 0,
  taxAmount: 0,
  total: 380,
  paidAmount: 152,
  paymentStatus: 'partial',
  createdAt: DateTime(2026, 12, 15, 11, 20),
  updatedAt: DateTime(2026, 12, 15, 11, 20),
  customerId: 'cust-1',
  invoiceNumber: 'INV-2026-0054',
  previousBalance: 168,
  totalRequired: 548,
  paidAtSale: 152,
  newBalance: 396,
  balanceSnapshotAt: DateTime(2026, 12, 15, 11, 20),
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

class _FakeReturns extends SaleReturnsNotifier {
  @override
  Future<List<SaleReturn>> build(String saleId) async => const <SaleReturn>[];
}

Widget _invoiceApp() {
  const List<SalePayment> pays = <SalePayment>[
    SalePayment(amount: 152, method: 'cash'),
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
          body: Center(
            child: SizedBox(
              width: 420,
              child: InvoiceTotalsCard(
                sale: _sale,
                payments: pays,
                paymentsAsync: const AsyncValue<List<SalePayment>>.data(pays),
                servedFromCache: false,
                customer: _customer,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

// ============================================================================
// المستندات
// ============================================================================

Receipt _receipt() => Receipt(
      saleId: 'sale-1',
      invoiceNumber: 'INV-2026-0065',
      dateTime: DateTime(2026, 12, 19, 14, 5),
      companyName: 'شركة محمد للتجارة',
      branchName: 'الفرع الرئيسي',
      cashierName: 'أحمد',
      lines: const <ReceiptLine>[
        ReceiptLine(
          productName: 'أرز مصري 1 كيلو',
          unitName: 'كيلو',
          quantity: 2,
          unitPrice: 32,
          lineTotal: 64,
        ),
      ],
      subtotal: 64,
      discount: 5,
      taxAmount: 0,
      total: 59,
      paidAmount: 59,
      payments: const <ReceiptPayment>[
        ReceiptPayment(method: 'cash', amount: 59),
      ],
      showCurrencySymbol: _show,
      showQrOnPrint: false,
    );

PurchaseReceipt _purchaseReceipt() => PurchaseReceipt(
      purchaseId: 'p-1',
      invoiceNumber: 'PUR-2026-0042',
      purchaseDate: DateTime(2026, 12, 16, 9, 30),
      companyName: 'شركة محمد للتجارة',
      branchName: 'الفرع الرئيسي',
      supplierName: 'مؤسسة النور للتوريدات',
      lines: const <PurchaseReceiptLine>[
        PurchaseReceiptLine(
          productName: 'سكر أبيض 1 كجم',
          unitName: 'كرتونة',
          quantity: 12,
          unitCost: 45.50,
          lineTotal: 546.00,
        ),
        PurchaseReceiptLine(
          productName: 'زيت ذرة 1 لتر',
          unitName: 'كرتونة',
          quantity: 6,
          unitCost: 92.75,
          lineTotal: 556.50,
        ),
      ],
      subtotal: 1102.50,
      discount: 0,
      taxAmount: 0,
      total: 1102.50,
      status: 'confirmed',
    );

CustomerStatement _statement() => CustomerStatement.build(
      customer: _customer,
      entries: <CustomerStatementEntry>[
        CustomerStatementEntry(
          id: 'e1',
          type: StatementEntryType.sale,
          date: DateTime(2026, 12, 7, 16, 43),
          debit: 380,
          credit: 0,
          reference: 'INV-2026-0054',
          description: 'فاتورة بيع',
        ),
        CustomerStatementEntry(
          id: 'e2',
          type: StatementEntryType.payment,
          date: DateTime(2026, 12, 8, 12, 30),
          debit: 0,
          credit: 152,
          reference: 'INV-2026-0054',
          description: 'دفعة — نقدي',
        ),
      ],
      openingBalance: 168,
      fromDate: DateTime(2026, 12, 1),
      toDate: DateTime(2026, 12, 19, 23, 59, 59),
    );

ReportDocument _report() => ReportDocument(
      title: 'تقرير الأرباح',
      periodLabel: 'هذا الشهر',
      companyName: 'شركة محمد للتجارة',
      branchName: 'الفرع الرئيسي',
      generatedAt: DateTime(2026, 12, 19, 15, 0),
      sections: <ReportSection>[
        ReportSection(
          kpis: <ReportKpi>[
            ReportKpi(
              label: 'إجمالي المبيعات',
              value: AppFormatters.money(18450.75),
              emphasized: true,
            ),
            ReportKpi(label: 'إجمالي التكلفة', value: AppFormatters.money(12100)),
            ReportKpi(
              label: 'صافي الربح',
              value: AppFormatters.money(6350.75),
              emphasized: true,
            ),
          ],
        ),
        ReportSection(
          title: 'أعلى الأصناف',
          table: ReportTable(
            headers: <String>['الصنف', 'الكمية', 'الإجمالي'],
            rows: <List<String>>[
              <String>['أرز مصري 5 كيلو', '12', AppFormatters.money(10200)],
              <String>['زيت عافية 1 لتر', '30', AppFormatters.money(9300)],
            ],
          ),
        ),
      ],
    );

void main() {
  setUpAll(_loadFonts);

  setUp(() {
    AppFormatters.setShowCurrencySymbol(_show);
    AppFormatters.setCurrencyCode('EGP');
  });

  testWidgets('pos panel', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_posApp());
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/currency_symbol/pos_$_mode.png'),
    );
  });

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

    await tester.pumpWidget(_invoiceApp());
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/currency_symbol/invoice_$_mode.png'),
    );
  });

  testWidgets('invoice totals card windows 1366', (WidgetTester tester) async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockStreamHandler(
      const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
      MockStreamHandler.inline(
          onListen: (Object? args, MockStreamHandlerEventSink sink) {}),
    );
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_invoiceApp());
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/currency_symbol/invoice_1366_$_mode.png'),
    );
  });


  test('documents', () async {
    final Directory out = Directory('/downloads/currency-symbol');
    if (!out.existsSync()) out.createSync(recursive: true);

    final Uint8List receipt = await PdfReceiptBuilder.build(
      receipt: _receipt(),
      size: ReceiptPaperSize.mm80,
    );
    File('${out.path}/receipt_80mm_$_mode.pdf').writeAsBytesSync(receipt);

    final Uint8List purchase = await PdfPurchaseReceiptBuilder.build(
      receipt: _purchaseReceipt(),
      size: ReceiptPaperSize.mm80,
    );
    File('${out.path}/purchase_80mm_$_mode.pdf').writeAsBytesSync(purchase);

    final Uint8List statement = await PdfStatementBuilder.build(
      statement: _statement(),
      companyName: 'شركة محمد للتجارة',
      branchName: 'الفرع الرئيسي',
    );
    File('${out.path}/statement_a4_$_mode.pdf').writeAsBytesSync(statement);

    final Uint8List report = await PdfReportBuilder.build(
      document: _report(),
    );
    File('${out.path}/report_a4_$_mode.pdf').writeAsBytesSync(report);

    // ignore: avoid_print
    print('wrote ${out.path} for mode=$_mode');
  });
}
