// Manual render harness — NOT named *_test.dart, so CI never runs it.
//   flutter test test/manual/receipt_pdf_manual.dart
// بيولّد إيصالات 80مم حقيقية في /downloads عشان نفحص الطول والـQR
// والمبالغ (كسور + رمز العملة) وسطر الخصم بالعين.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart';
import 'package:hesabi/features/pos/domain/entities/receipt.dart';

Receipt _base({
  required String invoiceNumber,
  required double subtotal,
  required double discount,
  required double total,
  required double paid,
  required List<ReceiptPayment> payments,
  int items = 1,
  bool showQr = true,
}) {
  return Receipt(
    saleId: 'sale-$invoiceNumber',
    invoiceNumber: invoiceNumber,
    dateTime: DateTime(2026, 12, 14, 20, 12),
    companyName: 'شركة اختبار',
    branchName: 'الرئيسي',
    cashierName: 'أحمد',
    lines: List<ReceiptLine>.generate(
      items,
      (int i) => ReceiptLine(
        productName: 'أرز مصري ${i + 1} كيلو',
        unitName: 'كيلو',
        quantity: 1,
        unitPrice: subtotal / items,
        lineTotal: subtotal / items,
      ),
    ),
    subtotal: subtotal,
    discount: discount,
    taxAmount: 0,
    total: total,
    paidAmount: paid,
    payments: payments,
    showCurrencySymbol: true,
    showQrOnPrint: showQr,
  );
}

void main() {
  test('build 80mm receipt pdfs', () async {
    // 1) فاتورة كاش: المفروض تطلع «طريقة الدفع: نقدي» + «32.00 ج.م».
    final Receipt cash = _base(
      invoiceNumber: 'INV-2026-0058',
      subtotal: 32,
      discount: 0,
      total: 32,
      paid: 32,
      payments: const <ReceiptPayment>[
        ReceiptPayment(method: 'cash', amount: 32),
      ],
    );
    final Uint8List cashBytes = await PdfReceiptBuilder.build(
      receipt: cash,
      size: ReceiptPaperSize.mm80,
    );
    File('/downloads/receipt-80mm-check.pdf').writeAsBytesSync(cashBytes);

    // 2) فاتورة بخصم 10%: المفروض يظهر سطر «الخصم  - 10.00 ج.م».
    final Receipt discounted = _base(
      invoiceNumber: 'INV-2026-0060',
      subtotal: 100,
      discount: 10,
      total: 90,
      paid: 90,
      payments: const <ReceiptPayment>[
        ReceiptPayment(method: 'cash', amount: 90),
      ],
    );
    final Uint8List discountBytes = await PdfReceiptBuilder.build(
      receipt: discounted,
      size: ReceiptPaperSize.mm80,
    );
    File('/downloads/receipt-80mm-discount.pdf').writeAsBytesSync(discountBytes);

    // 3) آجل حقيقي: مفيش سطور دفع ومدفوع صفر — لازم يطلع «آجل».
    final Receipt credit = _base(
      invoiceNumber: 'INV-2026-0061',
      subtotal: 32,
      discount: 0,
      total: 32,
      paid: 0,
      payments: const <ReceiptPayment>[],
    );
    final Uint8List creditBytes = await PdfReceiptBuilder.build(
      receipt: credit,
      size: ReceiptPaperSize.mm80,
    );
    File('/downloads/receipt-80mm-credit.pdf').writeAsBytesSync(creditBytes);

    // 4) خمسة أصناف: الطول لازم يكبر مع المحتوى والـQR يفضل ظاهر.
    final Receipt many = _base(
      invoiceNumber: 'INV-2026-0062',
      subtotal: 160,
      discount: 0,
      total: 160,
      paid: 160,
      items: 5,
      payments: const <ReceiptPayment>[
        ReceiptPayment(method: 'cash', amount: 160),
      ],
    );
    File('/downloads/receipt-80mm-five.pdf').writeAsBytesSync(
      await PdfReceiptBuilder.build(receipt: many, size: ReceiptPaperSize.mm80),
    );

    // 5) الإعداد show_qr_on_print = false: مفيش QR ولا مساحة محجوزة له.
    final Receipt noQr = _base(
      invoiceNumber: 'INV-2026-0063',
      subtotal: 32,
      discount: 0,
      total: 32,
      paid: 32,
      showQr: false,
      payments: const <ReceiptPayment>[
        ReceiptPayment(method: 'cash', amount: 32),
      ],
    );
    File('/downloads/receipt-80mm-noqr.pdf').writeAsBytesSync(
      await PdfReceiptBuilder.build(receipt: noQr, size: ReceiptPaperSize.mm80),
    );

    // ignore: avoid_print
    print('cash=${cashBytes.length} discount=${discountBytes.length} '
        'credit=${creditBytes.length}');
  });
}
