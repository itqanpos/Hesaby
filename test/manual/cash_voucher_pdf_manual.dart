// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
// يبني PDF سند القبض/الصرف الحقيقي (نفس buildCashVoucherDocument اللي
// الزرار بيستخدمه) بالمقاسين، عشان الشكل يتشاف قبل/بعد أي تعديل.
//
//   flutter test test/manual/cash_voucher_pdf_manual.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/widgets/cash_voucher_print.dart';
import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart';
import 'package:hesabi/features/reports/data/services/pdf_report_builder.dart';
import 'package:hesabi/features/reports/domain/entities/report_document.dart';
import 'package:hesabi/features/settings/domain/entities/print_style_settings.dart';

CashTransaction _tx(CashDirection direction) => CashTransaction(
      id: 'preview',
      companyId: 'preview',
      accountId: 'acc-1',
      accountName: 'الخزنة الرئيسية',
      accountType: CashAccountType.cash,
      direction: direction,
      amount: 1250.50,
      sourceType: 'manual',
      categoryName: 'إيراد متنوع',
      reference: 'RCV-1042',
      notes: 'تحصيل من عميل نقدي',
      transactionDate: DateTime(2026, 12, 14, 10, 30),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('render cash voucher PDFs (A4 + 80mm)', () async {
    const PrintStyleSettings style = PrintStyleSettings.defaults();

    for (final (String name, CashDirection direction) entry
        in <(String, CashDirection)>[
      ('receipt', CashDirection.inFlow),
      ('payment', CashDirection.outFlow),
    ]) {
      final ReportDocument document = buildCashVoucherDocument(
        transaction: _tx(entry.$2),
        companyName: 'مؤسسة النور للتجارة',
        branchName: 'الفرع الرئيسي',
      );

      for (final ReceiptPaperSize size in <ReceiptPaperSize>[
        ReceiptPaperSize.a4,
        ReceiptPaperSize.mm80,
      ]) {
        final Uint8List bytes = await PdfReportBuilder.build(
          document: document,
          style: style,
          size: size,
        );
        final String path =
            '/tmp/voucher-${entry.$1}-${size == ReceiptPaperSize.a4 ? 'a4' : '80mm'}.pdf';
        File(path).writeAsBytesSync(bytes);
        // ignore: avoid_print
        print('wrote $path (${bytes.length} bytes)');
      }
    }
  });
}
