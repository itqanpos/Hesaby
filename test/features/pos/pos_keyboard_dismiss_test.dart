// ضغطة على مكان فاضي في الشاشة بتقفل الكيبورد، والضغطة على عنصر بيتفاعل
// معاه بتفضل له (عشان إضافة صنف ما تقفلش الكيبورد).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/presentation/widgets/pos_keyboard_dismiss.dart';

void main() {
  testWidgets('ضغطة على مكان فاضي بتقفل الكيبورد', (WidgetTester tester) async {
    final FocusNode field = FocusNode();
    addTearDown(field.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: PosKeyboardDismissOnTap(
          child: Scaffold(
            body: Column(
              children: <Widget>[
                TextField(focusNode: field),
                const Expanded(child: SizedBox()),
              ],
            ),
          ),
        ),
      ),
    );

    field.requestFocus();
    await tester.pump();
    expect(field.hasFocus, isTrue);

    await tester.tapAt(const Offset(20, 500));
    await tester.pump();
    expect(field.hasFocus, isFalse, reason: 'الضغطة الفاضية لازم تقفل الكيبورد');
  });

  testWidgets('الضغط على زرار مايتقفلش الكيبورد بسببه', (WidgetTester tester) async {
    final FocusNode field = FocusNode();
    addTearDown(field.dispose);
    int taps = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: PosKeyboardDismissOnTap(
          child: Scaffold(
            body: Column(
              children: <Widget>[
                TextField(focusNode: field),
                ElevatedButton(
                  onPressed: () => taps++,
                  child: const Text('إضافة'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    field.requestFocus();
    await tester.pump();
    await tester.tap(find.text('إضافة'));
    await tester.pump();
    expect(taps, 1, reason: 'الزرار بياخد ضغطته');
  });
}
