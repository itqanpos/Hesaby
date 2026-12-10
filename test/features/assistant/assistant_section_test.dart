// test/features/assistant/assistant_section_test.dart

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/assistant/data/assistant_content.dart';
import 'package:hesabi/features/assistant/presentation/widgets/assistant_section.dart';
import 'package:hesabi/shared/widgets/app_text_field.dart';

Widget _wrap(Widget child) {
  return MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: ThemeData(useMaterial3: true),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(body: ListView(children: <Widget>[child])),
    ),
  );
}

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('المساعد'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('starts collapsed so the settings page stays clean',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(const AssistantSection()));
    await tester.pumpAndSettle();

    expect(find.text('المساعد'), findsOneWidget);
    expect(find.text('الأسئلة والأجوبة وشرح التطبيق'), findsOneWidget);
    expect(find.byType(AppTextField), findsNothing);
    expect(find.text('الكل'), findsNothing);
  });

  testWidgets('opening it shows the search, the categories and every answer',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(const AssistantSection()));
    await tester.pumpAndSettle();
    await _open(tester);

    expect(find.byType(AppTextField), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'الكل'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'المخزون'), findsOneWidget);
    expect(
      find.text('${assistantEntries.length} سؤال'),
      findsOneWidget,
    );
    expect(find.text('إزاي أعمل فاتورة بيع؟'), findsOneWidget);
  });

  testWidgets('typing in the search narrows the list',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(const AssistantSection()));
    await tester.pumpAndSettle();
    await _open(tester);

    await tester.enterText(find.byType(TextField), 'بلوتوث');
    await tester.pumpAndSettle();

    expect(find.text('إزاي أطبع على طابعة بلوتوث؟'), findsOneWidget);
    expect(find.text('إزاي أعمل فاتورة بيع؟'), findsNothing);
    expect(find.text('1 سؤال'), findsOneWidget);
  });

  testWidgets('a search with no match says so', (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(const AssistantSection()));
    await tester.pumpAndSettle();
    await _open(tester);

    await tester.enterText(find.byType(TextField), 'زززززز');
    await tester.pumpAndSettle();

    expect(find.text('مفيش سؤال بالكلمة دي'), findsOneWidget);
  });

  testWidgets('a category chip filters to that section only',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(const AssistantSection()));
    await tester.pumpAndSettle();
    await _open(tester);

    final Finder chip =
        find.widgetWithText(ChoiceChip, 'النسخ الاحتياطي');
    await tester.ensureVisible(chip);
    await tester.tap(chip);
    await tester.pumpAndSettle();

    expect(find.text('إزاي أعمل نسخة احتياطية؟'), findsOneWidget);
    expect(find.text('إزاي أعمل فاتورة بيع؟'), findsNothing);
  });

  testWidgets('tapping a question shows its answer',
      (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(const AssistantSection()));
    await tester.pumpAndSettle();
    await _open(tester);

    await tester.enterText(find.byType(TextField), 'أفتح وردية');
    await tester.pumpAndSettle();

    await tester.tap(find.text('إزاي أفتح وردية؟'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('الرصيد الافتتاحي'),
      findsOneWidget,
    );
  });

  testWidgets('it opens expanded when asked to, for previews',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap(const AssistantSection(initiallyExpanded: true)),
    );
    await tester.pumpAndSettle();

    expect(find.byType(AppTextField), findsOneWidget);
  });
}
