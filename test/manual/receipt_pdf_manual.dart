// Manual render harness — NOT named *_test.dart, so CI never runs it.
//   flutter test test/manual/receipt_pdf_manual.dart
// بيولّد إيصال 80مم حقيقي في /downloads عشان نفحص الطول والـQR بالعين.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart';
import 'package:hesabi/features/pos/domain/entities/receipt.dart';

void main() {
  test('build 80mm receipt pdf', () async {
    final Receipt receipt = Receipt(
      saleId: 'sale-1',
      invoiceNumber: 'INV-2026-0058',
      dateTime: DateTime(2026, 12, 14, 20, 12),
      companyName: 'شركة اختبار',
      branchName: 'الرئيسي',
      cashierName: 'أحمد',
      lines: const <ReceiptLine>[
        ReceiptLine(
          productName: 'أرز مصري 1 كيلو',
          unitName: 'كيلو',
          quantity: 1,
          unitPrice: 32,
          lineTotal: 32,
        ),
      ],
      subtotal: 32,
      discount: 0,
      taxAmount: 0,
      total: 32,
      paidAmount: 32,
      showCurrencySymbol: true,
    );

    final Uint8List bytes = await PdfReceiptBuilder.build(
      receipt: receipt,
      size: ReceiptPaperSize.mm80,
    );
    File('/downloads/receipt-80mm-check.pdf').writeAsBytesSync(bytes);
    // ignore: avoid_print
    print('written ${bytes.length} bytes');
  });
}
