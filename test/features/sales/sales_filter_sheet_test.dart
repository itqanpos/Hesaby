import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/sales/presentation/dialogs/sales_filter_sheet.dart';

void main() {
  Future<SalesFilter?> openSheet(
    WidgetTester tester, {
    SalesFilter current = const SalesFilter(),
  }) async {
    SalesFilter? result;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Builder(
            builder: (BuildContext context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () async {
                    result = await showSalesFilterSheet(
                      context: context,
                      current: current,
                    );
                  },
                  child: const Text('فتح'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('اختيار «مسودة» بيقفل «إخفاء المسودات»',
      (WidgetTester tester) async {
    await openSheet(tester);

    // قبل الاختيار: المفتاح شغال.
    final SwitchListTile before = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'إخفاء المسودات'),
    );
    expect(before.onChanged, isNotNull);

    await tester.tap(find.widgetWithText(ChoiceChip, 'مسودة'));
    await tester.pumpAndSettle();

    final SwitchListTile after = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'إخفاء المسودات'),
    );
    // مقفول: مينفعش «مسودة» + «إخفاء المسودات» مع بعض.
    expect(after.onChanged, isNull);
    expect(after.value, isFalse);
  });

  testWidgets('«مسودة» + «إخفاء المسودات» مش بيتجمعوا في الفلتر',
      (WidgetTester tester) async {
    await openSheet(
      tester,
      current: const SalesFilter(hideDrafts: true),
    );

    await tester.tap(find.widgetWithText(ChoiceChip, 'مسودة'));
    await tester.pumpAndSettle();

    // تأكيد إن الفلتر اللي بيتحفظ مش فيه الاتنين مع بعض.
    final SwitchListTile tile = tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, 'إخفاء المسودات'),
    );
    expect(tile.value, isFalse);

  });
}
