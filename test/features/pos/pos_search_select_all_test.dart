// خانة بحث الكاشير: أول ما تاخد التركيز، النص القديم بيتحدد كله — فأول حرف
// جديد بيمسحه ويكتب مكانه. وده مطلوب مش بس على فتحة جديدة، كمان لما البحث
// يرجع من بحث قديم (نفس الاستعلام ونفس النتائج) أو التركيز يرجع بالـF2.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/presentation/state/pos_focus_providers.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_search_field.dart';

TextSelection _selectionOf(WidgetTester tester) {
  final TextField field = tester.widget<TextField>(find.byType(TextField));
  return field.controller!.selection;
}

String _textOf(WidgetTester tester) {
  final TextField field = tester.widget<TextField>(find.byType(TextField));
  return field.controller!.text;
}

void main() {
  late ProviderContainer container;

  setUp(() {
    container = ProviderContainer();
  });

  tearDown(() => container.dispose());

  Future<void> pumpField(WidgetTester tester) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: PosSearchField())),
      ),
    );
    await tester.pump();
  }

  testWidgets('التركيز على بحث قديم بيحدد النص كله', (WidgetTester tester) async {
    container.read(posSearchProvider.notifier).setQuery('شاي');
    await pumpField(tester);

    expect(_textOf(tester), 'شاي', reason: 'الاستعلام القديم بيفضل زي ما هو');

    container.read(posSearchFocusNodeProvider).requestFocus();
    await tester.pump();

    expect(
      _selectionOf(tester),
      const TextSelection(baseOffset: 0, extentOffset: 3),
      reason: 'أول حرف جديد لازم يستبدل البحث القديم كله',
    );
  });

  testWidgets('التركيز التاني (بعد ما خرج ورجع) بيحدد تاني',
      (WidgetTester tester) async {
    container.read(posSearchProvider.notifier).setQuery('سكر');
    await pumpField(tester);

    final FocusNode node = container.read(posSearchFocusNodeProvider);
    node.requestFocus();
    await tester.pump();
    expect(_selectionOf(tester), const TextSelection(baseOffset: 0, extentOffset: 3));

    node.unfocus();
    await tester.pump();
    node.requestFocus();
    await tester.pump();

    expect(
      _selectionOf(tester),
      const TextSelection(baseOffset: 0, extentOffset: 3),
      reason: 'الرجوع لنفس البحث لازم يحدد تاني، مش يسيب المؤشر في الآخر',
    );
  });

  testWidgets('دوسة جوه النص بعد التحديد بتحط المؤشر مكانها',
      (WidgetTester tester) async {
    container.read(posSearchProvider.notifier).setQuery('شاي أخضر');
    await pumpField(tester);

    container.read(posSearchFocusNodeProvider).requestFocus();
    await tester.pump();
    expect(_selectionOf(tester).isCollapsed, isFalse);

    // دوسة في نص الخانة: المؤشر بيروح لمكانها والتحديد بيتلغي، عشان تعديل
    // جزء من البحث يفضل ممكن.
    await tester.tapAt(tester.getCenter(find.byType(TextField)));
    await tester.pump();

    expect(_selectionOf(tester).isCollapsed, isTrue,
        reason: 'الدوسة لازم تلغي التحديد وتسيب المؤشر مكانها');
  });

  testWidgets('بحث فاضي مش بيتحدد ومفيش كراش', (WidgetTester tester) async {
    await pumpField(tester);

    container.read(posSearchFocusNodeProvider).requestFocus();
    await tester.pump();

    expect(_textOf(tester), isEmpty);
    expect(_selectionOf(tester).isCollapsed, isTrue);
  });

  testWidgets('بعد إضافة صنف: التركيز بيرجع والخانة مركزة أصلًا — النص بيتحدد',
      (WidgetTester tester) async {
    // ده مسار #752: بعد الإضافة بننادي requestPosSearchFocus والخانة لسه
    // مركزة، فمفيش حدث focus. من غير العدّاد النص القديم كان بيفضل من غير
    // تحديد (باج محمد على الـAPK).
    container.read(posSearchProvider.notifier).setQuery('شاي العروسة');
    await pumpField(tester);

    final FocusNode node = container.read(posSearchFocusNodeProvider);
    node.requestFocus();
    await tester.pump();
    // الكاشير داس جوه النص، فالتحديد اتلغى والمؤشر وقف في مكانه.
    await tester.tapAt(tester.getCenter(find.byType(TextField)));
    await tester.pump();
    expect(_selectionOf(tester).isCollapsed, isTrue);

    // دلوقتي الإضافة بتحصل وبتنادي requestPosSearchFocus.
    late WidgetRef ref;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(builder: (BuildContext context, WidgetRef r, Widget? _) {
              ref = r;
              return const PosSearchField();
            }),
          ),
        ),
      ),
    );
    await tester.pump();
    requestPosSearchFocus(ref);
    await tester.pump();
    await tester.pump();

    expect(
      _selectionOf(tester),
      const TextSelection(baseOffset: 0, extentOffset: 11),
      reason: 'بعد الإضافة النص القديم لازم يتحدد عشان أول حرف يمسحه',
    );
  });

  testWidgets('العدّاد لوحده بيحدد النص حتى لو التركيز ما اتغيرش',
      (WidgetTester tester) async {
    container.read(posSearchProvider.notifier).setQuery('سكر');
    await pumpField(tester);
    container.read(posSearchFocusNodeProvider).requestFocus();
    await tester.pump();
    await tester.tapAt(tester.getCenter(find.byType(TextField)));
    await tester.pump();
    expect(_selectionOf(tester).isCollapsed, isTrue);

    container.read(posSearchSelectAllTickProvider.notifier).state++;
    await tester.pump();
    await tester.pump();

    expect(_selectionOf(tester), const TextSelection(baseOffset: 0, extentOffset: 3));
  });
}
