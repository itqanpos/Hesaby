// test/architecture/web_font_first_paint_test.dart
//
// حارس ضد رجوع عيب «المربعات الفاضية» في أول تحميل (طارق، ٢٥ ديسمبر، build
// 1575): الخط العربي كان بيوصل بعد أول فريم، فالعربي بيقع على Roboto اللي
// مالهاش جليفات عربية وتطلع مربعات، و«تحديث» بيصلّحها لأن الخط بيبقى في الكاش.
//
// الحارس بيفشل البناء لو:
//   ١) `web/index.html` مابقاش بيعمل preload للخطين.
//   ٢) `AppInitializer` مابقاش بينتظر `FontLoader('Cairo')` قبل `runApp`.
//   ٣) `main` مابقاش بيسمع نبضة الخط المتأخر، فالنص يفضل مربعات لحد refresh.
//
// مش بيتأكد من الشكل — بيتأكد من الحاجات التلاتة اللي بتمنع العيب.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String path) => File(path).readAsStringSync();

void main() {
  group('الخط العربي جاهز قبل أول فريم', () {
    test('web/index.html بيعمل preload لـCairo-Regular وCairo-Bold', () {
      final String html = _read('web/index.html');
      final List<String> lines = const LineSplitter().convert(html);

      for (final String font in <String>[
        'Cairo-Regular.ttf',
        'Cairo-Bold.ttf',
      ]) {
        final List<String> links = lines
            .where(
              (String line) => line.contains('<link') && line.contains(font),
            )
            .toList();
        expect(
          links,
          isNotEmpty,
          reason: 'مفيش <link> للخط $font في web/index.html',
        );
        expect(
          links.any(
            (String line) =>
                line.contains('rel="preload"') && line.contains('as="font"'),
          ),
          isTrue,
          reason: 'الخط $font مش معمول له preload — الطلب هيتأخر لأول فريم',
        );
      }
    });

    test('AppInitializer بينتظر FontLoader قبل ما التطبيق يبدأ', () {
      final String source = _read('lib/app/bootstrap/app_initializer.dart');

      expect(source, contains("FontLoader('Cairo')"));
      expect(source, contains('assets/fonts/Cairo-Regular.ttf'));
      expect(source, contains('assets/fonts/Cairo-Bold.ttf'));
      expect(
        source,
        contains('await loading.timeout'),
        reason: 'انتظار الخط اتشال — أول فريم هيرسم بخط مالوش جليفات عربية',
      );
    });

    test('main بيعيد البناء لو الخط وصل بعد الإقلاع', () {
      final String source = _read('lib/main.dart');

      expect(source, contains('AppInitializer.appFontEpoch'));
      expect(source, contains('ValueListenableBuilder<int>'));
    });
  });
}
