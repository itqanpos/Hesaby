// Manual harness — NOT named *_test.dart, so CI never runs it.
//
// بيرسم شريط نقطة البيع السفلي (`PosBottomPanel`) على ٣٩٠×٨٤٤ بسلة فيها
// أصناف — عشان نراجع الكروت التلاتة (أصناف · كمية · خصم) والصافي ودفع
// وإلغاء بعيننا قبل ما الشكل يروح لمحمد.
//
//   flutter test --no-pub --update-goldens \
//     test/manual/pos_bottom_panel_render_manual.dart
//
// الصورة: test/manual/goldens/pos_bottom_panel_390.png

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/state/pos_cart_notifier.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_bottom_panel.dart';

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

class _FakeCart extends PosCartNotifier {
  _FakeCart(this.cart);
  final PosCart cart;
  @override
  PosCart build() => cart;
}

/// نفس أصناف الاختبار: ٢ أرز ٦٥ + ٢ زيت ٦٠ + ١ شاي ٤٠ = ٢٩٠، خصم ١٠.
const PosCart _cart = PosCart(
  lines: <PosCartLine>[
    PosCartLine(
      productId: 'p1',
      productName: 'أرز مصري 5 كجم',
      unitId: 'u1',
      unitName: 'كيس',
      conversionFactor: 1,
      quantity: 2,
      unitPrice: 65,
    ),
    PosCartLine(
      productId: 'p2',
      productName: 'زيت عافية 1 لتر',
      unitId: 'u2',
      unitName: 'زجاجة',
      conversionFactor: 1,
      quantity: 2,
      unitPrice: 60,
    ),
    PosCartLine(
      productId: 'p3',
      productName: 'شاي العروسة 250 جم',
      unitId: 'u3',
      unitName: 'علبة',
      conversionFactor: 1,
      quantity: 1,
      unitPrice: 40,
    ),
  ],
  discount: 10,
);

void main() {
  setUpAll(_loadFonts);

  for (final double scale in <double>[1.0, 1.5]) {
    testWidgets('شريط نقطة البيع — ٣٩٠×٨٤٤ (خط $scale)',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            posCartProvider.overrideWith(() => _FakeCart(_cart)),
          ],
          // لازم RTL: التطبيق عربي، والـgolden بالـLTR كان بيعكس ترتيب
          // الأزرار وميبيّنش الشكل الحقيقي.
          //
          // الـDirectionality **جوه** الـMaterialApp مش برّاه: الـMaterialApp
          // بيعمل Directionality بتاعه من اللغة، واللغة الافتراضية إنجليزي،
          // فالغلاف اللي برّه كان بيتلغي والصور تطلع LTR — يعني معكوسة عن
          // الشاشة الحقيقية. التطبيق نفسه بيحدد `ar_EG` (app.dart) فاتجاهه RTL.
          child: MaterialApp(
            theme: AppTheme.light(),
            debugShowCheckedModeBanner: false,
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: Column(
                  children: <Widget>[
                    const Spacer(),
                    const PosBottomPanel(),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      for (int i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      while (tester.takeException() != null) {}

      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile(
          'goldens/pos_bottom_panel_390_${scale == 1.0 ? 'normal' : 'x15'}.png',
        ),
      );
    });
  }
}
