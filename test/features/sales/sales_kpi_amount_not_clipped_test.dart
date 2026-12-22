// test/features/sales/sales_kpi_amount_not_clipped_test.dart
//
// المبلغ في كروت KPI فلوس على الشاشة، ومينفعش يتقصّ ولا يتقرّب.
// قبل كده الرقم و«ج.م» كانوا نص واحد بحجم 16 جوّه Expanded + ellipsis، فعلى
// موبايل 360 بكسل «11,125.00 ج.م» كان بيطلع «11,125.00 ج...».
//
// الاختبارات دي بتقفل التلات حالات اللي محمد طلبها (٣ و٥ و٧ أرقام) على أضيق
// عرض مدعوم، وبتتأكد إن الرقم كامل زي ما هو من غير تقريب ولا اختصار.

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_colors.dart';
import 'package:hesabi/core/utils/formatters.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';
import 'package:hesabi/features/sales/presentation/widgets/sales_kpi_row.dart';

import '../../support/test_fonts.dart';

/// الرقم وبعده الوحدة، زي ما بيتعرضوا في الكارت.
String _kpiText(double value) => '${AppFormatters.moneyPlain(value)} ج.م';

Widget _wrap(Widget child) => ProviderScope(
      child: MaterialApp(home: Scaffold(body: child)),
    );

SalesDayMonthTotals _totals({
  required double monthTotal,
  required double monthPaid,
  required int monthCount,
}) =>
    SalesDayMonthTotals(
      todayTotal: monthTotal,
      todayCount: monthCount,
      monthTotal: monthTotal,
      monthCount: monthCount,
      monthPaid: monthPaid,
    );

/// كل النصوص اللي في الكروت، مفكوكة من الـRichText (المبلغ + الوحدة نص واحد
/// بجزئين بحجمين).
List<String> _renderedTexts(WidgetTester tester) => tester
    .widgetList<RichText>(find.byType(RichText))
    .map((RichText r) => r.text.toPlainText())
    .toList(growable: false);

