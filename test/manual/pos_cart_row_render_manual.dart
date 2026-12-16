// Manual harness — NOT named *_test.dart, so CI never runs it.
//
// **البيانات مصنوعة** — مفيش أرقام من القاعدة. الغرض: صف السلة في نقطة البيع
// بعد شيل مربّع السعر والكمية، واسم صنف طويل عشان يبان بياخد المساحة كلها.
// الأسماء مكتوب فيها «تجريبي» عشان ما تتلخبطش بصنف حقيقي.
//
//   SHOT_TAG=before flutter test --no-pub --update-goldens \
//     test/manual/pos_cart_row_render_manual.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_cart_line_tile.dart';

final String _tag = Platform.environment['SHOT_TAG'] ?? 'after';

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
  final File icons = File(
    '/home/sandbox/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      icons.readAsBytes().then((b) => ByteData.sublistView(b)),
    );
    await materialIcons.load();
  }
}

PosCartLine _line(String name, double qty, double price, String unit) =>
    PosCartLine(
      productId: 'p-$name',
      productName: name,
      unitId: 'u-1',
      unitName: unit,
      conversionFactor: 1,
      quantity: qty,
      unitPrice: price,
      availableStock: 100,
    );

final List<PosCartLine> _lines = <PosCartLine>[
  _line('صنف تجريبي طويل الاسم عشان نشوف القص', 1, 32, 'كجم'),
  _line('صنف تجريبي ب', 2, 12.5, 'علبة'),
  _line('صنف تجريبي ج', 3, 7.25, 'قطعة'),
];

Widget _cart({required int count, required double width}) => ProviderScope(
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        locale: const Locale('ar'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            backgroundColor: Colors.white,
            body: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                width: width,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    for (int i = 0; i < count; i++)
                      PosCartLineTile(
                        key: ValueKey<String>('line-$i'),
                        line: _lines[i],
                        onSetQuantity: (double _) => true,
                        onSetPrice: (double _) => true,
                        onRemove: () {},
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );

void main() {
  setUpAll(_loadFonts);

  for (final double width in <double>[360, 1024]) {
    for (final int count in <int>[1, 3]) {
      testWidgets('pos cart row — ${width.toInt()} x $count',
          (WidgetTester tester) async {
        tester.view.physicalSize = Size(width, 60.0 + count * 48);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        await tester.pumpWidget(_cart(count: count, width: width));
        await tester.pumpAndSettle();
        while (tester.takeException() != null) {}

        await expectLater(
          find.byType(MaterialApp),
          matchesGoldenFile(
              'goldens/pos_cart_${width.toInt()}_${count}_${_tag}.png'),
        );
      });
    }
  }
}
