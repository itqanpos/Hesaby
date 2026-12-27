// معاينة سطور فاتورة فيها كرتونة مشكّلة — محتوياتها تحت اسم الصنف.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/shared/widgets/invoice_items_table.dart';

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
      icons.readAsBytes().then((Uint8List b) => ByteData.sublistView(b)),
    );
    await materialIcons.load();
  }
}

void main() {
  setUpAll(_loadFonts);

  testWidgets('carton items preview', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 420);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: Colors.white,
          body: Padding(
            padding: const EdgeInsets.all(12),
            child: InvoiceItemsTable(rows: const <InvoiceItemRow>[
              InvoiceItemRow(
                name: 'أرز مصري',
                quantityLabel: '2 كيس',
                unitPrice: 30,
                lineTotal: 60,
              ),
              InvoiceItemRow(
                name: 'كرتونة مشكّلة',
                quantityLabel: '1 كرتونة',
                unitPrice: 150,
                lineTotal: 150,
                contentsLabel:
                    '2 سكر بلدي · 1 أرز مصري · 1 زيتون أسود · 3 شاي العروسة · 2 مكرونة',
              ),
            ]),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/carton_items_preview.png'),
    );
  });
}