void main() {
  setUpAll(loadAppFonts);

  Future<void> pumpAt360(
    WidgetTester tester, {
    required double monthTotal,
    required double monthPaid,
    required double uncollected,
    double width = 360,
    int monthCount = 19,
    int uncollectedCount = 19,
  }) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _wrap(
        SalesKpiRow(
          serverDayMonth: AsyncData<SalesDayMonthTotals?>(
            _totals(
              monthTotal: monthTotal,
              monthPaid: monthPaid,
              monthCount: monthCount,
            ),
          ),
          serverUncollected:
              AsyncData<SalesUncollectedTotals?>(SalesUncollectedTotals(
            total: uncollected,
            count: uncollectedCount,
          )),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('٣ أرقام: الرقم كامل على ٣٦٠ بكسل', (WidgetTester tester) async {
    await pumpAt360(tester, monthTotal: 999, monthPaid: 999, uncollected: 999);

    expect(tester.takeException(), isNull);
    expect(_renderedTexts(tester), contains(_kpiText(999.0)));
  });

  testWidgets('٥ أرقام: الرقم كامل على ٣٦٠ بكسل', (WidgetTester tester) async {
    await pumpAt360(
      tester,
      monthTotal: 11125,
      monthPaid: 10214,
      uncollected: 99999,
    );

    expect(tester.takeException(), isNull);
    final List<String> texts = _renderedTexts(tester);
    expect(texts, contains(_kpiText(11125.0)));
    expect(texts, contains(_kpiText(10214.0)));
    expect(texts, contains(_kpiText(99999.0)));
    // ولا واحد فيهم اتقصّ بـ«…»
    expect(
      texts.where((String t) => t.contains('…') || t.contains('...')),
      isEmpty,
    );
  });

  testWidgets('٧ أرقام (مليون+): الرقم كامل من غير تقريب ولا اختصار',
      (WidgetTester tester) async {
    await pumpAt360(
      tester,
      monthTotal: 1234567,
      monthPaid: 1234567,
      uncollected: 1234567,
    );

    expect(tester.takeException(), isNull);
    final List<String> texts = _renderedTexts(tester);
    expect(texts, contains(_kpiText(1234567.0)));
    // مش «1.2 مليون» ولا «1,234,567» من غير قروش
    expect(texts.where((String t) => t.contains('مليون')), isEmpty);
    expect(texts.where((String t) => t.contains('ألف')), isEmpty);
  });

  testWidgets('الوصف معلومة واحدة قصيرة — من غير «•» ولا قص',
      (WidgetTester tester) async {
    await pumpAt360(
      tester,
      monthTotal: 11125,
      monthPaid: 10214,
      uncollected: 99999,
    );

    // «مبيعات»: عدد فواتير الشهر (من غير «هذا الشهر» — الشاشة كلها على الشهر).
    // «متبقي»: عدد الفواتير اللي عليها متبقي. «مدفوع»: الشهر.
    // الصيغة بتحترم العربي: 19 مفرد، 3–10 جمع.
    expect(find.text('19 فاتورة'), findsOneWidget);
    expect(find.text('متبقي 19 فاتورة'), findsOneWidget);
    expect(find.text('الشهر'), findsOneWidget);
    expect(find.textContaining('•'), findsNothing);
    expect(find.textContaining('كل الفترات'), findsNothing);
    expect(
      _renderedTexts(tester).where((String s) => s.contains('…')),
      isEmpty,
      reason: 'مفيش نص في الكروت بيتقصّ',
    );
  });

  testWidgets('الوصف بيدخل كامل — مش بيتقصّ على ٣٦٠ ولا ٣٩٠',
      (WidgetTester tester) async {
    // الوصف مسموح له ٣ سطور ومفيش عليه ellipsis. «متبقي 19 فاتورة» (15 حرف)
    // هو أطول وصف في الكروت بعد ما شيلنا «هذا الشهر» من الموبايل.
    for (final double width in <double>[360, 390]) {
      await pumpAt360(
        tester,
        monthTotal: 11125,
        monthPaid: 10214,
        uncollected: 99999,
        width: width,
      );

      for (final String text in <String>[
        '19 فاتورة',
        'متبقي 19 فاتورة',
      ]) {
        final Finder finder = find.text(text);
        expect(finder, findsOneWidget, reason: 'على $width');
        final RenderParagraph paragraph =
            tester.renderObject<RenderParagraph>(finder);
        expect(
          paragraph.didExceedMaxLines,
          isFalse,
          reason: '«$text» اتقصّ على عرض $width',
        );
        expect(
          paragraph.text.toPlainText(),
          isNot(contains('…')),
          reason: '«$text» فيه علامة قص على عرض $width',
        );
      }
    }
  });

  testWidgets('صفر فواتير: «لا فواتير» كاملة، و«متبقي» من غير سطر',
      (WidgetTester tester) async {
    await pumpAt360(
      tester,
      monthTotal: 0,
      monthPaid: 0,
      uncollected: 0,
      monthCount: 0,
      uncollectedCount: 0,
    );

    // أقصر جملة للصفر: لازم تدخل كاملة على ٣٦٠ من غير قص.
    final Finder zero = find.text('لا فواتير');
    expect(zero, findsOneWidget);
    final RenderParagraph paragraph =
        tester.renderObject<RenderParagraph>(zero);
    expect(paragraph.didExceedMaxLines, isFalse);

    // صفر فواتير عليها متبقي = مفيش سطر خالص تحت الرقم.
    expect(find.textContaining('متبقي 0'), findsNothing);
  });

  testWidgets('الوحدة أصغر من الرقم وملزوقة بيه في نفس السطر',
      (WidgetTester tester) async {
    await pumpAt360(tester, monthTotal: 999, monthPaid: 999, uncollected: 999);

    final Finder valueFinder = find.byWidgetPredicate(
      (Widget w) =>
          w is Text &&
          w.textSpan != null &&
          w.textSpan!.toPlainText().startsWith(AppFormatters.moneyPlain(999.0)),
    );
    expect(valueFinder, findsWidgets);

    final Text value = tester.widget<Text>(valueFinder.first);
    final List<InlineSpan> spans = (value.textSpan! as TextSpan).children!;
    final TextStyle amountStyle = spans.first.style!;
    final TextStyle unitStyle = spans[1].style!;

    expect(amountStyle.fontSize, AppColors.typeSummaryValue,
        reason: 'حجم الرقم من توكنز نظام التصميم مش رقم مخترع');
    expect(unitStyle.fontSize, AppColors.typeSummaryHint);
    expect(unitStyle.fontSize! < amountStyle.fontSize!, isTrue,
        reason: '«ج.م» لازم تبقى أصغر من الرقم');
    expect(spans[1].toPlainText().trim(), 'ج.م');
  });

  testWidgets('الكارت بيصغّر بدل ما يقصّ (FittedBox scaleDown)',
      (WidgetTester tester) async {
    await pumpAt360(
      tester,
      monthTotal: 12345678.9,
      monthPaid: 12345678.9,
      uncollected: 12345678.9,
    );

    final Iterable<FittedBox> boxes = tester
        .widgetList<FittedBox>(find.byType(FittedBox))
        .where((FittedBox b) => b.fit == BoxFit.scaleDown);
    expect(boxes.length, 3,
        reason: 'كل كارت لازم يملك FittedBox scaleDown للمبلغ');
    expect(tester.takeException(), isNull);
  });
}
