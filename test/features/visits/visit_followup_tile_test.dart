// صف «المتابعة»: العميل المضاف لخطة النهاردة لازم يبان **مضاف**، مش يفضل
// بزرار «أضف للخطة» اللي بيدّي إحساس إنه لسه محتاج إضافة.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/visits/domain/entities/visit_entities.dart';
import 'package:hesabi/features/visits/presentation/widgets/visit_widgets.dart';

VisitFollowupRow _row({required bool inTodayPlan}) => VisitFollowupRow(
      kind: 'due',
      salesRepId: 'rep-1',
      salesRepName: 'مندوب أول',
      customerId: 'c1',
      customerName: 'سوبر ماركت الوفاء',
      balance: 122.4,
      inTodayPlan: inTodayPlan,
    );

Future<void> _pump(WidgetTester tester, VisitFollowupRow row) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: VisitFollowupTile(row: row, onAddToPlan: () {}),
      ),
    ),
  );
}

void main() {
  testWidgets('عميل في خطة النهاردة: شارة «في خطة اليوم» ومفيش زرار إضافة',
      (WidgetTester tester) async {
    await _pump(tester, _row(inTodayPlan: true));

    expect(find.text('في خطة اليوم'), findsOneWidget);
    expect(find.text('أضف للخطة'), findsNothing);
  });

  testWidgets('عميل مش في الخطة: الزرار ظاهر والشارة مش موجودة',
      (WidgetTester tester) async {
    await _pump(tester, _row(inTodayPlan: false));

    expect(find.text('أضف للخطة'), findsOneWidget);
    expect(find.text('في خطة اليوم'), findsNothing);
  });
}
