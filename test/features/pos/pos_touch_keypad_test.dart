// لوحة اللمس على الجنب (ويندوز): بتفتح لما خانة رقمية تاخد التركيز، وبتكتب
// في الخانة المركزة، وبتقفل لما التركيز يخرج. الديسكتوب بس.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/presentation/widgets/pos_touch_keypad.dart';

void main() {
  testWidgets('اللوحة بتفتح مع تركيز الخانة وبتقفل لما يخرج',
      (WidgetTester tester) async {
    final TextEditingController controller = TextEditingController();
    addTearDown(controller.dispose);
    final FocusNode node = FocusNode();
    addTearDown(node.dispose);

    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: PosTouchKeypadAutoOpen(
            child: Scaffold(
              body: Column(
                children: <Widget>[
                  TextField(controller: controller, focusNode: node),
                  if (container.read(posTouchKeypadOpenProvider))
                    const SizedBox(height: 300, child: PosTouchKeypad()),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    expect(container.read(posTouchKeypadOpenProvider), isFalse);

    node.requestFocus();
    await tester.pump();
    expect(container.read(posTouchKeypadOpenProvider), isTrue,
        reason: 'خانة رقمية خدت التركيز → اللوحة تفتح');

    node.unfocus();
    await tester.pump();
    expect(container.read(posTouchKeypadOpenProvider), isFalse,
        reason: 'التركيز خرج → اللوحة تقفل');
  });

  testWidgets('الضغط على رقم بيكتب في الخانة المركزة', (WidgetTester tester) async {
    final TextEditingController controller = TextEditingController();
    addTearDown(controller.dispose);
    final FocusNode node = FocusNode();
    addTearDown(node.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: <Widget>[
              TextField(controller: controller, focusNode: node),
              const SizedBox(height: 400, child: PosTouchKeypad()),
            ],
          ),
        ),
      ),
    );

    node.requestFocus();
    controller.text = '1';
    controller.selection = const TextSelection.collapsed(offset: 1);
    await tester.pump();

    await tester.tap(find.text('2'));
    await tester.pump();

    expect(controller.text, '12', reason: 'الرقم بيتكتب في الخانة المركزة');
  });
}
