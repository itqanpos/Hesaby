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
  // حدود سعر مسجّلة: من 19 ديسمبر الصنف اللي ملوش حدود سعره مقفول في نقطة
  // البيع، والتستات دي بتختبر الكتابة في الخانة.
  minSellingPrice: 800,
  maxSellingPrice: 900,
);

/// Records what the tile tries to commit, so a blocked value can be proved to
/// have never reached the cart.
class _Calls {
  final List<double> quantities = <double>[];
  final List<double> prices = <double>[];
}

Future<_Calls> _pump(WidgetTester tester) async {
  final _Calls calls = _Calls();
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
              onSetQuantity: (double value) {
                calls.quantities.add(value);
                return true;
              },
              onSetPrice: (double value) {
                calls.prices.add(value);
                return true;
              },
              onRemove: () {},
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return calls;
}

Future<void> _submit(WidgetTester tester, int index) async {
  await tester.tap(find.byType(TextField).at(index));
  await tester.pump();
  await tester.testTextInput.receiveAction(TextInputAction.done);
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

  testWidgets('typing a normal number shows no message',
      (WidgetTester tester) async {
    await _pump(tester);

    await tester.enterText(find.byType(TextField).at(1), '850.5');
    await tester.pump();

    expect(_text(tester, 1), '850.5');
    expect(find.textContaining('فاصلة'), findsNothing);
  });

  group('submit boundary: an unreadable value never reaches the cart', () {
    testWidgets('an ambiguous price is refused, not committed', (WidgetTester tester) async {
      final _Calls calls = await _pump(tester);

      await tester.enterText(find.byType(TextField).at(1), '1,250.00');
      await _submit(tester, 1);

      expect(calls.prices, isEmpty,
          reason: 'الرقم الغامض مينفعش يوصل للسلة');
      expect(_text(tester, 1), '1,250.00',
          reason: 'النص بيفضل ظاهر عشان المستخدم يصلّحه');
      expect(find.textContaining('فاصلة'), findsWidgets);
    });

    testWidgets('a space-grouped price is refused and never becomes 100x',
        (WidgetTester tester) async {
      final _Calls calls = await _pump(tester);

      await tester.enterText(find.byType(TextField).at(1), '1 250,50');
      await _submit(tester, 1);

      expect(calls.prices, isEmpty);
      expect(_text(tester, 1), '1 250,50');
    });

    testWidgets('Arabic digits in the price are committed as the right number',
        (WidgetTester tester) async {
      final _Calls calls = await _pump(tester);

      await tester.enterText(find.byType(TextField).at(1), '١٢٥٠');
      await _submit(tester, 1);

      expect(calls.prices, <double>[1250]);
    });

    testWidgets('a zero quantity is refused and the text stays', (WidgetTester tester) async {
      final _Calls calls = await _pump(tester);

      await tester.enterText(find.byType(TextField).at(0), '0');
      await _submit(tester, 0);

      expect(calls.quantities, isEmpty);
      expect(_text(tester, 0), '0');
    });

    testWidgets('an empty price restores the line value and commits nothing',
        (WidgetTester tester) async {
      final _Calls calls = await _pump(tester);

      await tester.enterText(find.byType(TextField).at(1), '');
      await _submit(tester, 1);

      expect(calls.prices, isEmpty);
      expect(_text(tester, 1), '850',
          reason: 'الفاضي مش قيمة: بيرجّع سعر السطر زي ما هو');
    });

    testWidgets('a clean typed price is committed once', (WidgetTester tester) async {
      final _Calls calls = await _pump(tester);

      await tester.enterText(find.byType(TextField).at(1), '900.25');
      await _submit(tester, 1);

      expect(calls.prices, <double>[900.25]);
      expect(find.textContaining('فاصلة'), findsNothing);
    });
  });
}
