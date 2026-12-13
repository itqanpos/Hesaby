import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/reports/presentation/widgets/report_page_title.dart';

/// عنوان صفحة التقرير لازم يفضل كامل على عرض الموبايل. الشريط فيه زرار
/// الطباعة وزر المدى، فالمساحة بتضيق: قبل الإصلاح كان بيتقص لـ«المنتجات
/// الأكثر م...» على 390.
void main() {
  Widget app(String title) {
    return MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(
            title: ReportPageTitle(title),
            actions: <Widget>[
              IconButton(
                icon: const Icon(Icons.print_outlined),
                onPressed: () {},
              ),
              const SizedBox(width: 110, height: 36),
            ],
          ),
        ),
      ),
    );
  }

  testWidgets('العنوان كامل وبيتصغّر بدل ما يتقص على 390',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(780, 400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(app('المنتجات الأكثر مبيعًا'));
    await tester.pumpAndSettle();

    // النص كامل، مش مقطوع.
    expect(find.text('المنتجات الأكثر مبيعًا'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // والمساحة المتاحة أضيق من عرض النص الطبيعي، يعني اتصغّر مش اتقص.
    final Size fitted = tester.getSize(find.byType(FittedBox));
    final Size natural = tester.getSize(find.text('المنتجات الأكثر مبيعًا'));
    expect(natural.width, greaterThan(fitted.width));
  });

  testWidgets('عرض أضيق (320) كمان بيفضل كامل', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(640, 400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(app('المنتجات الأكثر مبيعًا'));
    await tester.pumpAndSettle();

    expect(find.text('المنتجات الأكثر مبيعًا'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('عنوان قصير مبيتصغّرش', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(780, 400);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(app('الموردون'));
    await tester.pumpAndSettle();

    final Size fitted = tester.getSize(find.byType(FittedBox));
    final Size natural = tester.getSize(find.text('الموردون'));
    expect(natural.width, lessThanOrEqualTo(fitted.width + 0.5));
  });
}
