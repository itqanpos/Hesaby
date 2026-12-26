// رندر إيصال بيع فيه رصيد سابق دائن — للفحص البصري بعد إصلاح الاتجاه.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/data/services/esc_pos_receipt_builder.dart';
import 'package:hesabi/features/pos/domain/entities/receipt.dart';
import 'package:hesabi/l10n/app_localizations.dart';
import 'package:hesabi/l10n/app_localizations_ar.dart';

Receipt _receipt({required double previous, required double paid}) => Receipt(
      saleId: 's1',
      invoiceNumber: 'INV-2261',
      dateTime: DateTime(2026, 12, 26, 12, 10),
      companyName: 'شركة النور للتجارة',
      branchName: 'الفرع الرئيسي',
      subtotal: 527,
      discount: 0,
      taxAmount: 79,
      total: 606,
      paidAmount: paid,
      payments: <ReceiptPayment>[
        ReceiptPayment(method: 'cash', amount: paid),
      ],
      customerName: 'أحمد محمود السيد',
      cashierName: 'منى فتحي',
      previousBalance: previous,
      newBalance: previous + 606 - paid,
      lines: const <ReceiptLine>[
        ReceiptLine(
          productName: 'زيت عافية ١ لتر',
          unitName: 'زجاجة',
          quantity: 2,
          unitPrice: 95.25,
          lineTotal: 190.50,
        ),
        ReceiptLine(
          productName: 'أرز مصري فاخر ٥ كجم',
          unitName: 'كيس',
          quantity: 1,
          unitPrice: 336.50,
          lineTotal: 336.50,
        ),
      ],
    );

Future<void> _shoot(String out, Receipt receipt) async {
  final ui.Image image =
      await EscPosReceiptBuilder.renderToImage(receipt: receipt);
  final ByteData? bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  await File('/downloads/$out').writeAsBytes(bytes!.buffer.asUint8List());
  // ignore: avoid_print
  print('wrote /downloads/$out ${image.width}x${image.height}');
  image.dispose();
}

void main() {
  setUp(() {
    L10n.current = const AppLocalizationsAr();
  });

  testWidgets('رصيد سابق دائن 4.00', (WidgetTester tester) async {
    await tester.runAsync(() async {
      final String out = Platform.environment['RECEIPT_OUT'] ??
          'receipt-credit-after.png';
      // نفس الحالة اللي محمد شافها: رصيد سابق دائن 4.00، إجمالي 606، مدفوع 602.
      await _shoot(out, _receipt(previous: -4, paid: 602));
    });
  });
}
