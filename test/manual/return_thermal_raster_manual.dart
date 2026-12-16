// Manual harness — NOT named *_test.dart on purpose, so CI never picks it up.
//
// يبني PDF إيصال مرتجع بيع بنفس مسار الطباعة ويكتبه على القرص. بعدها بنرسمه
// بنفس الـdpi اللي الطباعة الحرارية بتستخدمه للورق 80 مم (182)، فالصورة
// الناتجة هي نفس البكسلات اللي بتوصل للطابعة.
//
//   flutter test --no-pub test/manual/return_thermal_raster_manual.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import 'package:hesabi/features/pos/data/services/thermal_pdf_printer.dart';
import 'package:hesabi/features/sales/data/services/pdf_return_builder.dart';
import 'package:hesabi/features/sales/domain/entities/return_receipt.dart';

void main() {
  test('build sale return PDF for thermal raster check', () async {
    final ReturnReceipt receipt = ReturnReceipt(
      returnId: 'r-1',
      returnNumber: 'RET-2026-0017',
      dateTime: DateTime(2026, 12, 16, 10, 5),
      companyName: 'شركة محمد للتجارة',
      branchName: 'الفرع الرئيسي',
      customerName: 'أحمد السيد',
      cashierName: 'محمد',
      saleInvoiceNumber: 'INV-2026-5347',
      lines: const <ReturnReceiptLine>[
        ReturnReceiptLine(
          productName: 'سكر أبيض 1 كجم',
          unitName: 'كرتونة',
          quantity: 2,
          unitPrice: 45.50,
          lineTotal: 91.00,
        ),
        ReturnReceiptLine(
          productName: 'زيت ذرة 1 لتر',
          unitName: 'كرتونة',
          quantity: 1,
          unitPrice: 92.75,
          lineTotal: 92.75,
        ),
      ],
      netAmount: 183.75,
      taxAmount: 25.72,
      total: 209.47,
      cashRefundAmount: 209.47,
      creditAmount: 0,
      refundMethodLabel: 'استرداد نقدي',
    );

    final Uint8List pdf = await PdfReturnBuilder.build(
      receipt: receipt,
      size: ReceiptPaperSize.mm80,
    );

    final File out = File('/downloads/return-thermal-source.pdf');
    await out.writeAsBytes(pdf);
    // ignore: avoid_print
    print('PDF bytes: ${pdf.length} -> ${out.path}');
    // ignore: avoid_print
    print('thermal dpi for 576 dots: ${ThermalPdfPrinter.dpiForWidth(576)}');

    expect(pdf.length, greaterThan(1000));
  });
}
