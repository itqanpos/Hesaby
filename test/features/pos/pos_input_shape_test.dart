// test/features/pos/pos_input_shape_test.dart
//
// كل أماكن الإدخال في التطبيق بشكل واحد: نفس الارتفاع ونصف القطر والخلفية
// والحدود. الاختبار ده بيثبّت الأرقام (من توكنز نظام التصميم) على خانة
// العميل وخانة المبلغ وقائمة طريقة الدفع في شاشة الدفع، وبيتأكد إن «المتبقي»
// بقى لون تحذيري هادي مش أحمر خطأ.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_colors.dart';
import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/pos/presentation/dialogs/pos_payment_entry.dart';
import 'package:hesabi/features/pos/presentation/dialogs/pos_payment_widgets.dart';
import 'package:hesabi/shared/widgets/app_input_theme.dart';

import '../../support/test_fonts.dart';

Widget _host(Widget child) => MaterialApp(
      theme: AppTheme.light(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: child),
      ),
    );

void main() {
  setUpAll(loadAppFonts);

  testWidgets('الستايل المشترك على مستوى الثيم: ارتفاع 46 ونصف قطر 15',
      (WidgetTester tester) async {
    await tester.pumpWidget(_host(const SizedBox()));
    final InputDecorationThemeData inputs =
        AppTheme.light().inputDecorationTheme;

    expect(inputs.constraints?.minHeight, AppInputs.height);
    expect(AppInputs.height, AppColors.sizeSearchField);
    expect(AppInputs.radius, AppColors.radiusFilterButton);
    expect((inputs.enabledBorder! as OutlineInputBorder).borderRadius.topLeft.x,
        AppInputs.radius);
    expect(inputs.filled, isTrue);
  });

  testWidgets('خانة العميل وخانة المبلغ بنفس الارتفاع',
      (WidgetTester tester) async {
    final PosPaymentEntry entry =
        PosPaymentEntry(method: PosPaymentMethod.cash, amount: 0);
    addTearDown(entry.dispose);

    await tester.pumpWidget(
      _host(
        Column(
          children: <Widget>[
            PosCustomerRow(customerName: 'أحمد محمود السيد'),
            PosPaymentEntryCard(
              entry: entry,
              index: 0,
              canRemove: false,
              enabled: true,
              onMethodChanged: (String _) {},
              onAmountChanged: (String _) {},
              onRemove: () {},
            ),
          ],
        ),
      ),
    );

    final Size customerRow = tester.getSize(find.byType(PosCustomerRow));
    final Size amountField = tester.getSize(find.byType(TextField));
    final Size methodPicker = tester.getSize(find.byType(PopupMenuButton<String>));

    expect(customerRow.height, AppInputs.height);
    expect(amountField.height, AppInputs.height);
    expect(methodPicker.height, AppInputs.height);

    // ونفس الشيء لما يكون فيه مبلغ مكتوب (الليبل بيطلع فوق).
    final PosPaymentEntry filled =
        PosPaymentEntry(method: PosPaymentMethod.card, amount: 259.16);
    addTearDown(filled.dispose);
    await tester.pumpWidget(
      _host(
        PosPaymentEntryCard(
          entry: filled,
          index: 1,
          canRemove: true,
          enabled: true,
          onMethodChanged: (String _) {},
          onAmountChanged: (String _) {},
          onRemove: () {},
        ),
      ),
    );
    expect(tester.getSize(find.byType(TextField)).height, AppInputs.height);
  });

  testWidgets('«المتبقي» لون تحذيري هادي مش أحمر الخطأ',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      _host(
        const PosRemainingIndicator(
          remaining: 259.16,
          overpay: 0,
          totalPaid: 0,
          hasNoDue: false,
          hasCustomer: true,
        ),
      ),
    );

    final Text label = tester.widget<Text>(
      find.textContaining('المتبقي'),
    );
    expect(label.style?.color, AppColors.warning,
        reason: 'معلومة عادية، مش خطأ');
  });
}
