// Manual harness — NOT named *_test.dart, so CI never runs it.
//
// تكبير ٤× لزرار الفلتر المشترك: (١) وفيه بادج «3» و(٢) من غير بادج،
// عشان يبان مكان البادج بالنسبة لحدود الزرار والأيقونة.
//
// **مفيش أرقام فلوس هنا** — ده زرار فلتر.
//
//   flutter test --no-pub --update-goldens \
//     test/manual/filter_button_render_manual.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:hesabi/app/theme/app_colors.dart';
import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/shared/widgets/app_search_field.dart';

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

  testWidgets('filter button zoom', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(440, 220);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            backgroundColor: AppColors.page,
            body: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: <Widget>[
                  SizedBox(
                    width: 190,
                    height: 190,
                    child: Center(
                      child: Transform.scale(
                        scale: 4,
                        child: AppFilterButton(count: 3, onPressed: () {}),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 190,
                    height: 190,
                    child: Center(
                      child: Transform.scale(
                        scale: 4,
                        child: AppFilterButton(count: 0, onPressed: () {}),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    while (tester.takeException() != null) {}

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/filter_button_zoom.png'),
    );
  });
}
