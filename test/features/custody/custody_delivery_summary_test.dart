// ملخص تسليم العهدة: الشريط المقفول سطر واحد بارتفاع ثابت مهما كان عدد
// الأصناف، والشيت المفتوح فيه اللستة + الملاحظات + زرار التسليم.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/custody/domain/entities/stock_item.dart';
import 'package:hesabi/features/custody/presentation/widgets/custody_delivery_summary.dart';

import '../../support/test_fonts.dart';

WarehouseStockItem _item(int i) => WarehouseStockItem(
      productId: 'p$i',
      productName: 'صنف $i',
      unitName: 'كيلة',
      quantityOnHand: 50,
    );

void main() {
  setUpAll(loadAppFonts);

  testWidgets('الشريط المقفول سطر واحد ومابيكبرش مع عدد الأصناف',
      (WidgetTester tester) async {
    Future<double> pumpBar(int lines) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: <Widget>[
                const Expanded(child: SizedBox()),
                CustodyDeliverySummaryBar(
                  lines: lines,
                  units: lines * 4,
                  onTap: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      return tester.getSize(find.byType(CustodyDeliverySummaryBar)).height;
    }

    final double one = await pumpBar(1);
    final double nineteen = await pumpBar(19);
    expect(nineteen, one, reason: 'ارتفاع الشريط بيتغيّر مع عدد الأصناف');
    expect(find.textContaining('صنف'), findsWidgets);
  });

  testWidgets('الشريط الفاضي بيعرض صفر ومابيفتحش',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustodyDeliverySummaryBar(lines: 0, units: 0),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('0 صنف · 0 وحدة'), findsOneWidget);
  });

  testWidgets('الشيت بيعرض كل الأصناف وزرار التسليم جوه الشيت',
      (WidgetTester tester) async {
    final List<WarehouseStockItem> chosen = <WarehouseStockItem>[
      for (int i = 1; i <= 19; i++) _item(i),
    ];
    final Map<String, double> quantities = <String, double>{
      for (int i = 1; i <= 19; i++) 'p$i': 4,
    };

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustodyDeliverySummarySheet(
            chosen: chosen,
            quantities: quantities,
            onQuantityChanged: (WarehouseStockItem item, double value) {},
            onRemove: (WarehouseStockItem item) {},
            notesController: TextEditingController(),
            submitting: false,
            isAssign: true,
            onSubmit: () {},
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('ملخص التسليم'), findsOneWidget);
    expect(find.textContaining('19'), findsWidgets);
    expect(find.textContaining('تسليم'), findsWidgets);
    expect(find.text('ملاحظات للمندوب (اختياري)'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
