// زر «تقفيل الوردية» في شريط شاشة الخزنة (ديسكتوب/ويب): لازم يفتح شيت/ديالوج
// التقفيل. QA على الويب ضغط عليه ٣ مرات ومفيش أي حاجة حصلت.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/pages/cash_register_page.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';

import '../../goldens/golden_harness.dart';

Shift _shift() => Shift(
      id: 'sh1',
      companyId: 'co-1',
      cashierId: 'u1',
      openedAt: DateTime(2026, 12, 20, 21, 40),
      openingBalance: 500,
      status: 'open',
    );

class _FakeActiveShift extends ActiveShiftNotifier {
  @override
  Future<Shift?> build() async => _shift();
}

class _FakeCashAccounts extends CashAccountsNotifier {
  @override
  Future<List<CashAccount>> build() async => const <CashAccount>[];
}

class _FakeCashTransactions extends CashTransactionsNotifier {
  @override
  Future<List<CashTransaction>> build() async => const <CashTransaction>[];
}

class _FakeOverview extends CashOverviewNotifier {
  @override
  Future<CashOverview> build() async => const CashOverview.empty();
}

void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('الموبايل: تقفيل الوردية من كارت الوردية بيفتح نفس الشيت',
      (WidgetTester tester) async {
    await pumpGolden(
      tester,
      const CashRegisterPage(),
      size: const Size(400, 900),
      overrides: <Override>[
        activeShiftProvider.overrideWith(_FakeActiveShift.new),
        cashAccountsProvider.overrideWith(_FakeCashAccounts.new),
        cashTransactionsProvider.overrideWith(_FakeCashTransactions.new),
        cashOverviewProvider.overrideWith(_FakeOverview.new),
      ],
    );

    final Finder closeButton =
        find.text('إغلاق الوردية وعرض التقرير');
    expect(closeButton, findsOneWidget);

    await tester.tap(closeButton);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.textContaining('النقدية'), findsWidgets,
        reason: 'شيت التقفيل ما فتحش على الموبايل');
  });

  testWidgets('الزر بيفتح تقفيل الوردية على شاشة الديسكتوب',
      (WidgetTester tester) async {
    await pumpGolden(
      tester,
      const CashRegisterPage(),
      size: const Size(1280, 900),
      overrides: <Override>[
        activeShiftProvider.overrideWith(_FakeActiveShift.new),
        cashAccountsProvider.overrideWith(_FakeCashAccounts.new),
        cashTransactionsProvider.overrideWith(_FakeCashTransactions.new),
        cashOverviewProvider.overrideWith(_FakeOverview.new),
      ],
    );

    expect(find.text('تقفيل الوردية'), findsOneWidget);

    await tester.tap(find.text('تقفيل الوردية'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // الديالوج بيسأل عن النقدية المعدودة.
    expect(
      find.textContaining('النقدية'),
      findsWidgets,
      reason: 'ضغط «تقفيل الوردية» ما فتحش أي شيت أو ديالوج',
    );
  });
}
