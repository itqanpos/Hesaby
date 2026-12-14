// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
//   flutter test test/manual/stock_count_sheet_pdf_manual.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/inventory/domain/entities/stock_count.dart';
import 'package:hesabi/features/inventory/presentation/widgets/stock_count_sheet_document.dart';
import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart';
import 'package:hesabi/features/reports/data/services/pdf_report_builder.dart';
import 'package:hesabi/features/reports/domain/entities/report_document.dart';
import 'package:hesabi/features/settings/domain/entities/print_style_settings.dart';

StockCountItem _item(String name, double expected, double? actual) =>
    StockCountItem(
      id: name,
      companyId: 'preview',
      sessionId: 'session',
      productId: 'p-$name',
      expectedQuantity: expected,
      actualQuantity: actual,
      productName: name,
      unitName: 'قطعة',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('render stock count sheet PDF (A4 + 80mm)', () async {
    final ReportDocument? document = buildStockCountDocument(
      session: StockCountSession(
        id: 'session',
        companyId: 'preview',
        branchId: 'branch',
        status: 'in_progress',
        startedAt: DateTime(2026, 12, 14, 9, 15),
      ),
      items: <StockCountItem>[
        _item('زبادي 250 جم', 24, 22),
        _item('جبنة بيضاء كجم', 12.5, 12.5),
        _item('عصير مانجو 1 لتر', 8, 6),
        _item('أرز مصري 5 كجم', 4, null),
      ],
      companyName: 'مؤسسة النور للتجارة',
      branchName: 'الفرع الرئيسي',
    );
    expect(document, isNotNull);

    const PrintStyleSettings style = PrintStyleSettings.defaults();
    for (final ReceiptPaperSize size in <ReceiptPaperSize>[
      ReceiptPaperSize.a4,
      ReceiptPaperSize.mm80,
    ]) {
      final Uint8List bytes = await PdfReportBuilder.build(
        document: document!,
        style: style,
        size: size,
      );
      final String path =
          '/tmp/stock-count-${size == ReceiptPaperSize.a4 ? 'a4' : '80mm'}.pdf';
      File(path).writeAsBytesSync(bytes);
      // ignore: avoid_print
      print('wrote $path (${bytes.length} bytes)');
    }
  });
}
