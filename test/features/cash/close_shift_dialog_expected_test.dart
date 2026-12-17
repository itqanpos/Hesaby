import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';
import 'package:hesabi/features/cash/presentation/widgets/close_shift_dialog.dart';

/// أرقام وردية الديمو اللي طارق قفلها: افتتاحي 500.00 وحركات 106 + 312 + 106 +
/// 38.70 = 562.70، فالمتوقع 1,062.70. الفرق السالب 39.75 من نفس الحادثة
/// (المعدود 500 والمتوقع 539.75 في التقرير).
void main() {
  final Shift shift = Shift(
    id: 'sh-1',
    companyId: 'company-1',
    cashierId: 'user-1',
    openedAt: DateTime(2026, 12, 16, 3, 24),
    openingBalance: 500,
    status: 'open',
  );

  CashTransaction tx(String id, double amount) => CashTransaction(
        id: id,
        companyId: 'company-1',
        accountId: 'acc-1',
        accountName: 'الخزنة الرئيسية',
        accountType: CashAccountType.cash,
        direction: CashDirection.inFlow,
        amount: amount,
        sourceType: 'sale',
        transactionDate: DateTime(2026, 12, 16, 10, 15),
        shiftId: 'sh-1',
      );

  Widget app({List<CashTransaction>? txs}) => ProviderScope(
        overrides: <Override>[
          shiftTransactionsProvider('sh-1').overrideWith(
            (Ref ref) async => txs ?? <CashTransaction>[tx('t1', 562.70)],
          ),
        ],
        child: MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Builder(
              builder: (BuildContext context) => Center(
                child: ElevatedButton(
                  onPressed: () =>
                      showCloseShiftDialog(context: context, shift: shift),
                  child: const Text('فتح'),
                ),
              ),
            ),
          ),
        ),
      );

  testWidgets('الديالوج بيعرض المتوقع = الافتتاحي + صافي الحركات', (WidgetTester tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1,062.70'), findsOneWidget);
  });

  testWidgets('الفرق بيتحدّث وأنت بتكتب — سالب', (WidgetTester tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '1022.95');
    await tester.pumpAndSettle();
    expect(find.textContaining('39.75'), findsOneWidget);
    // الشكل بيقول نوع الفرق: ▼ عجز، والفرق نفسه بالموجب جنب العلامة.
    expect(find.textContaining('عجز'), findsOneWidget);
  });

  testWidgets('الفرق موجب', (WidgetTester tester) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, '1100');
    await tester.pumpAndSettle();
    expect(find.textContaining('37.30'), findsOneWidget);
    expect(find.textContaining('زيادة'), findsOneWidget);
  });

  testWidgets('صفر في المعدود قيمة صحيحة، مش غياب قيمة', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();

    // الحقل فاضي: مفيش فرق معروض، والتأكيد مقفول.
    expect(find.text('—'), findsWidgets);
    final Finder confirm = find.widgetWithText(FilledButton, 'تأكيد القفل');
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);

    // الكاشير كتب صفر: درج فاضي فعلًا ⇒ عجز بكامل المتوقع.
    await tester.enterText(find.byType(TextFormField).first, '0');
    await tester.pumpAndSettle();

    expect(find.textContaining('1,062.70'), findsWidgets);
    expect(find.textContaining('عجز'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(confirm).onPressed,
      isNotNull,
      reason: 'الصفر قيمة صحيحة، فالتأكيد لازم يتفتح',
    );
  });
}
