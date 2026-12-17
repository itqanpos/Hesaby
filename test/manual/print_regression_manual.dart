// Manual harness — NOT named *_test.dart, so CI never runs it.
//
// مراجعة طباعة بعد ds45–ds50: فاتورة شراء A4 + 80 مم، وتقرير وردية 80 مم،
// وتقرير وردية A4 بعد ما الـKPIs بقت تفصيل كامل.
// **البيانات مصنوعة** — شركة ومورد وأصناف تجريبية.
//
//   flutter test --no-pub test/manual/print_regression_manual.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/core/utils/formatters.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/domain/shift_totals.dart';
import 'package:hesabi/features/cash/data/services/pdf_shift_report_thermal_builder.dart';
import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import 'package:hesabi/features/purchases/data/services/pdf_purchase_receipt_builder.dart';
import 'package:hesabi/features/purchases/domain/entities/purchase_receipt.dart';
import 'package:hesabi/features/reports/data/services/pdf_report_builder.dart';
import 'package:hesabi/features/reports/domain/entities/report_document.dart';
import 'package:hesabi/features/settings/domain/entities/print_style_settings.dart';

final DateTime _day = DateTime(2026, 12, 17, 11, 0);

PurchaseReceipt _receipt({int lines = 6}) => PurchaseReceipt(
      purchaseId: 'po-1',
      invoiceNumber: 'PO-1006',
      purchaseDate: _day,
      companyName: 'شركة الديمو',
      branchName: 'الفرع الرئيسي',
      supplierName: 'شركة النيل للمشروبات',
      supplierPhone: '01000000000',
      status: 'confirmed',
      notes: 'ملاحظة تجريبية على أمر الشراء',
      footer: 'شكرًا لتعاملكم',
      subtotal: 8565,
      discount: 100,
      taxAmount: 250,
      total: 8715,
      paidTotal: 8565,
      returnsAmount: 21,
      lines: <PurchaseReceiptLine>[
        for (int i = 1; i <= lines; i++)
          PurchaseReceiptLine(
            productName: 'صنف تجريبي رقم $i',
            unitName: 'كرتونة',
            quantity: 10,
            unitCost: 142.75,
            lineTotal: 1427.50,
          ),
      ],
    );

Shift _shift() => Shift(
      id: 'sh-1',
      companyId: 'c1',
      cashierId: 'm1',
      openedAt: _day,
      openingBalance: 500,
      status: 'open',
    );

