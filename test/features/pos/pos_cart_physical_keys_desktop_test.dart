// ديسكتوب: خانات الكمية/السعر بتاخد كيبورد الجهاز (أرقام، نقطة، backspace)
// من غير ما تفتح TextInputConnection — يعني مفيش كيبورد نظام على الشاشة،
// واللوحة الجانبية شغالة زي ما هي.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/state/pos_cart_notifier.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_cart_list.dart';

import '../../goldens/golden_harness.dart';

class _FakeCart extends PosCartNotifier {
  @override
  PosCart build() => const PosCart(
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
        ],
      );
}

void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('الديسكتوب: الخانة readOnly بس بتاخد مفاتيح الجهاز',
      (WidgetTester tester) async {
    await pumpGolden(
      tester,
      const Scaffold(body: PosCartList()),
      overrides: <Override>[posCartProvider.overrideWith(_FakeCart.new)],
      size: const Size(1366, 768),
    );

    final List<TextField> fields = tester.widgetList<TextField>(find.byType(TextField)).toList();
    expect(fields, isNotEmpty);
    expect(fields.every((TextField f) => f.readOnly), isTrue,
        reason: 'readOnly = مفيش TextInputConnection = مفيش كيبورد نظام');
    expect(fields.every((TextField f) => f.canRequestFocus), isTrue,
        reason: 'التركيز لسه شغال عشان اللوحة والكيبورد الفيزيائي');

    final TextField qty = fields.first;
    final TextEditingController controller = qty.controller!;
    await tester.tap(find.byType(TextField).first);
    await tester.pump();
    controller.text = '';
    controller.selection = const TextSelection.collapsed(offset: 0);
    await tester.pump();

    await tester.sendKeyEvent(LogicalKeyboardKey.digit7);
    await tester.pump();
    expect(controller.text, '7', reason: 'الرقم من كيبورد الجهاز دخل الخانة');

    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pump();
    expect(controller.text, '', reason: 'الـbackspace بيمسح');
  });
}
