// Manual render harness for the products-only price quote.
//
//   flutter test test/manual/quote_render_manual.dart
//   pdftoppm -r 110 -png /tmp/quote-a4.pdf /tmp/quote-a4
//   pdftoppm -r 200 -png /tmp/quote-80mm.pdf /tmp/quote-80mm
//
// Writes the real A4 and 80mm PDFs the export button produces.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import 'package:hesabi/features/reports/data/services/pdf_report_builder.dart';
import 'package:hesabi/features/reports/domain/entities/report_document.dart';

const List<List<String>> _rows = <List<String>>[
  <String>['زيت عافية عباد الشمس 1 لتر', 'كرتونة', '210.00 ج.م'],
  <String>['سكر السويس 1 كجم', 'شوال', '480.00 ج.م'],
  <String>['شاي العروسة 250 جرام', 'كرتونة', '315.00 ج.م'],
  <String>['أرز أبو كاس 5 كجم', 'شيكارة', '265.00 ج.م'],
  <String>['مكرونة الملكة 400 جرام', 'كرتونة', '96.00 ج.م'],
  <String>['صلصة الطيب 320 جرام', 'كرتونة', '132.00 ج.م'],
  <String>['مسحوق أريال 4 كجم', 'كرتونة', '395.00 ج.م'],
  <String>['مناديل فاين 550 ورقة', 'كرتونة', '168.00 ج.م'],
];

ReportDocument _quote() => ReportDocument(
      title: 'عرض أسعار',
      companyName: 'شركة محمود للتجارة',
      generatedAt: DateTime(2026, 12, 8),
      headerStyle: ReportHeaderStyle.companyAndTitle,
      sections: <ReportSection>[
        ReportSection(
          table: ReportTable(
            headers: const <String>['السعر', 'الوحدة', 'الصنف'],
            flex: const <double>[1.0, 0.9, 2.6],
            thermalLabelColumn: 2,
            thermalValueColumn: 0,
            thermalDetailColumn: 1,
            // مطابق لصفحة عرض الأسعار: اسم الصنف يمين خليته، والجدول
            // بيتطبع على 80 مم كسطور.
            rightAlignedColumns: const <int>[2],
            thermalTable: true,
            thermalColumnWidths: const <double>[18, 13, 0],
            rows: <List<String>>[
              for (final List<String> row in _rows)
                <String>[row[2], row[1], row[0]],
            ],
          ),
        ),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('render the products-only quote', () async {
    final List<int> a4 = await PdfReportBuilder.build(document: _quote());
    File('/tmp/quote-a4.pdf').writeAsBytesSync(a4);
    final List<int> r80 = await PdfReportBuilder.build(
      document: _quote(),
      size: ReceiptPaperSize.mm80,
    );
    File('/tmp/quote-80mm.pdf').writeAsBytesSync(r80);
    // ignore: avoid_print
    print('WROTE a4=${a4.length}B 80mm=${r80.length}B');
  }, timeout: const Timeout(Duration(seconds: 60)));
}
