// The export path behind every print / share button.
//
// Two things used to break it on the deployed web app:
//   * the Cairo fonts were not bundled, so every export waited on a network
//     download with no timeout;
//   * a table longer than one A4 page was one unbreakable widget inside
//     `pw.MultiPage`. Its "too tall" guard lives in an `assert`, so a release
//     build looped forever instead of failing, and the dialog spun with no file.
import 'dart:typed_data';

import 'package:flutter/services.dart' show ByteData, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import 'package:hesabi/features/reports/data/services/pdf_report_builder.dart';
import 'package:hesabi/features/reports/domain/entities/report_document.dart';

ReportDocument _quote(int productCount) => ReportDocument(
      title: 'عرض أسعار',
      companyName: 'شركة محمود',
      generatedAt: DateTime(2026, 12, 8),
      sections: <ReportSection>[
        ReportSection(
          title: 'الأصناف',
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
            rows: <List<String>>[
              for (int i = 0; i < productCount; i++)
                <String>[
                  '${i + 1}',
                  'صنف رقم $i',
                  'كرتونة',
                  '2',
                  '50.00 ج.م',
                  '100.00 ج.م',
                ],
            ],
          ),
        ),
      ],
    );

void _expectPdf(Uint8List bytes) {
  expect(bytes.length, greaterThan(1000));
  expect(String.fromCharCodes(bytes.sublist(0, 4)), '%PDF');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the Cairo fonts ship with the app, so an export needs no network',
      () async {
    final ByteData regular =
        await rootBundle.load('assets/fonts/Cairo-Regular.ttf');
    final ByteData bold = await rootBundle.load('assets/fonts/Cairo-Bold.ttf');
    expect(regular.lengthInBytes, greaterThan(40000));
    expect(bold.lengthInBytes, greaterThan(40000));
  });

  test('A4 export of a quote longer than one page produces a PDF', () async {
    _expectPdf(await PdfReportBuilder.build(document: _quote(60)));
  }, timeout: const Timeout(Duration(seconds: 60)));

  test('80mm export of a quote longer than one page produces a PDF', () async {
    _expectPdf(
      await PdfReportBuilder.build(
        document: _quote(60),
        size: ReceiptPaperSize.mm80,
      ),
    );
  }, timeout: const Timeout(Duration(seconds: 60)));
}
