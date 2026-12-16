// Manual harness — NOT named *_test.dart, so CI never runs it.
//
// يبني مستند «مرتجع مشتريات» على 80 مم ويكتب الـPDF. بعدها بنرسمه بـ182 dpi
// (نفس الطباعة الحرارية) للتأكد من الشكل.
//
// ⚠️ الأرقام هنا **مصنوعة للعرض** — مش صف من القاعدة. مرتجع شراء واحد
// مرتجع على شركة الاختبار (`PRET-2026-0001`) وصفوفه مش عندي، فلحد ما تيجي
// الصورة دي عرض تصميم بس. مكتوب على الصورة نفسها.
//
//   flutter test --no-pub test/manual/purchase_return_raster_manual.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import 'package:hesabi/features/purchases/data/services/pdf_purchase_return_builder.dart';
import 'package:hesabi/features/purchases/domain/entities/purchase_return.dart';
import 'package:hesabi/features/purchases/domain/entities/purchase_return_receipt.dart';

void main() {
  test('purchase return PDF at 80mm', () async {
    final PurchaseReturnReceipt receipt = PurchaseReturnReceipt(
      returnId: 'ret-1',
      returnNumber: 'PRET-2026-0002',
      returnDate: DateTime(2026, 12, 16),
      companyName: 'شركة اختبار — Instinct',
      branchName: 'الفرع الرئيسي',
      supplierName: 'مورد تجريبي',
      refundMethod: PurchaseRefundMethod.credit,
      purchaseInvoiceNumber: 'PUR-2026-0042',
      lines: const <PurchaseReturnReceiptLine>[
        PurchaseReturnReceiptLine(
          productName: 'سكر أبيض ١ كجم',
          unitName: 'كرتونة',
          quantity: 2,
          unitCost: 125,
          lineTotal: 250,
        ),
        PurchaseReturnReceiptLine(
          productName: 'زيت ذرة ١ لتر',
          unitName: 'كرتونة',
          quantity: 1,
          unitCost: 340,
          lineTotal: 340,
        ),
        PurchaseReturnReceiptLine(
          productName: 'شاي فتلة ٢٥ فتلة',
          unitName: 'علبة',
          quantity: 5,
          unitCost: 42.5,
          lineTotal: 212.5,
        ),
      ],
      total: 802.5,
      status: 'confirmed',
      notes: 'بضاعة تالفة من المورد',
    );

    final Uint8List pdf = await PdfPurchaseReturnBuilder.build(
      receipt: receipt,
      size: ReceiptPaperSize.mm80,
    );
    await File('/downloads/purchase-return-source.pdf').writeAsBytes(pdf);
    // ignore: avoid_print
    print('purchase return pdf: ${pdf.length} bytes');
    expect(pdf.length, greaterThan(1000));
  });
}
