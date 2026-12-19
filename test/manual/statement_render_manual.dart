// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
// Draws the real statement page with a fixture and writes the A4 and 80mm
// PDFs, so the three redesigned views can be eyeballed side by side.
//
//   flutter test --update-goldens test/manual/statement_render_manual.dart
//
// For readable Arabic, drop the Cairo TTFs in assets/fonts/ (and add
// `- assets/fonts/` to pubspec assets) for the run, then revert. Without
// them the render still works but every glyph comes out as a box.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/core/utils/formatters.dart';
import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import 'package:hesabi/features/sales/data/services/pdf_statement_builder.dart';
import 'package:hesabi/features/sales/domain/entities/customer_statement.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/shared/widgets/statements/account_statement_page.dart';
import 'package:hesabi/shared/widgets/statements/adapters/statement_adapter.dart';
import 'package:hesabi/shared/widgets/statements/models/statement_models.dart';

final String _symbolMode = Platform.environment['SHOW_SYMBOL'] ?? 'on';

const String _companyName = 'شركة اختبار — Instinct';
const String _branchName = 'الفرع الرئيسي';
const String _companyPhone = '0100 000 0000';

Customer _customer() => Customer(
      id: 'd7bc0865-8124-4678-bcf9-320c84da0ca0',
      companyId: 'c1e86976-6aa6-4878-bc82-5dbae0633848',
      name: 'عميل تجربة QA',
      code: 'C-0001',
      phone: '01000000001',
      balance: 30,
      isActive: true,
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 7),
    );

CustomerStatementEntry _entry(
  String id,
  String type,
  DateTime at,
  double debit,
  double credit,
  String reference,
  String description,
) {
  return CustomerStatementEntry(
    id: id,
    type: type,
    date: at,
    debit: debit,
    credit: credit,
    reference: reference,
    description: description,
  );
}

CustomerStatement _statement() {
  // The real QA customer on شركة اختبار: 4 confirmed invoices (30, 30, 30, 90),
  // 3 credit-note returns (30 each) and the 2 sale payments that came in.
  // Debit 180.00, credit 150.00, closing 30.00, stored balance 30.00.
  final List<CustomerStatementEntry> entries = <CustomerStatementEntry>[
    _entry('e1', StatementEntryType.sale, DateTime(2026, 12, 7, 16, 43), 30, 0,
        'INV-2026-0003', 'فاتورة بيع'),
    _entry('e2', StatementEntryType.saleReversal,
        DateTime(2026, 12, 7, 16, 44), 0, 30, 'RET-2026-0001',
        'مرتجع مبيعات — رصيد'),
    _entry('e3', StatementEntryType.saleReversal,
        DateTime(2026, 12, 7, 16, 45), 0, 30, 'RET-2026-0002',
        'مرتجع مبيعات — رصيد'),
    _entry('e4', StatementEntryType.saleReversal,
        DateTime(2026, 12, 7, 16, 51), 0, 30, 'RET-2026-0003',
        'مرتجع مبيعات — رصيد'),
    _entry('e5', StatementEntryType.sale, DateTime(2026, 12, 7, 20, 46), 30, 0,
        'INV-2026-0005', 'فاتورة بيع'),
    _entry('e6', StatementEntryType.payment, DateTime(2026, 12, 7, 20, 46, 22), 0,
        30, 'INV-2026-0005', 'دفعة — سداد فاتورة INV-2026-0005 · نقدي'),
    _entry('e7', StatementEntryType.sale, DateTime(2026, 12, 7, 20, 49), 30, 0,
        'INV-2026-0006', 'فاتورة بيع'),
    _entry('e8', StatementEntryType.sale, DateTime(2026, 12, 7, 20, 51), 90, 0,
        'INV-2026-0007', 'فاتورة بيع'),
    _entry('e9', StatementEntryType.payment, DateTime(2026, 12, 7, 20, 51, 3), 0,
        30, 'INV-2026-0007', 'دفعة — سداد فاتورة INV-2026-0007 · نقدي'),
  ];

  return CustomerStatement.build(
    customer: _customer(),
    entries: entries,
    openingBalance: 0,
    fromDate: DateTime(2026, 12, 1),
    toDate: DateTime(2026, 12, 7, 23, 59, 59),
  );
}


