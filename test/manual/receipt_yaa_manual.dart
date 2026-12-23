// Manual render harness — NOT named *_test.dart on purpose, so the CI
// `flutter test` glob never picks it up.
//
// Renders the real invoice PDF (A4) so the footer can be eyeballed: the
// company's message, then the system name under it.
//
//   flutter test test/manual/receipt_footer_pdf_manual.dart
//
// The PDF lands in /tmp/receipt_footer_preview.pdf.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart';
import 'package:hesabi/features/pos/domain/entities/receipt.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('render the invoice PDF with the footer lines', () async {
    final Receipt receipt = Receipt(
      saleId: 'yaa',
      invoiceNumber: 'INV-2026-5321',
      dateTime: DateTime(2026, 12, 11, 11, 4),
      companyName: 'مؤسسة النور للتجارة',
      branchName: 'الفرع الرئيسي',
      companyPhone: '01000000000',
      customerName: 'عميل نقدي',
      cashierName: 'كاشير 1',
      lines: <ReceiptLine>[
        const ReceiptLine(
          productName: 'شاي العروسة',
          unitName: 'قطعة',
          quantity: 2,
          unitPrice: 65,
          lineTotal: 130,
        ),
        const ReceiptLine(
          productName: 'أرز مصري',
          unitName: 'قطعة',
          quantity: 2,
          unitPrice: 15,
          lineTotal: 30,
        ),
      ],
      subtotal: 160,
      discount: 0,
      taxAmount: 0,
      total: 160,
      paidAmount: 160,
      payments: const <ReceiptPayment>[
        ReceiptPayment(method: 'cash', amount: 160),
      ],
      footer: 'شكرًا لتعاملكم معنا',
    );

    final Uint8List bytes = await PdfReceiptBuilder.build(
      receipt: receipt,
      size: ReceiptPaperSize.mm80,
    );
    File(Platform.environment['OUT'] ?? '/tmp/receipt_footer_preview.pdf').writeAsBytesSync(bytes);
    // ignore: avoid_print
    print('wrote /tmp/receipt_footer_preview.pdf (${bytes.length} bytes)');
  });
}
