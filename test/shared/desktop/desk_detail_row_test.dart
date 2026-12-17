import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/shared/desktop/desktop_kit.dart';

/// صف «التسمية / القيمة» في اللوحة الجانبية كان بيطفح على عرض ٣١٨px (لوحة
/// الأرقام في شاشة المشتريات) لما القيمة تكون طويلة زي اسم المورد، لأن
/// المسافة كانت `Spacer` والقيمة مش مقصوصة. القيمة بقت تلف سطرين.
void main() {
  Future<void> pumpRow(WidgetTester tester, double width) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: const DeskDetailRow(
                  label: 'المورد',
                  value: 'شركة النيل للمشروبات',
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('long value does not overflow at panel width', (tester) async {
    await pumpRow(tester, 318);
    expect(tester.takeException(), isNull);
    expect(find.text('شركة النيل للمشروبات'), findsOneWidget);
  });

  testWidgets('long value does not overflow at a narrow width', (tester) async {
    await pumpRow(tester, 180);
    expect(tester.takeException(), isNull);
  });
}
