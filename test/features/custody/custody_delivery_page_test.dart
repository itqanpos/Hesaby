// test/features/custody/custody_delivery_page_test.dart
//
// صفحة تسليم العهدة: المدير بيشوف المتاح في مخزن المصدر جنب كل صنف، بيكتب
// الكمية في خانة كل صنف، والملخص بيعرض عدد الأصناف والوحدات، والزر بيمنع
// التسليم لو مفيش حاجة متحددة. والكتابة مش بتتجاوز المتاح.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/custody/domain/entities/stock_item.dart';
import 'package:hesabi/features/custody/presentation/pages/custody_delivery_page.dart';
import 'package:hesabi/features/custody/presentation/providers/custody_providers.dart';
import 'package:hesabi/shared/widgets/quantity_field.dart';

Widget _app() => ProviderScope(
      overrides: <Override>[
        warehouseStockProvider('w1').overrideWith(
          (Ref ref) async => const <WarehouseStockItem>[
            WarehouseStockItem(
              productId: 'p1',
              productName: 'أرز مصري',
              unitName: 'كجم',
              quantityOnHand: 12,
            ),
            WarehouseStockItem(
              productId: 'p2',
              productName: 'زيت عافية',
              unitName: 'لتر',
              quantityOnHand: 8,
            ),
          ],
        ),
      ],
      child: const MaterialApp(
        home: CustodyDeliveryPage(
          repId: 'rep-1',
          repName: 'أحمد مصطفي',
          sourceWarehouseId: 'w1',
          sourceWarehouseName: 'المخزن الرئيسي',
        ),
      ),
    );

void main() {
  testWidgets('the page lists the source warehouse with what is available', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.textContaining('تسليم عهدة — أحمد مصطفي'), findsOneWidget);
    expect(find.text('أرز مصري'), findsOneWidget);
    // الجدول بقى أعمدة: المتاح رقم في عموده، ورأس العمود اسمه «المتاح».
    expect(find.text('المتاح'), findsOneWidget);
    expect(find.text('12'), findsWidgets);
    // الملخص بقى شريط واحد مقفول: الحالة الفاضية بتتحقق منه هو، وزرار
    // التسليم بقى جوه الشيت اللي بيفتح بالضغط على الشريط.
    expect(find.text('0 صنف · 0 وحدة'), findsOneWidget);
  });

  testWidgets('adding an item updates the summary and the button', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(QuantityField).first, '1');
    await tester.pumpAndSettle();

    expect(find.text('صنف واحد · وحدة واحدة'), findsOneWidget);

    // الزرار جوه الشيت: بنفتحه الأول.
    await tester.tap(find.text('صنف واحد · وحدة واحدة'));
    await tester.pumpAndSettle();
    expect(find.text('تسليم صنف واحد للمندوب'), findsOneWidget);
  });

  testWidgets('مسح الخانة أو كتابة صفر بيشيل الصنف من التسليم', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(QuantityField).first, '3');
    await tester.pumpAndSettle();
    expect(find.textContaining('3 وحدات'), findsOneWidget);

    await tester.enterText(find.byType(QuantityField).first, '');
    await tester.pumpAndSettle();
    expect(find.text('0 صنف · 0 وحدة'), findsOneWidget);
  });

  testWidgets('الخانة نفسها بتتقصّ على المتاح لما تسيبها', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    // أرز مصري متاح 12: كتابة 20 بتتقصّ لـ12 في الموديل والملخص.
    final Finder field = find.byType(QuantityField).first;
    await tester.enterText(field, '20');
    await tester.pumpAndSettle();
    expect(find.textContaining('فقط'), findsWidgets);

    // وأول ما الخانة تفقد التركيز، النص نفسه بيطابق الكمية الفعلية.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();

    final TextField input = tester.widget<TextField>(
      find.descendant(of: field, matching: find.byType(TextField)),
    );
    expect(input.controller?.text, '12');
    expect(find.textContaining('12 وحدة'), findsOneWidget);
  });

  testWidgets('the quantity cannot go past what the warehouse has', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    // أرز مصري متاح 12: كتابة 13 بتتقصّ لـ12.
    await tester.enterText(find.byType(QuantityField).first, '13');
    await tester.pumpAndSettle();

    expect(find.text('صنف واحد · 12 وحدة'), findsOneWidget);
    expect(find.textContaining('فقط'), findsWidgets);
  });
}
