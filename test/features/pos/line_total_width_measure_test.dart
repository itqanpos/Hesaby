import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/test_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  test('قياس عرض إجمالي السطر', () {
    // نفس الخط اللي المستخدم بيشوفه: من غيره القياس بيبقى بخط التست
    // الصناعي (كل حرف مربع بعرض الـfontSize) والأرقام تطلع أكبر من الحقيقة.
    final TextStyle style = ThemeData().textTheme.titleSmall!.copyWith(
          fontFamily: 'Cairo',
          fontWeight: FontWeight.w800,
        );
    for (final String text in <String>[
      'ج.م 330.00',
      'ج.م 1,234.50',
      '330.00',
      '1,234.50',
    ]) {
      final TextPainter painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: TextDirection.rtl,
        textScaler: TextScaler.noScaling,
      )..layout();
      // ignore: avoid_print
      print('$text -> ${painter.width.toStringAsFixed(1)} @ ${style.fontSize}');
    }
  });
}
