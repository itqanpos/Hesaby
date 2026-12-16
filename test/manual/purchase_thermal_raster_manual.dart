// Manual harness — NOT named *_test.dart on purpose, so CI never picks it up.
//
// يبني PDF فاتورة مشتريات حقيقي بنفس مسار الطباعة، ويكتبه على القرص. بعدها
// بنرسمه بنفس الـdpi اللي `ThermalPdfPrinter` بيستخدمه للورق 80 مم (182)،
// فالصورة الناتجة هي نفس البكسلات اللي بتوصل للطابعة الحرارية.
//
//   flutter test --update-goldens test/manual/purchase_thermal_raster_manual.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import 'package:hesabi/features/pos/data/services/thermal_pdf_printer.dart';
import 'package:hesabi/features/purchases/data/services/pdf_purchase_receipt_builder.dart';
import 'package:hesabi/features/purchases/domain/entities/purchase_receipt.dart';

void main() {
  test('build purchase receipt PDF for thermal raster check', () async {
    final PurchaseReceipt receipt = PurchaseReceipt(
      purchaseId: 'p-1',
      invoiceNumber: 'PUR-2026-0042',
      purchaseDate: DateTime(2026, 12, 16, 9, 30),
      companyName: 'شركة محمد للتجارة',
      branchName: 'الفرع الرئيسي',
      supplierName: 'مؤسسة النور للتوريدات',
      lines: const <PurchaseReceiptLine>[
        PurchaseReceiptLine(
          productName: 'سكر أبيض 1 كجم',
          unitName: 'كرتونة',
          quantity: 12,
          unitCost: 45.50,
          lineTotal: 546.00,
        ),
        PurchaseReceiptLine(
          productName: 'زيت ذرة 1 لتر',
          unitName: 'كرتونة',
          quantity: 6,
          unitCost: 92.75,
          lineTotal: 556.50,
        ),
        PurchaseReceiptLine(
          productName: 'شاي عالي الجودة 250 جم',
          unitName: 'علبة',
          quantity: 24,
          unitCost: 18.25,
          lineTotal: 438.00,
        ),
      ],
      subtotal: 1540.50,
      discount: 40.50,
      taxAmount: 210.00,
      total: 1710.00,
      status: 'confirmed',
    );

    final Uint8List pdf = await PdfPurchaseReceiptBuilder.build(
      receipt: receipt,
      size: ReceiptPaperSize.mm80,
    );

    final File out = File('/downloads/purchase-thermal-source.pdf');
    await out.writeAsBytes(pdf);
    // ignore: avoid_print
    print('PDF bytes: ${pdf.length} -> ${out.path}');
    // ignore: avoid_print
    print('thermal dpi for 576 dots: ${ThermalPdfPrinter.dpiForWidth(576)}');

    expect(pdf.length, greaterThan(1000));
  });
}
