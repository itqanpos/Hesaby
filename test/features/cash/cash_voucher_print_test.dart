import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/widgets/cash_voucher_print.dart';

CashTransaction _tx({CashDirection direction = CashDirection.inFlow}) {
  return CashTransaction(
    id: 'tx-1',
    companyId: 'company-1',
    accountId: 'account-1',
    accountName: 'الخزنة الرئيسية',
    accountType: CashAccountType.cash,
    direction: direction,
    amount: 250,
    sourceType: 'manual',
    categoryName: 'إيراد متنوع',
    transactionDate: DateTime(2026, 12, 14, 10, 30),
  );
}

void main() {
  testWidgets('سند الخزنة بيعرض المقاسين والافتراضي A4', (WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (BuildContext context, WidgetRef ref, Widget? _) =>
                  ElevatedButton(
                onPressed: () => printCashVoucher(
                  context: context,
                  ref: ref,
                  transaction: _tx(),
                ),
                child: const Text('اطبع'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('اطبع'));
    await tester.pumpAndSettle();

    expect(find.text('اختر مقاس الطباعة'), findsOneWidget);
    expect(find.text('A4 (تفصيلي)'), findsOneWidget);
    expect(find.text('إيصال حراري 80 مم (ملخص)'), findsOneWidget);

    // الافتراضي هو A4: أول اختيار في القائمة.
    final double a4Y = tester.getTopLeft(find.text('A4 (تفصيلي)')).dy;
    final double mm80Y =
        tester.getTopLeft(find.text('إيصال حراري 80 مم (ملخص)')).dy;
    expect(a4Y, lessThan(mm80Y));

    await tester.tap(find.text('A4 (تفصيلي)'));
    await tester.pumpAndSettle();
  });

  test('السند بيقول قبض للداخل وصرف للخارج', () {
    final inDoc = buildCashVoucherDocument(
      transaction: _tx(),
      companyName: 'شركة تجريبية',
    );
    final outDoc = buildCashVoucherDocument(
      transaction: _tx(direction: CashDirection.outFlow),
      companyName: 'شركة تجريبية',
    );
    expect(inDoc.title, 'سند قبض');
    expect(outDoc.title, 'سند صرف');
  });
}