CashTransaction _tx(
  String id,
  double amount, {
  required CashDirection direction,
  required String sourceType,
  required DateTime at,
}) =>
    CashTransaction(
      id: id,
      companyId: 'c1',
      accountId: 'a1',
      accountName: 'الخزنة',
      accountType: CashAccountType.cash,
      direction: direction,
      amount: amount,
      sourceType: sourceType,
      transactionDate: at,
      shiftId: 'sh-1',
    );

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
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  test('purchase receipt A4 and 80mm still build', () async {
    for (final (String name, ReceiptPaperSize size) in <(String, ReceiptPaperSize)>[
      ('a4', ReceiptPaperSize.a4),
      ('mm80', ReceiptPaperSize.mm80),
      ('mm58', ReceiptPaperSize.mm58),
    ]) {
      for (final int lines in <int>[2, 6, 14]) {
        final Uint8List pdf = await PdfPurchaseReceiptBuilder.build(
          receipt: _receipt(lines: lines),
          size: size,
        );
        await File('/downloads/print_po_${name}_$lines.pdf')
            .writeAsBytes(pdf);
        expect(pdf.length, greaterThan(1000));
      }
    }
  });

  test('shift report thermal 80mm still builds', () async {
    final List<CashTransaction> txs = <CashTransaction>[
      _tx('t1', 2000, direction: CashDirection.inFlow, sourceType: 'sale', at: _day),
      _tx('t2', 120, direction: CashDirection.outFlow, sourceType: 'sale_return', at: _day),
      _tx('t3', 42, direction: CashDirection.outFlow, sourceType: 'supplier_payment', at: _day),
      _tx('t4', 57.50, direction: CashDirection.outFlow, sourceType: 'expense', at: _day),
    ];
    final ShiftTotals totals = computeShiftTotals(txs);
    // نفس قاعدة A4: المعدود هو الرقم الوحيد المكتوب بالإيد، والباقي محسوب.
    const double opening = 500;
    const double counted = 2260;
    final double expected = totals.expectedFrom(opening);
    final double diff = counted - expected;
    expect(expected, 500 + 2000 - 120 - 42 - 57.50);
    expect(diff, counted - expected);
    final Uint8List pdf = await PdfShiftReportThermalBuilder.build(
      shift: _shift(),
      transactions: txs,
      cashierName: 'أحمد سيد',
      expected: expected,
      actual: counted,
      diff: diff,
      totals: totals,
      size: ReceiptPaperSize.mm80,
      companyName: 'شركة الديمو',
      branchName: 'الفرع الرئيسي',
    );
    await File('/downloads/print_shift_mm80.pdf').writeAsBytes(pdf);
    expect(pdf.length, greaterThan(1000));
  });

  test('shift report A4 with the full breakdown still builds', () async {
    final List<CashTransaction> txs = <CashTransaction>[
      _tx('t1', 2000, direction: CashDirection.inFlow, sourceType: 'sale', at: _day),
      _tx('t2', 120, direction: CashDirection.outFlow, sourceType: 'sale_return', at: _day),
      _tx('t3', 42, direction: CashDirection.outFlow, sourceType: 'supplier_payment', at: _day),
      _tx('t4', 57.50, direction: CashDirection.outFlow, sourceType: 'expense', at: _day),
    ];
    final ShiftTotals totals = computeShiftTotals(txs);
    // كل رقم محسوب من نفس الدالة — مفيش رقم مكتوب بالإيد غير المعدود.
    const double opening = 500;
    const double counted = 2260;
    final double expected = totals.expectedFrom(opening);
    final double diff = counted - expected;

    final Map<String, String> labels = <String, String>{
      'sale': 'بيع',
      'sale_return': 'مرتجع بيع',
      'supplier_payment': 'دفعة مورد',
      'expense': 'مصروف',
    };

    final ReportDocument doc = ReportDocument(
      title: 'تقرير وردية',
      companyName: 'شركة الديمو',
      branchName: 'الفرع الرئيسي',
      generatedAt: _day,
      periodLabel: 'وردية تجريبية',
      sections: <ReportSection>[
        ReportSection(
          title: 'ملخص الوردية',
          kpis: <ReportKpi>[
            const ReportKpi(label: 'الكاشير', value: 'أحمد سيد'),
            const ReportKpi(label: 'الافتتاحي', value: '500.00'),
            ReportKpi(
              label: 'صافي النقد',
              value: AppFormatters.moneyPlain(totals.netCash),
              emphasized: true,
            ),
            ReportKpi(
              label: 'المتوقع',
              value: AppFormatters.moneyPlain(expected),
            ),
            ReportKpi(
              label: 'الفعلي (المعدود)',
              value: AppFormatters.moneyPlain(counted),
            ),
            ReportKpi(
              label: 'الفرق',
              value: AppFormatters.moneyPlain(diff),
              emphasized: true,
            ),
          ],
        ),
        ReportSection(
          title: 'تفصيل النقد',
          table: ReportTable(
            headers: const <String>['البند', 'وارد', 'صادر'],
            flex: const <double>[3, 1, 1],
            rows: <List<String>>[
              for (final ShiftCashLine line in totals.cashLines)
                <String>[
                  line.label,
                  line.incoming
                      ? AppFormatters.moneyPlain(line.amount)
                      : '—',
                  line.incoming
                      ? '—'
                      : AppFormatters.moneyPlain(line.amount),
                ],
            ],
          ),
        ),
        ReportSection(
          title: 'تفاصيل الحركات (${txs.length})',
          table: ReportTable(
            headers: const <String>['النوع', 'الحساب', 'وارد', 'صادر'],
            flex: const <double>[2, 2, 1, 1],
            rows: <List<String>>[
              for (final CashTransaction tx in txs)
                <String>[
                  labels[tx.sourceType] ?? tx.sourceType,
                  tx.accountName,
                  tx.direction == CashDirection.inFlow
                      ? AppFormatters.moneyPlain(tx.amount)
                      : '—',
                  tx.direction == CashDirection.outFlow
                      ? AppFormatters.moneyPlain(tx.amount)
                      : '—',
                ],
            ],
          ),
        ),
      ],
    );
    final Uint8List pdf = await PdfReportBuilder.build(
      document: doc,
      style: const PrintStyleSettings.defaults(),
      size: ReceiptPaperSize.a4,
    );
    await File('/downloads/print_shift_a4.pdf').writeAsBytes(pdf);
    expect(pdf.length, greaterThan(1000));
    // الحساب مقفول: صافي + افتتاحي = متوقع، ومعدود − متوقع = الفرق.
    expect(expected, 500 + 2000 - 120 - 42 - 57.50);
    expect(diff, counted - expected);
  });
}
