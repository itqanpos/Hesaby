// test/features/pos/pos_cart_price_edit_test.dart
//
// خانة السعر في سطر السلة.
//
// السياق: «صنف استيراد ١» (101) ملوش حدود سعر مسجّلة، فالسعر مقفول في نقطة
// البيع (قرار محمد 19 ديسمبر، وأكّده 21 ديسمبر). القفل الأول كان `TextField`
// بـ`readOnly`، وطارق أثبت على 1087 إن الخانة لسه بتاخد فوكس وبتقبل كتابة —
// فالبيانات محمية بس الخانة بتوهم الكاشير. دلوقتي الخانة المقفولة عرض `Text`
// مش حقل إدخال: مفيش فوكس ولا كيبورد خالص.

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
  // (أ) الخانة المقفولة: مش حقل إدخال أصلاً، ومفيش فوكس ولا كتابة.
  testWidgets('خانة سعر مقفولة: مفيش فوكس ولا كتابة والرسالة بتظهر',
      (WidgetTester tester) async {
    final ProviderContainer container = _seeded(_line());
    addTearDown(container.dispose);

    await tester.pumpWidget(_cartApp(container));
    await tester.pumpAndSettle();

    // السطر فيه حقل إدخال واحد بس — الكمية. السعر عرض ثابت.
    expect(find.byType(TextField), findsOneWidget,
        reason: 'خانة السعر لسه حقل إدخال وهي مقفولة');
    expect(find.text('101'), findsOneWidget);

    final Finder qtyField = find.byType(TextField).first;
    await tester.tap(qtyField);
    await tester.pumpAndSettle();
    expect(tester.testTextInput.hasAnyClients, isTrue);

    // بيدوس على السعر المقفول (على الإحداثيات: النص نفسه مش قابل للّمس).
    await tester.tapAt(tester.getCenter(find.text('101')));
    await tester.pumpAndSettle();

    expect(tester.testTextInput.hasAnyClients, isFalse,
        reason: 'فيه خانة لسه متصلة بالكيبورد بعد لمس السعر المقفول');
    expect(find.text(_lockedMessage), findsOneWidget,
        reason: 'مفيش رسالة بتقول إن السعر مقفول');
    // الرسالة بقت بانر فوق الشاشة، مش سنيك بار تحت بيغطي الإجماليات.
    expect(find.byType(SnackBar), findsNothing);
    expect(find.byType(MaterialBanner), findsOneWidget);

    final PosCartLine line = container.read(posCartProvider).lines.single;
    expect(line.quantity, 1);
    expect(line.unitPrice, 101);

    // بانر التحذير بيختفي لوحده بعد 3 ثواني — بنصبر عليه في التيست.
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
  });

  // (ب) الصنف اللي ليه حدود سعر: الخانة حقل إدخال عادي، بتتعدّل وبتغيّر
  // إجمالي البند.
  testWidgets('صنف ليه حدود سعر: الخانة بتتعدّل وبتغيّر الإجمالي',
      (WidgetTester tester) async {
    final ProviderContainer container =
        _seeded(_line(minPrice: 80, maxPrice: 200));
    addTearDown(container.dispose);

    await tester.pumpWidget(_cartApp(container));
    await tester.pumpAndSettle();

    // حقلين إدخال: الكمية والسعر.
    expect(find.byType(TextField), findsNWidgets(2));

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
