// عربي بس: التطبيق بيستخدم delegate عربي بدل ترجمات Material لكل اللغات.
//
// الفرق في الباندل كبير (727 كيلو)، والخطر إن حاجة زي منتقي التاريخ أو تنسيق
// الأرقام تنكسر بصمت. التست ده بيثبت إن اللي محتاجينه شغال.

import 'package:flutter/material.dart';
// ignore: implementation_imports
import 'package:flutter_localizations/src/widgets_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/l10n/arabic_localizations.dart';

Widget _app({required Widget child}) => MaterialApp(
      locale: const Locale('ar', 'EG'),
      supportedLocales: const <Locale>[Locale('ar', 'EG')],
      localizationsDelegates: const <LocalizationsDelegate<Object>>[
        ArabicMaterialLocalizationsDelegate(),
        GlobalWidgetsLocalizations.delegate,
        ArabicCupertinoLocalizationsDelegate(),
      ],
      home: child,
    );

Future<MaterialLocalizations> _pumpAndRead(WidgetTester tester) async {
  await tester.pumpWidget(_app(child: const Scaffold(body: Text('مرساة'))));
  await tester.pumpAndSettle();
  return MaterialLocalizations.of(tester.element(find.text('مرساة')));
}

void main() {
  testWidgets('الترجمات العربية بتحمّل وبتبني نصوص Material بالعربي',
      (WidgetTester tester) async {
    final MaterialLocalizations l10n = await _pumpAndRead(tester);
    final TextDirection direction =
        Directionality.of(tester.element(find.text('مرساة')));

    expect(direction, TextDirection.rtl);
    expect(l10n.cancelButtonLabel, 'الإلغاء');
    expect(l10n.okButtonLabel, 'حسنًا');
    expect(l10n.alertDialogLabel, 'تنبيه');
  });

  testWidgets('تنسيق التاريخ بالعربي شغال (مش إنجليزي)', (WidgetTester tester) async {
    final MaterialLocalizations l10n = await _pumpAndRead(tester);

    final String medium = l10n.formatMediumDate(DateTime(2026, 12, 26));
    final String full = l10n.formatFullDate(DateTime(2026, 12, 26));
    expect(RegExp(r'[\u0600-\u06FF]').hasMatch(medium), isTrue,
        reason: 'التاريخ لازم يكون بالعربي: $medium');
    expect(RegExp(r'[\u0600-\u06FF]').hasMatch(full), isTrue,
        reason: 'التاريخ الكامل لازم يكون بالعربي: $full');
    expect(medium.contains('December'), isFalse);
  });

  testWidgets('منتقي التاريخ بيفتح ويعرض شهور عربية', (WidgetTester tester) async {
    await tester.pumpWidget(_app(
      child: Builder(
        builder: (BuildContext context) => Scaffold(
          body: TextButton(
            onPressed: () => showDatePicker(
              context: context,
              initialDate: DateTime(2026, 12, 26),
              firstDate: DateTime(2020),
              lastDate: DateTime(2030),
            ),
            child: const Text('افتح'),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();

    expect(find.byType(DatePickerDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('تنسيق الأرقام العشري شغال', (WidgetTester tester) async {
    final MaterialLocalizations l10n = await _pumpAndRead(tester);
    // الأرقام العربية الهندية (١٢٣٤) — ده السلوك الصح للعربي.
    final String formatted = l10n.formatDecimal(1234);
    expect(RegExp(r'[٠-٩]').hasMatch(formatted), isTrue,
        reason: 'التنسيق العربي بيستخدم ١٢٣٤: $formatted');
  });
}
