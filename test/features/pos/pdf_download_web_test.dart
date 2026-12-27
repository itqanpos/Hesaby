// زرار «حفظ» في كارت ما بعد البيع على الويب: لازم ينزّل ملف فعلاً.
//
// الاختبار ده بيشتغل في متصفح حقيقي (`flutter test --platform chrome`)
// لأن مسار التنزيل بيتفرّع بـ`dart:html`، ومش بيتنفّذ على الـVM.
@TestOn('browser')
library;

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/core/printing/pdf_download_web.dart';

void main() {
  test('تنزيل الـPDF بيرجّع نجاح في المتصفح', () {
    // أقل بايتات PDF صالحة الشكل — التنزيل مش بيتحقق من المحتوى.
    final Uint8List bytes = Uint8List.fromList(<int>[
      0x25, 0x50, 0x44, 0x46, 0x2D, 0x31, 0x2E, 0x34, 0x0A, // %PDF-1.4
      0x25, 0x25, 0x45, 0x4F, 0x46, 0x0A, // %%EOF
    ]);

    final bool ok = downloadPdfBytes(bytes, 'receipt-INV-0001.pdf');

    expect(ok, isTrue);
  });
}
