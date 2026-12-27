import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/data/services/esc_pos_receipt_builder.dart';
import 'package:hesabi/features/pos/domain/entities/receipt.dart';

/// سطر محتويات الكرتونة على الطابعة الحرارية.
///
/// الطباعة الحرارية بترسم الإيصال صورة على عرض الورقة بالظبط، مش PDF،
/// فلو السطر مش موجود في الرسم ده مش بيطلع على الورق حتى لو شاشة الفاتورة
/// والـPDF بيعرضوه. الاختبار بيقيس الصورة نفسها: السطر بيزوّد ارتفاعها،
/// وبيزوّده على 58mm و80mm الاتنين، ولفّه بيطوّل السطر مش بيقصّه.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Receipt receiptWith({String? contents}) => Receipt(
        saleId: 's1',
        invoiceNumber: 'INV-1',
        dateTime: DateTime(2026, 12, 27, 10, 30),
        companyName: 'شركة محمد',
        branchName: 'الفرع الرئيسي',
        lines: <ReceiptLine>[
          ReceiptLine(
            productName: 'كرتونة مشكل',
            unitName: 'كرتونة',
            quantity: 1,
            unitPrice: 300,
            lineTotal: 300,
            contentsLabel: contents,
          ),
        ],
        subtotal: 300,
        discount: 0,
        taxAmount: 0,
        total: 300,
        paidAmount: 300,
        payments: const <ReceiptPayment>[
          ReceiptPayment(method: 'cash', amount: 300),
        ],
        showCurrencySymbol: false,
        showQrOnPrint: false,
      );

  Future<int> imageHeight(Receipt receipt, int width) async {
    final ui.Image image = await EscPosReceiptBuilder.renderToImage(
      receipt: receipt,
      paperWidthDots: width,
      fontScale: 1.3,
    );
    final int height = image.height;
    image.dispose();
    return height;
  }

  for (final int width in <int>[
    EscPosReceiptBuilder.widthMm58,
    EscPosReceiptBuilder.widthMm80,
  ]) {
    test('سطر المكونات بيطوّل الإيصال الحراري على $width نقطة', () async {
      final int withoutContents = await imageHeight(receiptWith(), width);
      final int withContents = await imageHeight(
        receiptWith(contents: '1 أرز مصري · 1 سكر بلدي'),
        width,
      );

      expect(withContents, greaterThan(withoutContents),
          reason: 'السطر مش بيترسم على الورق');
    });

    test('المكونات الكتير بتلفّ مش بتتقصّ على $width نقطة', () async {
      const String few = '1 أرز مصري';
      const String many =
          '1 أرز مصري · 1 سمجى · 1 بسكوت · 1 بلاستيك تغليف · '
          '1 بهارات مشكلة · 1 بض أحمر';

      final int shortRow = await imageHeight(receiptWith(contents: few), width);
      final int longRow = await imageHeight(receiptWith(contents: many), width);

      // لو النص اتقصّ الارتفاع كان فضل زي ما هو؛ الزيادة دي معناها إن
      // السطر كبر على قد السطور اللي لفّها.
      expect(longRow, greaterThan(shortRow),
          reason: 'النص الطويل بيتقصّ بدل ما يلفّ');
    });
  }

  test('الإيصال الحراري بيتبني كبايتات ESC/POS', () async {
    final List<int> bytes = await EscPosReceiptBuilder.build(
      receipt: receiptWith(contents: '1 أرز مصري · 1 سكر بلدي'),
      paperWidthDots: EscPosReceiptBuilder.widthMm80,
      fontScale: 1.3,
    );
    expect(bytes, isNotEmpty);
    // أمر الطباعة كصورة: GS v 0
    expect(bytes.contains(0x1D), isTrue);
  });
}
