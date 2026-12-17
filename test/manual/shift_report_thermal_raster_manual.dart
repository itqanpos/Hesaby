// Manual harness — NOT named *_test.dart, so CI never runs it.
//
// يبني تقرير وردية بنفس ReportDocument اللي شاشة تقرير الوردية بتبنيه، على
// مقاس 80 مم، ويكتب الـPDF. بعدها بنرسمه بـ182 dpi (نفس الطباعة الحرارية).
//
// الأرقام مصنوعة للعرض: وردية بافتتاحي 500.00 و4 حركات. مش صف حقيقي من
// القاعدة — مكتوب على الصورة نفسها.
//
//   flutter test --no-pub test/manual/shift_report_thermal_raster_manual.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/domain/shift_totals.dart';
import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import 'package:hesabi/features/cash/data/services/pdf_shift_report_thermal_builder.dart';

void main() {
  test('shift report PDF at 80mm', () async {
    final Shift shift = Shift(
      id: 'sh-1',
      companyId: 'company-1',
      cashierId: 'user-1',
      openedAt: DateTime(2026, 12, 16, 9, 0),
      openingBalance: 500,
      status: 'closed',
      closedAt: DateTime(2026, 12, 16, 17, 30),
    );

    CashTransaction tx(String id, String name, CashDirection dir, double amount,
            String source) =>
        CashTransaction(
          id: id,
          companyId: 'company-1',
          accountId: 'acc-1',
          accountName: name,
          accountType: CashAccountType.cash,
          direction: dir,
          amount: amount,
          sourceType: source,
          transactionDate: DateTime(2026, 12, 16, 10, 15),
          shiftId: 'sh-1',
        );

    final List<CashTransaction> txs = <CashTransaction>[
      tx('t1', 'الخزنة الرئيسية', CashDirection.inFlow, 698, 'sale'),
      tx('t2', 'الخزنة الرئيسية', CashDirection.outFlow, 30, 'sale_return'),
      tx('t3', 'الخزنة الرئيسية', CashDirection.outFlow, 120, 'expense'),
      tx('t4', 'الخزنة الرئيسية', CashDirection.inFlow, 250, 'customer_payment'),
    ];

    final Uint8List pdf = await PdfShiftReportThermalBuilder.build(
      shift: shift,
      transactions: txs,
      cashierName: 'محمد السنباطي',
      expected: 1418,
      actual: 1410,
      diff: -8,
      totals: computeShiftTotals(txs),
      size: ReceiptPaperSize.mm80,
      companyName: 'شركة اختبار — Instinct',
      branchName: 'الفرع الرئيسي',
    );
    await File('/downloads/shift-report-source.pdf').writeAsBytes(pdf);
    // ignore: avoid_print
    print('shift report pdf: ${pdf.length} bytes');
    expect(pdf.length, greaterThan(1000));
  });
}
