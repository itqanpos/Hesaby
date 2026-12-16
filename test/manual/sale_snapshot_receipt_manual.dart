// Manual harness — NOT named *_test.dart, so CI never runs it.
//
// يبني إيصال البيعة INV-2026-5356 بالرصيد السابق 603 والمتبقي 0 — نفس اللي
// `buildReprintReceipt` بيبنيه لما الفاتورة معاها لقطة رصيد — ويكتب الـPDF.
//
// الأرقام من وصف الـCTO للصف الحقيقي، مش قراءة مباشرة من القاعدة:
// total 95.00، previous 603.00، paid 698.00، new 0.00 (المطلوب 698.00).
//
//   flutter test --no-pub test/manual/sale_snapshot_receipt_manual.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart';
import 'package:hesabi/features/pos/domain/entities/receipt.dart';

void main() {
  test('printed receipt carries the balance snapshot', () async {
    final Receipt receipt = Receipt(
      saleId: 'sale-5356',
      invoiceNumber: 'INV-2026-5356',
      dateTime: DateTime(2026, 12, 16, 10, 8),
      companyName: 'شركة اختبار — Instinct',
      branchName: 'الفرع الرئيسي',
      customerName: 'أحمد السيد',
      cashierName: 'محمد السنباطي',
      lines: const <ReceiptLine>[
        ReceiptLine(
          productName: 'سكر أبيض 1 كجم',
          unitName: 'كرتونة',
          quantity: 1,
          unitPrice: 95,
          lineTotal: 95,
        ),
      ],
      subtotal: 95,
      discount: 0,
      taxAmount: 0,
      total: 95,
      paidAmount: 698,
      payments: const <ReceiptPayment>[
        ReceiptPayment(method: 'cash', amount: 698),
      ],
      previousBalance: 603,
      newBalance: 0,
    );

    final Uint8List pdf = await PdfReceiptBuilder.build(
      receipt: receipt,
      size: ReceiptPaperSize.mm80,
    );
    await File('/downloads/sale-snapshot-receipt-source.pdf').writeAsBytes(pdf);
    // ignore: avoid_print
    print('receipt pdf bytes: ${pdf.length}');
    expect(pdf.length, greaterThan(1000));
  });
}
