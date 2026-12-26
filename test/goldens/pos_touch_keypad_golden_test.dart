// لوحة اللمس على الجنب على 1366×768، تلات حالات:
//  ١) ساكنة: اللوحة والكاشير مش بيكتب.
//  ٢) خانة الكمية عليها التركيز (وقت الكتابة الفعلي).
//  ٣) نفس الشاشة وكيبورد ويندوز طالع — لمحاكاة اللي بيحصل للّيَاوت.
// الودجتين الحقيقيين: PosCartList وPosTotalsBar بالعرض 392، واللوحة 300.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/state/pos_cart_notifier.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_cart_list.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_totals_bar.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_touch_keypad.dart';

import 'golden_harness.dart';

class _FakeCart extends PosCartNotifier {
  _FakeCart(this._cart);
  final PosCart _cart;
  @override
  PosCart build() => _cart;
}

PosCartLine _line(String name, String unit, double qty, double price) =>
    PosCartLine(
      productId: name,
      productName: name,
      unitId: unit,
      unitName: unit,
      conversionFactor: 1,
      quantity: qty,
      unitPrice: price,
    );

const PosCart _cart = PosCart(
  lines: <PosCartLine>[
    PosCartLine(
      productId: 'p1',
      productName: 'أرز مصري',
      unitId: 'u1',
      unitName: 'كيس',
      conversionFactor: 1,
      quantity: 2,
      unitPrice: 45,
    ),
    PosCartLine(
      productId: 'p2',
      productName: 'سكر ناعم ١ كجم',
      unitId: 'u1',
      unitName: 'كجم',
      conversionFactor: 1,
      quantity: 3,
      unitPrice: 38.5,
    ),
    PosCartLine(
      productId: 'p3',
      productName: 'شاي العروسة',
      unitId: 'u1',
      unitName: 'كيس',
      conversionFactor: 1,
      quantity: 1,
      unitPrice: 42,
    ),
    PosCartLine(
      productId: 'p4',
      productName: 'زيت عافية ١ لتر',
      unitId: 'u1',
      unitName: 'لتر',
      conversionFactor: 1,
      quantity: 2,
      unitPrice: 92,
    ),
  ],
);

Widget _screen({bool osKeyboard = false}) {
  final Widget layout = Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: <Widget>[
      Expanded(
        child: Container(
          color: const Color(0xFFF4F6FB),
          alignment: Alignment.center,
          child: const Text('كتالوج الأصناف',
              style: TextStyle(fontSize: 15, color: Color(0xFF8A93A6))),
        ),
      ),
      const SizedBox(width: 8),
      const SizedBox(
        width: 392,
        child: Column(
          children: <Widget>[
            Expanded(child: PosCartList()),
            PosTotalsBar(),
          ],
        ),
      ),
      const SizedBox(width: 8),
      const SizedBox(width: 300, child: PosTouchKeypad()),
    ],
  );

  if (!osKeyboard) {
    return Scaffold(body: layout);
  }


  // محاكاة كيبورد ويندوز: ٢٥٠ بكسل فوق المحتوى في آخر الشاشة.
  return Scaffold(
    body: Stack(
      children: <Widget>[
        layout,
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 250,
          child: Container(
            color: const Color(0xFFE7EAF2),
            alignment: Alignment.center,
            child: const Text('كيبورد ويندوز (محاكاة)',
                style: TextStyle(fontSize: 16, color: Color(0xFF5A6478))),
          ),
        ),
      ],
    ),
  );
}

Future<void> _pump(WidgetTester tester, {bool osKeyboard = false}) =>
    pumpGolden(
      tester,
      _screen(osKeyboard: osKeyboard),
      overrides: <Override>[
        posCartProvider.overrideWith(() => _FakeCart(_cart)),
      ],
      size: const Size(1366, 768),
    );

void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('ساكنة', (WidgetTester tester) async {
    await _pump(tester);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/pos_touch_keypad_1366.png'));
  });

  testWidgets('وقت الكتابة: خانة الكمية عليها التركيز', (WidgetTester tester) async {
    await _pump(tester);
    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/pos_touch_keypad_typing_1366.png'));
  });

  testWidgets('وكيبورد النظام طالع (من غير padding)', (WidgetTester tester) async {
    await _pump(tester, osKeyboard: true);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/pos_touch_keypad_osk_1366.png'));
  });
}