/// The shop owes this customer: closing balance is a credit (-200).
CustomerStatement _creditStatement() {
  return CustomerStatement.build(
    customer: Customer(
      id: 'c-credit',
      companyId: 'c1e86976-6aa6-4878-bc82-5dbae0633848',
      name: 'عميل تجربة QA',
      code: 'C-0001',
      phone: '01000000001',
      balance: -200,
      isActive: true,
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 7),
    ),
    entries: <CustomerStatementEntry>[
      _entry('c1', StatementEntryType.sale, DateTime(2026, 12, 5, 10, 15), 300, 0,
          'INV-2026-0010', 'فاتورة بيع آجلة INV-2026-0010'),
      _entry('c2', StatementEntryType.payment, DateTime(2026, 12, 6, 12, 30), 0,
          500, 'INV-2026-0010', 'دفعة — سداد فاتورة INV-2026-0010 · نقدي'),
    ],
    openingBalance: 0,
    fromDate: DateTime(2026, 12, 1),
    toDate: DateTime(2026, 12, 7, 23, 59, 59),
  );
}

void main() {
  setUp(() {
    AppFormatters.setShowCurrencySymbol(_symbolMode != 'off');
  });

  Future<void> loadFonts() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    final String home = Platform.environment['HOME'] ?? '/home/sandbox';
    final File icons = File(
      '$home/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
    );
    if (icons.existsSync()) {
      final FontLoader iconLoader = FontLoader('MaterialIcons')
        ..addFont(Future<ByteData>.value(
          ByteData.view(icons.readAsBytesSync().buffer),
        ));
      await iconLoader.load();
    }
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
  }

  testWidgets('statement screen', (WidgetTester tester) async {
    await loadFonts();
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final CustomerStatement statement = _statement();

    final StatementPageConfig<CustomerStatement> config =
        StatementPageConfig<CustomerStatement>(
      title: 'كشف حساب',
      avatarIcon: Icons.person_outline,
      partyKind: StatementPartyKind.customer,
      watch: (WidgetRef ref, DateTime? from, DateTime? to) =>
          AsyncValue<CustomerStatement>.data(statement),
      adapt: (CustomerStatement raw) =>
          const CustomerStatementAdapter().adapt(raw),
      refresh: (WidgetRef ref, DateTime? from, DateTime? to) async {},
      errorMessage: (Object error) => '$error',
      print: (BuildContext ctx, WidgetRef ref, CustomerStatement raw) async {},
      enableCsvExport: false,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
            ],
        child: MaterialApp(
          theme: AppTheme.light(),
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar'),
          home: AccountStatementPage<CustomerStatement>(config: config),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/statement_phone_$_symbolMode.png'),
    );

    tester.view.physicalSize = const Size(1536, 1152);
    tester.view.devicePixelRatio = 1.5;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/statement_tablet_$_symbolMode.png'),
    );

    // Desktop: 1280 logical px is where the balance column used to be cut.
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/statement_1280_$_symbolMode.png'),
    );

    // لابتوب ويندوز 1366×768 — نفس المقاس اللي بنراجع عليه شاشات الديسكتوب.
    tester.view.physicalSize = const Size(1366, 768);
    tester.view.devicePixelRatio = 1.0;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/statement_1366_$_symbolMode.png'),
    );
  });

  testWidgets('statement screen credit', (WidgetTester tester) async {
    await loadFonts();
    tester.view.physicalSize = const Size(1290, 2796);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final CustomerStatement statement = _creditStatement();

    final StatementPageConfig<CustomerStatement> config =
        StatementPageConfig<CustomerStatement>(
      title: 'كشف حساب',
      avatarIcon: Icons.person_outline,
      partyKind: StatementPartyKind.customer,
      watch: (WidgetRef ref, DateTime? from, DateTime? to) =>
          AsyncValue<CustomerStatement>.data(statement),
      adapt: (CustomerStatement raw) =>
          const CustomerStatementAdapter().adapt(raw),
      refresh: (WidgetRef ref, DateTime? from, DateTime? to) async {},
      errorMessage: (Object error) => '$error',
      print: (BuildContext ctx, WidgetRef ref, CustomerStatement raw) async {},
      enableCsvExport: false,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
            ],
        child: MaterialApp(
          theme: AppTheme.light(),
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar'),
          home: AccountStatementPage<CustomerStatement>(config: config),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/statement_credit_$_symbolMode.png'),
    );
  });

  testWidgets('statement pdfs', (WidgetTester tester) async {
    final CustomerStatement statement = _statement();

    final Uint8List a4 = await PdfStatementBuilder.build(
      statement: statement,
      size: ReceiptPaperSize.a4,
      companyName: _companyName,
      branchName: _branchName,
      companyPhone: _companyPhone,
    );
    File('/tmp/statement-a4.pdf').writeAsBytesSync(a4);

    final Uint8List receipt = await PdfStatementBuilder.build(
      statement: statement,
      size: ReceiptPaperSize.mm80,
      companyName: _companyName,
      branchName: _branchName,
      companyPhone: _companyPhone,
    );
    File('/tmp/statement-80mm.pdf').writeAsBytesSync(receipt);

    expect(a4.length, greaterThan(1000));
    expect(receipt.length, greaterThan(1000));
  });
}
