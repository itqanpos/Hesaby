// الرقم اللي مش معروف ما يبانش صفر.
//
// المندوب اللي بيشوف «0» في «الخطة» بيفتكر إن مفيش شغل النهاردة. لما أرقام
// الأسبوع تفشل في التحميل، العدّادات لازم تقول «—» مش صفر.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/visits/domain/entities/visit_entities.dart';
import 'package:hesabi/features/visits/presentation/widgets/visit_widgets.dart';

Widget _wrap(Widget child) => MaterialApp(
      theme: AppTheme.light(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: child),
      ),
    );

void main() {
  testWidgets('فشل التحميل بيعرض شرطة مش صفر', (WidgetTester tester) async {
    await tester.pumpWidget(_wrap(const VisitStatsRow(stat: null, failed: true)));
    await tester.pumpAndSettle();

    expect(find.text('0'), findsNothing);
    expect(find.text('—'), findsNWidgets(3));
  });

  testWidgets('وقت التحميل بيعرض شرطة مش صفر', (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap(const VisitStatsRow(stat: null, loading: true)),
    );
    await tester.pumpAndSettle();

    expect(find.text('0'), findsNothing);
    expect(find.text('—'), findsNWidgets(3));
  });

  testWidgets('بيانات حقيقية بتتعرض زي ما هي', (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap(
        VisitStatsRow(
          stat: VisitDayStat(
            day: DateTime(2026, 12, 22),
            planned: 7,
            done: 3,
            collected: 1250.5,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('7'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('—'), findsNothing);
  });
}
