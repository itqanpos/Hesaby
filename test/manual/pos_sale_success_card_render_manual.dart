// Manual harness — NOT named *_test.dart, so CI never runs it.
//
// بيرسم كارت النجاح بعد البيع (`PosSaleSuccessCard`) على ٣٩٠×٨٤٤: صورة
// الإيصال جوه الكارت، رقم الفاتورة، الإجمالي، وزرارين مشاركة/حفظ.
//
// **الأرقام من فاتورة QA حقيقية** (نفس أصناف الاختبار): ٢ كيس أرز ٦٥.٠٠،
// ٢ زيت ٦٠.٠٠، ١ شاي ٤٠.٠٠ → إجمالي ٢٩٠.٠٠، خصم ١٠.٠٠، صافي ٢٨٠.٠٠.
//
//   flutter test --no-pub --update-goldens \
//     test/manual/pos_sale_success_card_render_manual.dart
//
// الصورة بتطلع في test/manual/goldens/pos_sale_success_card_390.png

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/pos/domain/entities/receipt.dart';
import 'package:hesabi/features/pos/presentation/dialogs/pos_sale_success_card.dart';

Future<void> _loadFonts() async {
  GoogleFonts.config.allowRuntimeFetching = false;
  final FontLoader cairo = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final File file = File(path);
    if (!file.existsSync()) continue;
    cairo.addFont(
      file.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
  }
  await cairo.load();

  final String root = Platform.environment['FLUTTER_ROOT'] ?? '/tmp/flutter';
  final File icons =
      File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      icons.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
    await materialIcons.load();
  }
}

final Receipt _receipt = Receipt(
  saleId: 'sale-qa-1',
  invoiceNumber: 'INV-2026-0516',
  dateTime: DateTime(2026, 12, 22, 19, 7),
  companyName: 'QA TEST 922',
  branchName: 'الفرع الرئيسي',
  cashierName: 'QA Rep',
  lines: const <ReceiptLine>[
    ReceiptLine(productName: 'أرز مصري 5 كجم', unitName: 'كيس', quantity: 2, unitPrice: 65, lineTotal: 130),
    ReceiptLine(productName: 'زيت عافية 1 لتر', unitName: 'زجاجة', quantity: 2, unitPrice: 60, lineTotal: 120),
    ReceiptLine(productName: 'شاي العروسة 250 جم', unitName: 'علبة', quantity: 1, unitPrice: 40, lineTotal: 40),
  ],
  subtotal: 290,
  discount: 10,
  taxAmount: 0,
  total: 280,
  paidAmount: 280,
  customerName: 'عميل نقدي',
  showCurrencySymbol: true,
);

void main() {
  setUpAll(_loadFonts);

  testWidgets('كارت النجاح بعد البيع — ٣٩٠×٨٤٤', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          debugShowCheckedModeBanner: false,
          home: Scaffold(
            backgroundColor: const Color(0xFFF4F6F8),
            body: Center(child: PosSaleSuccessCard(receipt: _receipt)),
          ),
        ),
      ),
    );

    // مفيش pumpAndSettle: صورة الإيصال بتترسم بشكل غير متزامن، وأثناء
    // التحميل فيه مؤشر لفّ مابيخلصش — فـpumpAndSettle بيقف لحد الـtimeout.
    // بنعمل عدد محدد من الـpumps بمدة معروفة، وده كفاية إن الصورة تترسم.
    for (int i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    while (tester.takeException() != null) {}

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pos_sale_success_card_390.png'),
    );
  });
}
