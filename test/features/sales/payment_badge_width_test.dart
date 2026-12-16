import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/shared/desktop/desktop_kit.dart';

Widget _cell(String label, double width) => Directionality(
      textDirection: TextDirection.rtl,
      child: MaterialApp(
        theme: ThemeData(fontFamily: 'Cairo'),
        home: Scaffold(
          body: Row(
            children: <Widget>[
              DeskCell(
                DeskBadge(
                  label: label,
                  foreground: const Color(0xFF1B5E20),
                  background: const Color(0xFFE8F5E9),
                ),
                width: width,
              ),
            ],
          ),
        ),
      ),
    );

Future<void> _loadCairo() async {
  final FontLoader loader = FontLoader('Cairo');
  for (final String file in <String>[
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    final Uint8List bytes = File(file).readAsBytesSync();
    loader.addFont(Future<ByteData>.value(ByteData.view(bytes.buffer)));
  }
  await loader.load();
}

void main() {
  setUpAll(_loadCairo);

  const List<String> labels = <String>['غير مدفوعة', 'مدفوعة', 'جزئية'];

  for (final String label in labels) {
    testWidgets('شارة «$label» بتظهر كاملة في خانة 100', (WidgetTester tester) async {
      await tester.pumpWidget(_cell(label, 100));
      await tester.pump();
      final RenderParagraph text =
          tester.renderObject<RenderParagraph>(find.text(label));
      expect(text.didExceedMaxLines, isFalse);
    });
  }

  testWidgets('خانة 84 القديمة كانت بتقطع «غير مدفوعة»', (WidgetTester tester) async {
    await tester.pumpWidget(_cell('غير مدفوعة', 84));
    await tester.pump();
    final RenderParagraph text =
        tester.renderObject<RenderParagraph>(find.text('غير مدفوعة'));
    expect(text.didExceedMaxLines, isTrue);
  });
}
