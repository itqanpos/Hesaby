import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _load(String family, List<String> files) async {
  final FontLoader loader = FontLoader(family);
  for (final String f in files) {
    final Uint8List bytes = File(f).readAsBytesSync();
    loader.addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

void main() {
  test('قياس عرض إجمالي السطر بخط Cairo', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _load('Cairo', <String>[
      'assets/fonts/Cairo-Regular.ttf',
      'assets/fonts/Cairo-Bold.ttf',
    ]);
    final TextStyle style = const TextStyle(
      fontFamily: 'Cairo',
      fontSize: 14,
      fontWeight: FontWeight.w800,
      color: Colors.black,
    );
    for (final String t in <String>[
      '99,999.00 ج.م',
      '9,999.00 ج.م',
      '330.00 ج.م',
      '123,456.00 ج.م',
    ]) {
      final TextPainter p = TextPainter(
        text: TextSpan(text: t, style: style),
        textDirection: TextDirection.rtl,
      )..layout();
      // ignore: avoid_print
      print('$t => ${p.width.toStringAsFixed(1)}');
    }
  });
}
