// test/features/pos/pos_line_paste_test.dart
//
// اللصق في خانات الكمية والسعر داخل سطر السلة، على الويدجت الحقيقي.
// المدخل النضيف بيفضل زي ما هو، والأرقام العربية بتتحوّل، والفاصل الغامض بيفضل
// ظاهر مع رسالة — مش بيتحوّل لرقم تاني في صمت.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_cart_line_tile.dart';

const PosCartLine _line = PosCartLine(
  productId: 'p1',
  productName: 'أرز',
  unitId: 'u1',
  unitName: 'شيكارة',
  conversionFactor: 1,
  quantity: 1,
  unitPrice: 850,
);

Future<void> _pump(WidgetTester tester) async {
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: AppTheme.light(),
        locale: const Locale('ar'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: PosCartLineTile(
              line: _line,
              onSetQuantity: (double _) => true,
              onSetPrice: (double _) => true,
              onRemove: () {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

String _text(WidgetTester tester, int index) =>
    tester.widget<TextField>(find.byType(TextField).at(index)).controller!.text;

void main() {
  testWidgets('Arabic digits pasted into the quantity become Latin digits',
      (WidgetTester tester) async {
    await _pump(tester);

    await tester.enterText(find.byType(TextField).at(0), '١٢');
    await tester.pump();

    expect(_text(tester, 0), '12');
  });

  testWidgets('a pasted amount with a comma is kept and explained',
      (WidgetTester tester) async {
    await _pump(tester);

    await tester.enterText(find.byType(TextField).at(1), '1,250.00');
    await tester.pump();

    expect(_text(tester, 1), '1,250.00',
        reason: 'الرقم بيفضل زي ما اتلزق لحد ما المستخدم يصلّحه');
    expect(find.textContaining('فاصلة'), findsOneWidget,
        reason: 'لازم رسالة تقول للمستخدم إيه المشكلة');
  });

  testWidgets('typing a normal number shows no message', (WidgetTester tester) async {
    await _pump(tester);

    await tester.enterText(find.byType(TextField).at(1), '850.5');
    await tester.pump();

    expect(_text(tester, 1), '850.5');
    expect(find.textContaining('فاصلة'), findsNothing);
  });
}
