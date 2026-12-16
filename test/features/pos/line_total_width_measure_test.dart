import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('قياس عرض إجمالي السطر', () {
    final TextStyle style = ThemeData().textTheme.titleSmall!.copyWith(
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
