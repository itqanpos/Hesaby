// Manual render harness — NOT named *_test.dart, so CI never runs it.
//   flutter test --update-goldens test/manual/product_units_section_render_manual.dart
//
// بيرندر قسم «وحدات الصنف» الحقيقي (ProductUnitsSection من lib/) جوه سكافولد
// بشكل شاشة إضافة المنتج على ٣٩٠. البيانات مصطنعة — الغرض شكل القسم مش رقم.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/products/domain/entities/unit.dart';
import 'package:hesabi/features/products/presentation/widgets/product_units_section.dart';
import 'package:hesabi/l10n/app_localizations.dart';

final DateTime _now = DateTime(2026, 12, 17);

Unit _unit(String id, String name) => Unit(
      id: id,
      companyId: 'company-1',
      name: name,
      symbol: name,
      isActive: true,
      createdAt: _now,
      updatedAt: _now,
    );

Future<void> _loadFonts() async {
  final FontLoader cairo = FontLoader('Cairo');
  for (final String name in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final ByteData data = await rootBundle.load(name);
    cairo.addFont(Future<ByteData>.value(data));
  }
  await cairo.load();

  final String home = Platform.environment['HOME'] ?? '/home/sandbox';
  final File icons = File(
    '$home/flutter-sdk/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (icons.existsSync()) {
    final FontLoader materialIcons = FontLoader('MaterialIcons');
    materialIcons.addFont(
      Future<ByteData>.value(ByteData.view(icons.readAsBytesSync().buffer)),
    );
    await materialIcons.load();
  }
}

void main() {
  testWidgets('units section — 390', (WidgetTester tester) async {
    await _loadFonts();
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);

    final ThemeData base = AppTheme.light();
    final ThemeData theme = base.copyWith(
      textTheme: base.textTheme.apply(fontFamily: 'Cairo'),
      primaryTextTheme: base.primaryTextTheme.apply(fontFamily: 'Cairo'),
    );

    final List<PendingProductUnit> units = <PendingProductUnit>[
      const PendingProductUnit(
        unitId: 'u-carton',
        unitName: 'كرتونة',
        conversionFactor: 12,
      ),
      const PendingProductUnit(
        unitId: 'u-sack',
        unitName: 'شوال',
        conversionFactor: 25,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const <LocalizationsDelegate<Object>>[
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            appBar: AppBar(
              leading: IconButton(
                tooltip: 'رجوع',
                icon: const Icon(Icons.arrow_back),
                onPressed: () {},
              ),
              title: const Text('إضافة منتج'),
              actions: <Widget>[
                IconButton(
                  tooltip: 'حفظ',
                  icon: const Icon(Icons.check),
                  onPressed: () {},
                ),
              ],
            ),
            body: ListView(
              padding: const EdgeInsets.all(16),
              children: <Widget>[
                ProductUnitsSection(
                  units: units,
                  availableUnits: <Unit>[
                    _unit('u-piece', 'قطعة'),
                    _unit('u-carton', 'كرتونة'),
                    _unit('u-sack', 'شوال'),
                    _unit('u-dozen', 'دستة'),
                  ],
                  baseUnitId: 'u-piece',
                  sellingPrice: 160,
                  enabled: true,
                  onAdd: (PendingProductUnit _) {},
                  onRemove: (PendingProductUnit _) {},
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('/downloads/product-units-section-390.png'),
    );
  });
}
