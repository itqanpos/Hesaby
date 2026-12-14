// Manual render harness — NOT named *_test.dart, so CI never runs it.
//   flutter test --update-goldens test/manual/new_stock_request_manual.dart
// بيرندر شاشة «طلب توريد جديد» بحالتين على 390×844.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/custody/domain/entities/custody_dashboard.dart';
import 'package:hesabi/features/custody/domain/entities/stock_item.dart';
import 'package:hesabi/features/custody/presentation/pages/new_stock_request_page.dart';

class _FakeSource implements StockRequestSource {
  @override
  Future<List<CustodyRepSummary>> reps(String companyId) async =>
      const <CustodyRepSummary>[
        CustodyRepSummary(
          salesRepId: 'rep-1',
          userId: 'u-1',
          fullName: 'أحمد مصطفى',
          repType: 'rep',
          warehouseId: 'w-1',
          isProvisioned: true,
          cashBalance: 0,
          totalStockQty: 0,
          distinctProducts: 0,
        ),
        CustodyRepSummary(
          salesRepId: 'rep-2',
          userId: 'u-2',
          fullName: 'خالد عبد الله',
          repType: 'rep',
          warehouseId: 'w-2',
          isProvisioned: true,
          cashBalance: 0,
          totalStockQty: 0,
          distinctProducts: 0,
        ),
      ];

  @override
  Future<List<WarehouseStockItem>> stock(String companyId, String warehouseId) async =>
      const <WarehouseStockItem>[
        WarehouseStockItem(
          productId: 'p-1',
          productName: 'أرز مصري 1 كيلو',
          sku: 'RZ-1',
          unitName: 'كيلو',
          quantityOnHand: 16,
        ),
        WarehouseStockItem(
          productId: 'p-2',
          productName: 'سكر ناعم 1 كيلو',
          sku: 'SK-1',
          unitName: 'كيلو',
          quantityOnHand: 8,
        ),
        WarehouseStockItem(
          productId: 'p-3',
          productName: 'زيت عافية 1 لتر',
          sku: 'ZT-1',
          unitName: 'لتر',
          quantityOnHand: 12,
        ),
      ];

  @override
  Future<String> submit({
    required String companyId,
    required String salesRepId,
    required List<Map<String, dynamic>> items,
  }) async =>
      'req-1';
}

Future<void> _loadCairo() async {
  final FontLoader loader = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final ByteData data = await rootBundle.load(path);
    loader.addFont(Future<ByteData>.value(data));
  }
  await loader.load();

  // أيقونات Material مش موجودة في بيئة الاختبار، فبتطلع مربعات فاضية.
  final Uint8List iconBytes = File(
    '/home/sandbox/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  ).readAsBytesSync();
  final FontLoader icons = FontLoader('MaterialIcons');
  icons.addFont(Future<ByteData>.value(ByteData.view(iconBytes.buffer)));
  await icons.load();
}

void main() {
  testWidgets('render new stock request page', (WidgetTester tester) async {
    await _loadCairo();
    // AppShell بيقرا حالة الاتصال؛ القناة دي مش موجودة في بيئة الاختبار.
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
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: NewStockRequestPage(
              companyId: 'c-1',
              source: _FakeSource(),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // الحالة 1: قبل اختيار المندوب.
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/stock-request-empty-390x844.png'),
    );

    // الحالة 2: بعد اختيار مندوب + كميات.
    await tester.tap(find.text('اختار مندوب'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أحمد مصطفى').last);
    await tester.pumpAndSettle();
    final Finder plus = find.byIcon(Icons.add_circle_outline);
    await tester.tap(plus.at(0));
    await tester.pumpAndSettle();
    await tester.tap(plus.at(0));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/stock-request-filled-390x844.png'),
    );
  });
}
