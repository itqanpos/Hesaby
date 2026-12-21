// test/features/pos/pos_cart_price_edit_test.dart
//
// خانة السعر في سطر السلة.
//
// السياق: طارق لقى إن كتابة سعر في «صنف استيراد ١» (101) مش بتتحفظ. السبب إن
// الصنف ملوش حدود سعر مسجّلة، والخانة مقفولة بالكود (قرار محمد 19 ديسمبر)،
// فالأرقام كانت تروح لخانة الكمية اللي عليها فوكس — الكاشير يقصد يعدّل السعر
// فيزوّد الكمية. محمد أكّد (21 ديسمبر) إن القفل يفضل، والباتش ده بيمنع التسريب
// وبيقوله السبب. الصنف اللي ليه حدود سعره بيتعدّل عادي جوه الحدود.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/app/theme/app_theme.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart.dart';
import 'package:hesabi/features/pos/domain/entities/pos_cart_line.dart';
import 'package:hesabi/features/pos/presentation/state/pos_providers.dart';
import 'package:hesabi/features/pos/presentation/widgets/pos_cart_list.dart';

const String _lockedMessage = 'السعر مقفول للصنف ده. عدّله من شاشة الصنف.';

Widget _cartApp(ProviderContainer container) => UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(body: PosCartList()),
      ),
    );

ProviderContainer _seeded(PosCartLine line) {
  final ProviderContainer container = ProviderContainer();
  container
      .read(posCartProvider.notifier)
      .restore(PosCart(lines: <PosCartLine>[line]));
  return container;
}

PosCartLine _line({double? minPrice, double? maxPrice}) => PosCartLine(
      productId: 'p1',
      productName: 'صنف استيراد ١',
      unitId: 'u1',
      unitName: 'قطعة',
      conversionFactor: 1,
      quantity: 1,
      unitPrice: 101,
      minSellingPrice: minPrice,
      maxSellingPrice: maxPrice,
    );

void main() {
  // (أ) و(ب): صنف ملوش حدود → الخانة مقفولة، والكتابة مش بتغيّر لا الكمية
  // ولا السعر، والرسالة بتقول السبب.
  testWidgets('خانة سعر مقفولة: الكتابة مش بتغيّر الكمية ولا السعر',
      (WidgetTester tester) async {
    final ProviderContainer container = _seeded(_line());
    addTearDown(container.dispose);

    await tester.pumpWidget(_cartApp(container));
    await tester.pumpAndSettle();

    final Finder qtyField = find.byType(TextField).at(0);
    final Finder priceField = find.byType(TextField).at(1);

    // الكاشير بيبدأ في خانة الكمية — زي ما بيحصل بعد إضافة صنف.
    await tester.tap(qtyField);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.hasAnyClients, isTrue);

    // بيدوس على خانة السعر المقفولة (بالإحداثيات: الخانة نفسها مش بتستقبل
    // لمس، اللمس بيوصّل للـGestureDetector اللي فوقها).
    await tester.tapAt(tester.getCenter(priceField));
    await tester.pumpAndSettle();

    expect(tester.testTextInput.hasAnyClients, isFalse,
        reason: 'خانة الكمية فضلت متصلة بالكيبورد، فالكتابة هتغيّر الكمية');
    expect(find.text(_lockedMessage), findsOneWidget,
        reason: 'مفيش رسالة بتقول إن السعر مقفول');

    final PosCartLine line = container.read(posCartProvider).lines.single;
    expect(line.quantity, 1);
    expect(line.unitPrice, 101);
  });

  // (ج) الصنف اللي ليه حدود سعر: الخانة بتتعدّل عادي وبتغيّر إجمالي البند.
  testWidgets('صنف ليه حدود سعر: كتابة سعر جوه الحد بتتحفظ وبتغيّر الإجمالي',
      (WidgetTester tester) async {
    final ProviderContainer container =
        _seeded(_line(minPrice: 80, maxPrice: 200));
    addTearDown(container.dispose);

    await tester.pumpWidget(_cartApp(container));
    await tester.pumpAndSettle();

    final Finder priceField = find.byType(TextField).at(1);
    await tester.tap(priceField);
    await tester.pump();
    await tester.enterText(priceField, '90');
    await tester.pump();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    final PosCartLine line = container.read(posCartProvider).lines.single;
    expect(line.unitPrice, 90, reason: 'السعر الجديد ماوصلش لبند السلة');
    expect(line.lineTotal, 90, reason: 'إجمالي البند ماتحسبش من السعر الجديد');
    expect(find.textContaining('90.00'), findsWidgets);
    expect(find.text(_lockedMessage), findsNothing);
  });
}
