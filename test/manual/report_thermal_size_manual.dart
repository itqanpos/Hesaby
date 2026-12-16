// Manual harness — يتحقق من مقاس الورق اللي `PdfReportBuilder` بيطلعه
// لما يختار المستخدم «حراري 80 مم» في ديالوج التصدير.
//
//   flutter test --no-pub test/manual/report_thermal_size_manual.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import 'package:hesabi/features/reports/data/services/pdf_report_builder.dart';
import 'package:hesabi/features/reports/domain/entities/report_document.dart';

void main() {
  test('report thermal page size', () async {
    final ReportDocument doc = ReportDocument(
      title: 'تقارير الخزنة',
      companyName: 'شركة اختبار',
      generatedAt: DateTime(2026, 12, 16, 11, 0),
      periodLabel: 'اليوم',
      sections: <ReportSection>[
        ReportSection(
          title: 'الحركات',
          kpis: const <ReportKpi>[
            ReportKpi(label: 'وارد', value: '1000.00'),
          ],
          table: const ReportTable(
            headers: <String>['النوع', 'المبلغ'],
            flex: <double>[2, 1],
            rows: <List<String>>[
              <String>['بيع', '600.00'],
              <String>['مصروف', '120.00'],
            ],
          ),
        ),
      ],
    );

    for (final ReceiptPaperSize size in <ReceiptPaperSize>[
      ReceiptPaperSize.mm80,
      ReceiptPaperSize.a4,
    ]) {
      final Uint8List pdf = await PdfReportBuilder.build(
        document: doc,
        size: size,
      );
      final String name = size == ReceiptPaperSize.mm80 ? 'mm80' : 'a4';
      await File('/downloads/report-size-$name.pdf').writeAsBytes(pdf);
      // ignore: avoid_print
      print('$name -> ${pdf.length} bytes');
    }
    expect(true, isTrue);
  });
}
