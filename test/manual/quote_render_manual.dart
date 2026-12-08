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
  <String>['1', 'زيت عافية عباد الشمس 1 لتر', 'كرتونة', '12', '210.00 ج.م', '2,520.00 ج.م'],
  <String>['2', 'سكر السويس 1 كجم', 'شوال', '5', '480.00 ج.م', '2,400.00 ج.م'],
  <String>['3', 'شاي العروسة 250 جرام', 'كرتونة', '8', '315.00 ج.م', '2,520.00 ج.م'],
  <String>['4', 'أرز أبو كاس 5 كجم', 'شيكارة', '10', '265.00 ج.م', '2,650.00 ج.م'],
  <String>['5', 'مكرونة الملكة 400 جرام', 'كرتونة', '20', '96.00 ج.م', '1,920.00 ج.م'],
  <String>['6', 'صلصة الطيب 320 جرام', 'كرتونة', '15', '132.00 ج.م', '1,980.00 ج.م'],
  <String>['7', 'مسحوق أريال 4 كجم', 'كرتونة', '6', '395.00 ج.م', '2,370.00 ج.م'],
  <String>['8', 'مناديل فاين 550 ورقة', 'كرتونة', '9', '168.00 ج.م', '1,512.00 ج.م'],
];

ReportDocument _quote() => ReportDocument(
      title: 'عرض أسعار',
      companyName: 'شركة محمود للتجارة',
      generatedAt: DateTime(2026, 12, 8),
      headerStyle: ReportHeaderStyle.companyAndTitle,
      sections: <ReportSection>[
        ReportSection(
          table: ReportTable(
            headers: const <String>[
              '#',
              'الصنف',
              'الوحدة',
              'الكمية',
              'السعر',
              'الإجمالي',
            ],
            flex: const <double>[0.4, 2.6, 0.9, 0.8, 1.0, 1.1],
            thermalLabelColumn: 1,
            thermalValueColumn: 5,
            rows: _rows,
          ),
        ),
        ReportSection(
          lines: const <ReportLine>[
            ReportLine(label: 'عدد الأصناف', value: '8'),
            ReportLine(label: 'الإجمالي', value: '17,872.00 ج.م', emphasized: true),
          ],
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
