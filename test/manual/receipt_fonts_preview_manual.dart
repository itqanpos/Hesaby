// رندر إيصال المرتجع بنفس باني ESC/POS الحقيقي — قبل/بعد تغيير مصدر الخط.
//
// اللي بيتغيّر: `_ensureFonts` كان بينزّل Cairo من Google Fonts وقت الطباعة،
// ودلوقتي بيقرا Cairo من أصول التطبيق. الإيصال نفسه بيتولّد من نفس الكود.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/sales/data/services/esc_pos_return_receipt_builder.dart';
import 'package:hesabi/features/sales/domain/entities/return_receipt.dart';

ReturnReceipt _receipt() => ReturnReceipt(
      returnId: 'r1',
      returnNumber: 'RET-1042',
      dateTime: DateTime(2026, 12, 26, 11, 45),
      companyName: 'شركة النور للتجارة',
      branchName: 'الفرع الرئيسي',
      total: 430.50,
      netAmount: 374.35,
      taxAmount: 56.15,
      cashRefundAmount: 430.50,
      creditAmount: 0,
      refundMethodLabel: 'نقدي',
      customerName: 'أحمد محمود السيد',
      cashierName: 'منى فتحي',
      footer: 'شكرًا لتعاملكم معنا',
      lines: const <ReturnReceiptLine>[
        ReturnReceiptLine(
          productName: 'زيت عافية ١ لتر',
          unitName: 'زجاجة',
          quantity: 2,
          unitPrice: 95.25,
          lineTotal: 190.50,
        ),
        ReturnReceiptLine(
          productName: 'أرز مصري فاخر ٥ كجم',
          unitName: 'كيس',
          quantity: 1,
          unitPrice: 240.00,
          lineTotal: 240.00,
        ),
      ],
    );

void main() {
  testWidgets('render return receipt', (WidgetTester tester) async {
    final String out = Platform.environment['RECEIPT_OUT'] ?? 'receipt-after.png';
    await tester.runAsync(() async {
      try {
        final ui.Image image = await EscPosReturnReceiptBuilder.renderToImage(
          receipt: _receipt(),
          paperWidthDots: 576,
        );
        final ByteData? bytes =
            await image.toByteData(format: ui.ImageByteFormat.png);
        await File('/downloads/$out').writeAsBytes(bytes!.buffer.asUint8List());
        // ignore: avoid_print
        print('OK wrote /downloads/$out ${image.width}x${image.height}');
        image.dispose();
      } on Object catch (error) {
        // ignore: avoid_print
        print('FAILED: $error');
        rethrow;
      }
    });
  });
}
