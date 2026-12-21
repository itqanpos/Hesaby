// Golden لسلة نقطة البيع على 390: فاضية، و3 سطور.
//
// البيانات مزيّفة — الغرض تثبيت الشكل (الصف، الوحدة، الإجمالي) مش الأرقام.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/state/pos_cart_notifier.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_cart_list.dart';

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

Future<void> _open(
  WidgetTester tester,
  PosCart cart, {
  Brightness brightness = Brightness.light,
}) =>
    pumpGolden(
      tester,
      const Scaffold(body: PosCartList()),
      overrides: <Override>[
        posCartProvider.overrideWith(() => _FakeCart(cart)),
      ],
      brightness: brightness,
    );

void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('سلة نقطة البيع — فاضية 390', (WidgetTester tester) async {
    await _open(tester, const PosCart(lines: <PosCartLine>[]));
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pos_cart_empty_390.png'),
    );
  });

  testWidgets('سلة نقطة البيع — 3 سطور 390', (WidgetTester tester) async {
    await _open(
      tester,
      PosCart(
        lines: <PosCartLine>[
          _line('أرز بسمتي', 'كيلو', 2, 38.50),
          _line('لبن كامل الدسم 1 لتر', 'علبة', 3, 115.50),
          _line('سكر ناعم 1 كجم', 'كيس', 1, 42),
        ],
      ),
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pos_cart_three_lines_390.png'),
    );
  });

  // الوضع الغامق: الخانتين كانوا فل فاتح ثابت والنص أبيض، فالأرقام كانت
  // بتختفي (باج محمد على 1085). الجولدن ده بيثبّت إن الأرقام باينة في الغامق.
  testWidgets('سلة نقطة البيع — 3 سطور 390 (غامق)',
      (WidgetTester tester) async {
    await _open(
      tester,
      PosCart(
        lines: <PosCartLine>[
          _line('أرز بسمتي', 'كيلو', 2, 38.50),
          _line('لبن كامل الدسم 1 لتر', 'علبة', 3, 115.50),
          _line('سكر ناعم 1 كجم', 'كيس', 1, 42),
        ],
      ),
      brightness: Brightness.dark,
    );
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/pos_cart_three_lines_390_dark.png'),
    );
  });
}
