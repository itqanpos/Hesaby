import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart';
import 'package:hesabi/features/pos/domain/entities/receipt.dart';
import 'package:hesabi/features/settings/domain/entities/company_settings.dart';
import 'package:hesabi/features/settings/domain/entities/print_style_settings.dart';

void main() {
  test('carton receipt probe', () async {
    final Receipt receipt = Receipt(
      saleId: 's1',
      invoiceNumber: 'INV-2026-0190',
      dateTime: DateTime(2026, 12, 27, 10, 30),
      companyName: 'شركة محمد',
      branchName: 'الفرع الرئيسي',
      companyAddress: 'المنشيه',
      companyPhone: '0153188455',
      cashierName: 'محمد السنباطي',
      customerName: 'أحمد علي حسن',
      customerPhone: '01001234567',
      lines: const <ReceiptLine>[
        ReceiptLine(
          productName: 'أرز مصري',
          unitName: 'كيس',
          quantity: 2,
          unitPrice: 30,
          lineTotal: 60,
        ),
        ReceiptLine(
          productName: 'كرتونة مشكّلة',
          unitName: 'كرتونة',
          quantity: 1,
          unitPrice: 150,
          lineTotal: 150,
          contentsLabel:
              '2 سكر بلدي · 1 أرز مصري · 1 زيتون أسود · 3 شاي العروسة · 2 مكرونة',
        ),
      ],
      subtotal: 210,
      discount: 0,
      taxAmount: 0,
      total: 210,
      paidAmount: 210,
      payments: const <ReceiptPayment>[
        ReceiptPayment(method: 'cash', amount: 210),
      ],
      previousBalance: 0,
      newBalance: 0,
      showCurrencySymbol: false,
      showQrOnPrint: false,
      footer: 'شكرًا لتعاملكم معنا',
    );
    final List<int> bytes = await PdfReceiptBuilder.build(
      receipt: receipt,
      size: ReceiptPaperSize.mm80,
      style: const PrintStyleSettings(
        fontScale: 1.30,
        fontWeight: PrintFontWeight.bold,
      ),
    );
    await File('/downloads/carton-receipt.pdf').writeAsBytes(bytes);
  });
}
