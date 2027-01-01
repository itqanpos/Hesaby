// test/core/printing/web_thermal_paper_size_test.dart
//
// على الويب الورقة اللي بتتطبع هي مستند الـPDF نفسه: مقاس صفحته هو مقاس
// الورق، وهامشه هو هامش الورق. فلو صفحة الإيصال مش ٨٠ مم بالظبط، الطباعة
// بتطلع A4 (أو مقطوعة) مهما عملنا في المتصفح.
//
// الاختبار ده بيقرا `/MediaBox` من الـPDF الناتج — نفس الرقم اللي المتصفح
// والطابعة بيقروا منه المقاس — ويتأكد إنه ٨٠ مم للإيصال، وإن A4 لسه A4.

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart';
import 'package:hesabi/features/pos/domain/entities/receipt.dart';
import 'package:hesabi/features/settings/domain/entities/print_style_settings.dart';

/// ٨٠ مم بالنقط (1pt = 1/72 inch).
const double _mm = 72 / 25.4;
const double _eightyMmPt = 80 * _mm;
const double _a4WidthPt = 595.28;

Receipt _receipt() => Receipt(
      saleId: 's1',
      invoiceNumber: 'INV-2026-0184',
      dateTime: DateTime(2026, 12, 31, 13, 30),
      companyName: 'شركة محمد',
      branchName: 'الفرع الرئيسي',
      companyAddress: 'المنشية',
      companyPhone: '0153188455',
      cashierName: 'محمد السنباطي',
      customerName: 'أحمد علي حسن',
      customerPhone: '01001234567',
      lines: const <ReceiptLine>[
        ReceiptLine(
          productName: 'صنف رقم 1',
          unitName: 'كيلو',
          quantity: 1,
          unitPrice: 10,
          lineTotal: 10,
        ),
      ],
      subtotal: 10,
      discount: 0,
      taxAmount: 0,
      total: 10,
      paidAmount: 10,
      payments: const <ReceiptPayment>[
        ReceiptPayment(method: 'cash', amount: 10),
      ],
      showCurrencySymbol: false,
      showQrOnPrint: false,
    );

/// عرض أول صفحة في الـPDF، من `/MediaBox`.
double _firstPageWidthPt(Uint8List pdf) {
  final String raw = String.fromCharCodes(pdf);
  final RegExp pattern = RegExp(
    r'/MediaBox\s*\[\s*0(?:\.0+)?\s+0(?:\.0+)?\s+([0-9.]+)\s+([0-9.]+)\s*\]',
  );
  final RegExpMatch? match = pattern.firstMatch(raw);
  final int head = raw.length < 400 ? raw.length : 400;
  expect(
    match,
    isNotNull,
    reason: 'مفيش MediaBox في أول 400 حرف: ${raw.substring(0, head)}',
  );
  return double.parse(match!.group(1)!);
}

void main() {
  const PrintStyleSettings style = PrintStyleSettings.defaults();

  test('إيصال ٨٠ مم: صفحة الـPDF بعرض ٨٠ مم بالظبط', () async {
    final Uint8List pdf = await PdfReceiptBuilder.build(
      receipt: _receipt(),
      size: ReceiptPaperSize.mm80,
      style: style,
    );
    expect(_firstPageWidthPt(pdf), closeTo(_eightyMmPt, 0.5));
  });

  test('A4 لسه A4 — الاختيار الصريح مااتغيّرش', () async {
    final Uint8List pdf = await PdfReceiptBuilder.build(
      receipt: _receipt(),
      size: ReceiptPaperSize.a4,
      style: style,
    );
    expect(_firstPageWidthPt(pdf), closeTo(_a4WidthPt, 1));
  });

  test('مقاس الرول اللي بيتسلّم للمتصفح', () {
    expect(ReceiptPaperSize.mm80.rollWidthMm, 80);
    expect(ReceiptPaperSize.mm58.rollWidthMm, 58);
    expect(ReceiptPaperSize.a4.rollWidthMm, isNull);
  });
}
