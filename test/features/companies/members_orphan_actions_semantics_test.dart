// test/features/companies/members_orphan_actions_semantics_test.dart
//
// صف الموظف/المندوب اللي من غير حساب دخول: زرارين (تعديل/حذف) في جدول
// الديسكتوب لازم يكون لكل واحد **اسم** في شجرة الوصول، زي باقي الصفوف.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/shared/desktop/desktop_kit.dart';

void main() {
  testWidgets('أزرار صف من غير حساب ليها أسماء', (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: <Widget>[
              DeskIconButton(
                icon: Icons.edit_outlined,
                tooltip: 'تعديل',
                onPressed: () {},
              ),
              const SizedBox(width: 4),
              DeskIconButton(
                icon: Icons.delete_outline,
                tooltip: 'حذف',
                onPressed: () {},
              ),
            ],
          ),
        ),
      ),
    );

    expect(find.bySemanticsLabel('تعديل'), findsOneWidget);
    expect(find.bySemanticsLabel('حذف'), findsOneWidget);
  });
}
