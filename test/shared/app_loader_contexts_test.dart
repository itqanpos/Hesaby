// AppLoader لازم يشتغل في أي أب من غير ما يرمي.
//
// الباج ده حصل ٤ مرات في يوم واحد (الرواتب · السلف · الحضور · الصفحة
// الرئيسية) لأن السكيلتون `ListView`، وأي أب بيبعت قيد غير محدود بيخلّيه
// يرمي. القاعدة في الودجت: السكيلتون لما الصندوق محدود في الاتجاهين
// وارتفاعه > 300، وغير كده سبينر. التست ده بيقفل الحالات الأربعة.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/shared/widgets/app_loader.dart';

Widget _wrap(Widget child) => MaterialApp(
      home: Scaffold(body: child),
    );

void main() {
  testWidgets('جوه Column (ارتفاع غير محدود) مابيرميش', (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Text('قبل'),
            const Padding(padding: EdgeInsets.all(12), child: AppLoader()),
            const Text('بعد'),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    expect(find.byType(AppSkeletonList), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('جوه Row (عرض غير محدود) مابيرميش', (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap(
        Row(
          children: const <Widget>[
            SizedBox(width: 80, child: Text('س')),
            AppLoader(),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    expect(find.byType(AppSkeletonList), findsNothing);
  });

  testWidgets('جوه عنصر ListView مابيرميش', (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap(
        ListView(
          children: const <Widget>[
            Text('صف'),
            AppLoader(),
          ],
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('جسم صفحة محدود وطويل → سكيلتون', (WidgetTester tester) async {
    await tester.pumpWidget(
      _wrap(
        SizedBox(
          height: 800,
          child: const AppLoader(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    expect(find.byType(AppSkeletonList), findsOneWidget);
  });
}
