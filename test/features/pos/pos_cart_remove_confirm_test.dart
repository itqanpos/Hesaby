// test/features/pos/pos_cart_remove_confirm_test.dart
//
// محمد طلب: تحذير قبل حذف صنف من سلة نقطة البيع، وتنبيه (مش سؤال) لما تضيف
// صنف موجود أصلًا. الاختبار ده بيقفل الاتنين على مستوى الودجت.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/pos/presentation/dialogs/pos_duplicate_line_dialog.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_cart_list.dart';

const String _name = 'بن اسبرسو 250 جم';

void _seed(ProviderContainer container) {
  container.read(posCartProvider.notifier).addLine(
        productId: 'p1',
        productName: _name,
        unitId: 'u1',
        unitName: 'كيس',
        conversionFactor: 1,
        quantity: 2,
        unitPrice: 165,
      );
}

Widget _cartApp(ProviderContainer container) {
  return UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: AppTheme.light(),
      home: const Scaffold(body: PosCartList()),
    ),
  );
}

void main() {
  testWidgets('حذف سطر بيسأل الأول، و«رجوع» بيسيبه في مكانه',
      (WidgetTester tester) async {
    final ProviderContainer container = ProviderContainer();
    addTearDown(container.dispose);
    _seed(container);

    await tester.pumpWidget(_cartApp(container));
    await tester.pumpAndSettle();
    expect(container.read(posCartProvider).lines, hasLength(1));

    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();

    expect(find.text('حذف الصنف من الفاتورة؟'), findsOneWidget);
    expect(find.textContaining(_name), findsWidgets);
    expect(find.textContaining('2 كيس'), findsOneWidget);

    await tester.tap(find.text('رجوع'));
    await tester.pumpAndSettle();
    expect(container.read(posCartProvider).lines, hasLength(1),
        reason: '«رجوع» مسح السطر');

    await tester.tap(find.byIcon(Icons.close).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف'));
    await tester.pumpAndSettle();

    expect(container.read(posCartProvider).lines, isEmpty);
  });

  testWidgets('تنبيه الإضافة المكررة بيقول الكمية الجديدة من غير سؤال',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) => TextButton(
              onPressed: () => posShowDuplicateNotice(
                context,
                productName: _name,
                newQuantity: 3,
                unitName: 'كيس',
              ),
              child: const Text('add'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('add'));
    await tester.pump();

    // الشكل الجديد: عنوان + نص، في بانر فوق الشاشة مش سنيك بار تحت.
    expect(find.text('الصنف موجود في السلة'), findsOneWidget);
    expect(find.text('«$_name» — الكمية بقت 3 كيس'), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing,
        reason: 'لسه بيستخدم السنيك بار القديم');

    // الرسالة غير الخطأ بتختفي لوحدها بعد 3 ثواني.
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('«$_name» — الكمية بقت 3 كيس'), findsNothing);
  });
}
