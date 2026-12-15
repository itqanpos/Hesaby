// Manual render harness — NOT named *_test.dart, so CI never runs it.
//   flutter test --update-goldens test/manual/custody_delivery_desktop_manual.dart
// بيرندر «تسليم عهدة» على الديسكتوب (1400×900) بعد ما بقى جدول:
//   رأس أعمدة (الصنف · الوحدة · المتاح · كمية التسليم) + فلتر + ملخص جانبي.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/custody/domain/entities/custody_dashboard.dart';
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
  testWidgets('render custody delivery desktop table', (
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
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          warehouseStockProvider('w1').overrideWith(
            (Ref ref) async => const <WarehouseStockItem>[
              WarehouseStockItem(
                productId: 'p1',
                productName: 'زيت ذرة 1 لتر',
                unitName: 'زجاجة',
                quantityOnHand: 18,
              ),
              WarehouseStockItem(
                productId: 'p2',
                productName: 'بسكوت شاي',
                unitName: 'قطعة',
                quantityOnHand: 7,
              ),
              WarehouseStockItem(
                productId: 'p3',
                productName: 'عصير برتقال 1 لتر',
                unitName: 'زجاجة',
                quantityOnHand: 18,
              ),
              WarehouseStockItem(
                productId: 'p4',
                productName: 'شاي ناعم 250 جم',
                unitName: 'علبة',
                quantityOnHand: 19,
              ),
              WarehouseStockItem(
                productId: 'p5',
                productName: 'توست أبيض',
                unitName: 'كيس',
                quantityOnHand: 36,
              ),
            ],
          ),
          custodyRepsProvider.overrideWith(() => _FakeReps()),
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

    // كميات مكتوبة: سطرين في التسليم عشان الملخص والفلتر يبانوا.
    final Finder fields = find.byType(QuantityField);
    await tester.enterText(fields.at(1), '2');
    await tester.pumpAndSettle();
    await tester.enterText(fields.at(3), '3');
    await tester.pumpAndSettle();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/delivery-table-desktop-1400x900.png'),
    );
  });
}

class _FakeReps extends CustodyRepsNotifier {
  @override
  Future<List<CustodyRepSummary>> build() async =>
      const <CustodyRepSummary>[];
}
