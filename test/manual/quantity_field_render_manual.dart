// Manual render harness — NOT named *_test.dart, so CI never runs it.
//   flutter test --update-goldens test/manual/quantity_field_render_manual.dart
// بيرندر «تسليم عهدة» بعد ما «+ أضف» بقى خانة كمية تتكتب بالإيد، على 390×844:
//   1) كل الخانات فاضية (0 = الصنف مش في التسليم)
//   2) كميات مكتوبة + ملخص محدّث

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/custody/domain/entities/stock_item.dart';
import 'package:hesabi/features/custody/presentation/pages/custody_delivery_page.dart';
import 'package:hesabi/features/custody/presentation/providers/custody_providers.dart';
import 'package:hesabi/shared/widgets/quantity_field.dart';

Future<void> _loadFonts() async {
  final FontLoader loader = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final ByteData data = await rootBundle.load(path);
    loader.addFont(Future<ByteData>.value(data));
  }
  await loader.load();

  final Uint8List iconBytes = File(
    '/home/sandbox/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ).readAsBytesSync();
  final FontLoader icons = FontLoader('MaterialIcons');
  icons.addFont(Future<ByteData>.value(ByteData.view(iconBytes.buffer)));
  await icons.load();
}

void main() {
  testWidgets('render custody delivery quantity field', (
    WidgetTester tester,
  ) async {
    await _loadFonts();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity_status'),
      (MethodCall call) async => null,
    );
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('dev.fluttercommunity.plus/connectivity'),
      (MethodCall call) async => 'wifi',
    );
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          warehouseStockProvider('w1').overrideWith(
            (Ref ref) async => const <WarehouseStockItem>[
              WarehouseStockItem(
                productId: 'p1',
                productName: 'أرز مصري 1 كجم',
                unitName: 'كجم',
                quantityOnHand: 12,
              ),
              WarehouseStockItem(
                productId: 'p2',
                productName: 'زيت عافية 1 لتر',
                unitName: 'لتر',
                quantityOnHand: 8,
              ),
              WarehouseStockItem(
                productId: 'p3',
                productName: 'سكر ناعم 1 كجم',
                unitName: 'كجم',
                quantityOnHand: 24,
              ),
            ],
          ),
        ],
        child: MaterialApp(
          theme: ThemeData(fontFamily: 'Cairo'),
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar', 'EG'),
          supportedLocales: const <Locale>[Locale('ar', 'EG')],
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const Directionality(
            textDirection: TextDirection.rtl,
            child: CustodyDeliveryPage(
              repId: 'rep-1',
              repName: 'أحمد مصطفي',
              sourceWarehouseId: 'w1',
              sourceWarehouseName: 'المخزن الرئيسي',
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // الحالة 1: مفيش كميات — كل الخانات فاضية وفيها 0 كتلميح.
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/delivery-quantity-empty-390x844.png'),
    );

    // الحالة 2: كميات مكتوبة بالإيد.
    final Finder fields = find.byType(QuantityField);
    await tester.enterText(fields.at(0), '6');
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(1), '2');
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(2), '12');
    await tester.pumpAndSettle();
    // نطفي التركيز عشان الخانة تبان زي ما المستخدم بيسيبها.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/delivery-quantity-filled-390x844.png'),
    );

    // الحالة 3: كتابة أكتر من المتاح (20 والمتاح 12) ثم الخروج من الخانة:
    // الخانة نفسها لازم تقرا 12، مش 20.
    await tester.enterText(fields.at(0), '20');
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/delivery-quantity-clamped-390x844.png'),
    );
  });
}
