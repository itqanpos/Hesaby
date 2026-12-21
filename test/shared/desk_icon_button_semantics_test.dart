// test/shared/desk_icon_button_semantics_test.dart
//
// أيقونة إجراء في جدول الديسكتوب لازم يكون ليها **اسم** في شجرة الوصول،
// مش أيقونة سايبة. الـtooltip بيفيد الماوس، والاسم بيفيد قارئ الشاشة.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/shared/desktop/desktop_kit.dart';

Widget _host(Widget child) => MaterialApp(
      home: Scaffold(body: Center(child: child)),
    );

void main() {
  testWidgets('الزرار له اسم في شجرة الوصول', (WidgetTester tester) async {
    await tester.pumpWidget(_host(
      DeskIconButton(
        icon: Icons.edit_outlined,
        tooltip: 'تعديل',
        onPressed: () {},
      ),
    ));

    expect(find.bySemanticsLabel('تعديل'), findsOneWidget);
  });

  testWidgets('الاسم بيتغير مع الـtooltip', (WidgetTester tester) async {
    await tester.pumpWidget(_host(
      DeskIconButton(
        icon: Icons.delete_outline,
        tooltip: 'حذف',
        onPressed: () {},
      ),
    ));

    expect(find.bySemanticsLabel('حذف'), findsOneWidget);
    expect(find.bySemanticsLabel('تعديل'), findsNothing);
  });

  testWidgets('الزرار المعطّل لسه ليه اسم', (WidgetTester tester) async {
    await tester.pumpWidget(_host(
      const DeskIconButton(
        icon: Icons.edit_outlined,
        tooltip: 'تعديل',
      ),
    ));

    expect(find.bySemanticsLabel('تعديل'), findsOneWidget);
  });
}
