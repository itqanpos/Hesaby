import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart';
import 'package:hesabi/features/pos/domain/entities/receipt.dart';
import 'package:hesabi/features/settings/domain/entities/company_settings.dart';
import 'package:hesabi/features/settings/domain/entities/print_style_settings.dart';

ReceiptLine _line(int i) => ReceiptLine(
      productName: 'صنف رقم $i',
      unitName: 'كيلو',
      quantity: 1,
      unitPrice: 10,
      lineTotal: 10,
    );

/// أسوأ حالة: ٨ أصناف + خصم + ضريبة + رصيد سابق + دفعة + QR + فوتر.
Receipt _worstCase({bool qr = true, bool footer = true}) => Receipt(
      saleId: 's1',
      invoiceNumber: 'INV-2026-0184',
      dateTime: DateTime(2026, 12, 27, 6, 33),
      companyName: 'شركة محمد',
      branchName: 'الفرع الرئيسي',
      companyAddress: 'المنشيه',
      companyPhone: '0153188455',
      cashierName: 'محمد السنباطي',
      customerName: 'أحمد علي حسن',
      customerPhone: '01001234567',
      lines: <ReceiptLine>[for (int i = 1; i <= 8; i++) _line(i)],
      subtotal: 80,
      discount: 10,
      taxAmount: 5,
      total: 75,
      paidAmount: 179,
      payments: const <ReceiptPayment>[
        ReceiptPayment(method: 'cash', amount: 179),
      ],
      previousBalance: 102,
      newBalance: -2,
      showCurrencySymbol: false,
      showQrOnPrint: qr,
      footer: footer ? 'شكرًا لتعاملكم معنا' : null,
    );

void main() {
  const PrintStyleSettings style = PrintStyleSettings(
    fontScale: 1.30,
    fontWeight: PrintFontWeight.bold,
  );

  test('طول الورقة محسوب من المحتوى، فمفيش حاجة بتقع', () async {
    final Receipt receipt = _worstCase();
    final double content = await PdfReceiptBuilder.measurePageHeight(
      receipt: receipt,
      size: ReceiptPaperSize.mm80,
      style: style,
    );

    // المحتوى لازم يشمل الفوتر (سطر 12مم على الأقل) وصندوق الإجماليات
    // (6 سطور على الأقل) — مش مجرد الهيدر والجدول.
    expect(content, greaterThan(250 * 3.7795));

    final Uint8List pdf = await PdfReceiptBuilder.build(
      receipt: receipt,
      size: ReceiptPaperSize.mm80,
      style: style,
    );
    // ignore: avoid_print
    print('PDF bytes: ${pdf.length}');
    expect(pdf.length, greaterThan(2000));
  });

  test('الـQR بيدخل في الطول المحسوب', () async {
    final double withQr = await PdfReceiptBuilder.measurePageHeight(
      receipt: _worstCase(),
      size: ReceiptPaperSize.mm80,
      style: style,
    );
    final double withoutQr = await PdfReceiptBuilder.measurePageHeight(
      receipt: _worstCase(qr: false),
      size: ReceiptPaperSize.mm80,
      style: style,
    );
    expect(withQr - withoutQr, greaterThan(15 * 3.7795));
  });

  test('الفوتر بيدخل في الطول المحسوب', () async {
    final double withFooter = await PdfReceiptBuilder.measurePageHeight(
      receipt: _worstCase(footer: true),
      size: ReceiptPaperSize.mm80,
      style: style,
    );
    final double withoutFooter = await PdfReceiptBuilder.measurePageHeight(
      receipt: _worstCase(footer: false),
      size: ReceiptPaperSize.mm80,
      style: style,
    );
    expect(withFooter, greaterThan(withoutFooter + 3 * 3.7795));
  });
}
