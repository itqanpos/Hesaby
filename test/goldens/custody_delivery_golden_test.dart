// Golden لشاشة «تسليم عهدة» على 390: الشريط المقفول، والشيت المفتوح.
//
// البيانات مزيّفة (19 صنف) — الغرض تثبيت الشكل مش الأرقام.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/custody/domain/entities/custody_dashboard.dart';
import 'package:hesabi/features/custody/domain/entities/stock_item.dart';
import 'package:hesabi/features/custody/presentation/pages/custody_delivery_page.dart';
import 'package:hesabi/features/custody/presentation/providers/custody_providers.dart';
import 'package:hesabi/shared/widgets/quantity_field.dart';

import 'golden_harness.dart';

const List<List<String>> _rows = <List<String>>[
  <String>['أرز بسمتي', 'كيلو', '55'],
  <String>['أرز مصري', 'كيس', '35'],
  <String>['أكياس قمامة', 'كيس', '161'],
  <String>['إسفنج', 'قطعة', '70'],
  <String>['بامبرز صغير', 'كيس', '14'],
  <String>['برجر', 'كيلو', '55'],
  <String>['بسلة', 'علبة', '40'],
  <String>['تونة قطع ٨٠ جم', 'علبة', '30'],
  <String>['حفاضات', 'كيس', '22'],
  <String>['ديتول', 'لتر', '18'],
  <String>['زيت عباد الشمس ١ لتر', 'لتر', '64'],
  <String>['سائل أطباق', 'لتر', '27'],
  <String>['سكر بني', 'كيلو', '90'],
  <String>['شاي أطفال', 'علبة', '12'],
  <String>['شاي العروسة ١٠٠ فتلة', 'علبة', '33'],
  <String>['شعيرية', 'كيس', '70'],
  <String>['شوربة عدس', 'كيس', '48'],
  <String>['شيبسي', 'كيس', '120'],
  <String>['صابون سائل', 'لتر', '26'],
];

List<WarehouseStockItem> _items() => <WarehouseStockItem>[
      for (int i = 0; i < _rows.length; i++)
        WarehouseStockItem(
          productId: 'p$i',
          productName: _rows[i][0],
          unitName: _rows[i][1],
          quantityOnHand: double.parse(_rows[i][2]),
        ),
    ];

class _FakeReps extends CustodyRepsNotifier {
  @override
  Future<List<CustodyRepSummary>> build() async => const <CustodyRepSummary>[];
}

Future<void> _fillNineteen(WidgetTester tester) async {
  for (int pass = 0; pass < 8; pass++) {
    int i = 0;
    while (true) {
      final int count = find.byType(QuantityField).evaluate().length;
      if (i >= count) break;
      await tester.enterText(find.byType(QuantityField).at(i), '4');
      await tester.pump();
      i++;
    }
    await tester.drag(find.byType(ListView).first, const Offset(0, -520));
    await tester.pumpAndSettle();
  }
  await tester.drag(find.byType(ListView).first, const Offset(0, 4000));
  await tester.pumpAndSettle();
  final int topCount = find.byType(QuantityField).evaluate().length;
  for (int i = 0; i < 2 && i < topCount; i++) {
    await tester.enterText(find.byType(QuantityField).at(i), '5');
    await tester.pump();
  }
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
}

Future<void> _openPage(WidgetTester tester) async {
  await pumpGolden(
    tester,
    const CustodyDeliveryPage(
      repId: 'rep-1',
      repName: 'أحمد مصطفي',
      sourceWarehouseId: 'w1',
      sourceWarehouseName: 'المخزن الرئيسي',
    ),
    overrides: <Override>[
      warehouseStockProvider('w1').overrideWith((Ref ref) async => _items()),
      custodyRepsProvider.overrideWith(_FakeReps.new),
    ],
  );
}

void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('تسليم عهدة — الشريط المقفول 390', (WidgetTester tester) async {
    await _openPage(tester);
    await _fillNineteen(tester);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/custody_summary_bar_390.png'),
    );
  });

  testWidgets('تسليم عهدة — الشيت المفتوح 390', (WidgetTester tester) async {
    await _openPage(tester);
    await _fillNineteen(tester);

    await tester.tap(find.textContaining('صنف').last);
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/custody_summary_sheet_390.png'),
    );
  });
}
