// test/support/test_fonts.dart
//
// تحميل الخطوط الحقيقية في تستات الويدجت.
//
// ليه؟ `flutter test` مش بيحمّل خطوط الـassets: كل نص بيتقاس بخط `FlutterTest`
// الافتراضي اللي كل حرف فيه مربع بعرض الـfontSize بالظبط. يعني التست بيقيس
// عرض أكبر بكتير من اللي المستخدم بيشوفه، فبيقبل أو يرفض نصوص على غير حقيقتها.
// اللي بيقيس عرض أو سطور نص لازم ينادي [loadAppFonts] في `setUpAll`.
//
// الاستخدام:
//
//   void main() {
//     setUpAll(loadAppFonts);
//     ...
//   }
//
// التستات اللي بتدور على وجود نص بس (`find.text`) مش محتاجة الخط، وسيبها على
// حالها: تحميل الخط بيغيّر لفّ النص، ومش عايزين نغيّر شكل شاشات مش بنقيسها.

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// خط Cairo (Regular + Bold) وMaterialIcons — نفس اللي التطبيق بيرسم بيه.
Future<void> loadAppFonts() async {
  // لازم قبل أي `rootBundle.load`: تستات `test()` (مش `testWidgets`) مش
  // بتنشئ الـbinding لوحدها، والتحميل بيرمي «Binding has not yet been initialized».
  TestWidgetsFlutterBinding.ensureInitialized();

  final FontLoader cairo = FontLoader('Cairo');
  for (final String path in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    cairo.addFont(rootBundle.load(path));
  }
  await cairo.load();

  // خط أيقونات Material من SDK نفسه — من غيره الأيقونات بتطلع مربعات.
  final String? root = Platform.environment['FLUTTER_ROOT'];
  final File iconFont = File(
    '${root ?? ''}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
  );
  if (iconFont.existsSync()) {
    final FontLoader icons = FontLoader('MaterialIcons');
    icons.addFont(Future<ByteData>.value(
      ByteData.view(iconFont.readAsBytesSync().buffer),
    ));
    await icons.load();
  }
}
