// test/shared/report_row_list_amount_test.dart
//
// المبلغ في صفوف التقارير: الرقم سطر واحد ومستحيل يتفصل عن وحدته.
// قبل كده كانت المسافات في نص المبلغ مسافات عادية، فأي ضيق في الصف كان بيخلّي
// الجزء اللي بعد المسافة ينزل سطر لوحده.
//
// ملاحظة على اللي بيترسم فعلاً: `_plain()` في الـwidget بيشيل رمز العملة
// المضبوط في الإعدادات، فالصفوف الافتراضية بتعرض «11,125.00» من غير «ج.م».
// الرمز بيفضل ظاهر لما يكون مختلف عن رمز الإعدادات (عملة تانية)، وده بالظبط
// الحالة اللي المسافة غير القابلة للكسر بتحميها.
//
// القياس بالارتفاع مش بعدد السطور: `RenderParagraph` مش فيه `computeLineMetrics`
// في Flutter 3.47.9، و`getSize` على النص بيدي الطول النهائي بعد الـlayout —
// سطر واحد ≈ حجم الخط، وسطرين ≈ الضعف.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/shared/theme/report_palette.dart';
import 'package:hesabi/shared/widgets/report_row_list.dart';

import '../support/test_fonts.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  setUpAll(loadAppFonts);

  /// سطر واحد ≈ حجم الخط (زائد ارتفاع السطر الطبيعي). السقف ده أقل من سطرين
  /// بمسافة أمان، فأي لفّ بيطلع فوقه.
  const double oneLineMax = ReportPalette.valueSize * 1.6;

  Future<void> pumpAt(
    WidgetTester tester, {
    required double width,
    required String amount,
    bool inlineMeta = false,
  }) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _wrap(
        ReportRowList(
          headers: const <String>['العميل', 'المبلغ'],
          rows: <List<String>>[
            <String>['عميل تجربة', amount],
          ],
          inlineMeta: inlineMeta,
        ),
      ),
    );
    await tester.pump();
  }

  /// خلية المبلغ: أول نص بيبدأ بالرقم. مش بنفترض وجود «ج.م» ولا غيابه، لأن
  /// الـwidget بيشيل رمز العملة المضبوط.
  Finder amountCell(String startsWith) => find.byWidgetPredicate(
        (Widget w) => w is Text && (w.data ?? '').startsWith(startsWith),
      );

  void expectSingleLine(
    WidgetTester tester,
    String startsWith, {
    required double width,
    required String reason,
  }) {
    final Finder finder = amountCell(startsWith);
    expect(finder, findsOneWidget, reason: 'خلية المبلغ مش موجودة');
    final Text cell = tester.widget<Text>(finder);
    expect(
      cell.data,
      isNot(contains(' ')),
      reason: 'مسافة عادية واحدة كفاية تنزّل الوحدة سطر لوحدها',
    );
    final Size size = tester.getSize(finder);
    expect(size.height, lessThanOrEqualTo(oneLineMax), reason: reason);
    expect(size.width, lessThanOrEqualTo(width), reason: 'المبلغ أوسع من الصف');
  }

  testWidgets('٦ خانات على ٣٩٠: سطر واحد', (WidgetTester tester) async {
    await pumpAt(tester, width: 390, amount: '11,125.00 ج.م');
    expect(tester.takeException(), isNull);
    expectSingleLine(tester, '11,125.00',
        width: 390, reason: 'المبلغ اتلفّ على أكتر من سطر');
  });

  testWidgets('٧ خانات على ٣٩٠: سطر واحد', (WidgetTester tester) async {
    await pumpAt(tester, width: 390, amount: '1,234,567.00 ج.م');
    expect(tester.takeException(), isNull);
    expectSingleLine(tester, '1,234,567.00',
        width: 390, reason: 'المبلغ اتلفّ على أكتر من سطر');
  });

  testWidgets('عملة مختلفة عن رمز الإعدادات: الرقم ووحدته سطر واحد',
      (WidgetTester tester) async {
    // الرمز هنا مش رمز الإعدادات، فـ`_plain` مابيشيلهوش وبيترسم مع الرقم.
    await pumpAt(tester, width: 360, amount: '1,234,567.00 USD');
    expect(tester.takeException(), isNull);
    final Finder finder = amountCell('1,234,567.00');
    expect(finder, findsOneWidget);
    final Text cell = tester.widget<Text>(finder);
    expect(
      cell.data,
      contains('\u00A0'),
      reason: 'المسافة بين الرقم والوحدة لازم تكون غير قابلة للكسر',
    );
    expect(
      tester.getSize(finder).height,
      lessThanOrEqualTo(oneLineMax),
      reason: 'الرقم ووحدته اتفصلوا على سطرين',
    );
  });

  testWidgets('٧ خانات على ٣٦٠ ومع سطر ثانوي جنب الاسم',
      (WidgetTester tester) async {
    await pumpAt(
      tester,
      width: 360,
      amount: '1,234,567.00 ج.م',
      inlineMeta: true,
    );
    expect(tester.takeException(), isNull);
    expectSingleLine(tester, '1,234,567.00',
        width: 360, reason: 'المبلغ اتلفّ على أكتر من سطر');
  });
}
