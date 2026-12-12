// test/features/pos/pdf_receipt_style_test.dart
//
// الفاتورة اللي بتطلع من قايمة الفواتير كانت بتترسم بالستايل الافتراضي ومن غير
// لوجو، لأن نافذة الطباعة ما كانتش بتمرر الاتنين. الاختبار ده بيثبت إن الستايل
// بيفرق فعلًا في الملف الناتج — يعني تمريره مش تفصيلة.

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart';
import 'package:hesabi/features/pos/domain/entities/receipt.dart';
import 'package:hesabi/features/settings/domain/entities/print_style_settings.dart';
import 'package:hesabi/features/settings/domain/entities/company_settings.dart';

Receipt _receipt() => Receipt(
      saleId: 'sale-1',
      invoiceNumber: 'INV-2026-5335',
      dateTime: DateTime(2026, 12, 12, 18, 30),
      companyName: 'شركة اختبار — Instinct',
      branchName: 'الفرع الرئيسي',
      companyPhone: '01000000000',
      lines: <ReceiptLine>[
        const ReceiptLine(
          productName: 'صنف تجريبي',
          unitName: 'قطعة',
          quantity: 2,
          unitPrice: 50,
          lineTotal: 100,
        ),
      ],
      subtotal: 100,
      discount: 0,
      taxAmount: 0,
      total: 100,
      paidAmount: 100,
      customerName: 'عميل تجريبي',
      footer: 'شكرًا لتعاملكم معنا',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the company print style changes the generated PDF', () async {
    final Uint8List withDefaults = await PdfReceiptBuilder.build(
      receipt: _receipt(),
      size: ReceiptPaperSize.mm80,
      style: const PrintStyleSettings.defaults(),
    );

    final Uint8List withCompanyStyle = await PdfReceiptBuilder.build(
      receipt: _receipt(),
      size: ReceiptPaperSize.mm80,
      style: const PrintStyleSettings(
        fontScale: 1.4,
        fontWeight: PrintFontWeight.bold,
      ),
    );

    expect(withDefaults, isNotEmpty);
    expect(withCompanyStyle, isNotEmpty);
    expect(
      withCompanyStyle,
      isNot(equals(withDefaults)),
      reason: 'لو الستايل مش بيفرق، يبقى تمريره في نافذة الطباعة بلا معنى',
    );
  });
}
