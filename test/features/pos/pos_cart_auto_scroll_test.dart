// السلة بقت تسكرول لوحدها على آخر صف لما يتضاف صنف جديد — الصنف كان
// بيتضاف تحت الشاشة (وتحت الكيبور) والكاشير ما كانش شايفه.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/state/pos_cart_notifier.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_cart_list.dart';

PosCartLine _line(int i) => PosCartLine(
      productId: 'p$i',
      productName: 'صنف $i',
      unitId: 'u1',
      unitName: 'قطعة',
      conversionFactor: 1,
      quantity: 1,
      unitPrice: 10,
    );

class _MutableCart extends PosCartNotifier {
  _MutableCart(this._cart);

  PosCart _cart;

  @override
  PosCart build() => _cart;

  void pushLine(PosCartLine line) {
    _cart = PosCart(lines: <PosCartLine>[..._cart.lines, line]);
    state = _cart;
  }
}

void main() {
  testWidgets('إضافة صنف بتسكرول السلة على آخر صف', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final _MutableCart cart = _MutableCart(
      PosCart(lines: <PosCartLine>[for (int i = 1; i <= 20; i++) _line(i)]),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          posCartProvider.overrideWith(() => cart),
        ],
        child: const MaterialApp(home: Scaffold(body: PosCartList())),
      ),
    );
    await tester.pump();

    // 20 صنف أطول من الشاشة: الصنف 21 لسه مش موجود أصلاً.
    expect(find.text('صنف 21'), findsNothing);

    cart.pushLine(_line(21));
    await tester.pumpAndSettle();

    expect(find.text('صنف 21'), findsOneWidget,
        reason: 'السلة ما سكرولتش على الصنف الجديد');
    expect(tester.takeException(), isNull);
  });

  testWidgets('سلة قصيرة: مفيش سكرول ولا استثناء', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final _MutableCart cart = _MutableCart(
      PosCart(lines: <PosCartLine>[_line(1), _line(2)]),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          posCartProvider.overrideWith(() => cart),
        ],
        child: const MaterialApp(home: Scaffold(body: PosCartList())),
      ),
    );
    await tester.pump();

    cart.pushLine(_line(3));
    await tester.pumpAndSettle();

    expect(find.text('صنف 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
