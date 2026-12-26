// test/features/cash/no_zero_before_data_test.dart
//
// «0.00» على شاشة فلوس قبل ما البيانات توصل = رقم غلط بيقراه الكاشير على إنه
// الحقيقة (طارق، ٢٥ ديسمبر، build 1578: إجمالي النقدية 0.00 لـ6 ثواني وبعدها
// 3,372.00). القاعدة: طول التحميل بنعرض «—» مش صفر.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/domain/entities/cash_report_entities.dart';
import 'package:hesabi/features/cash/presentation/pages/cash_register_page.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';

import '../../goldens/golden_harness.dart';

Shift _shift() => Shift(
      id: 'sh1',
      companyId: 'co-1',
      cashierId: 'u1',
      openedAt: DateTime(2026, 12, 25, 9, 30),
      openingBalance: 2988,
      status: 'open',
    );

class _FakeActiveShift extends ActiveShiftNotifier {
  @override
  Future<Shift?> build() async => _shift();
}

/// وردية لسه بتوصل: العيب الأصلي كان في النافذة دي بالظبط.
class _PendingActiveShift extends ActiveShiftNotifier {
  @override
  Future<Shift?> build() => Completer<Shift?>().future;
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

List<Override> _overrides({
  required bool treasuriesPending,
  bool shiftPending = false,
}) =>
    <Override>[
      // الأرصدة وصلت وحالة الوردية لسه: الكارت كان بيوري الإجمالي وسطر الدرج
      // «—» — رقمين متضاربين في نفس الكارت (طارق، ٢٦ ديسمبر).
      if (shiftPending)
        activeShiftProvider.overrideWith(_PendingActiveShift.new)
      else
        activeShiftProvider.overrideWith(_FakeActiveShift.new),
      cashAccountsProvider.overrideWith(_FakeCashAccounts.new),
      cashTransactionsProvider.overrideWith(_FakeCashTransactions.new),
      cashOverviewProvider.overrideWith(_FakeOverview.new),
      cashDayTotalsProvider.overrideWith(
        (Ref ref) => Completer<CashFlowSummary>().future,
      ),
      treasuryBalancesProvider.overrideWith(
        (Ref ref) => treasuriesPending
            // مستحيل تخلص: الحالة اللي العيب ظهر فيها.
            ? Completer<List<TreasuryBalance>>().future
            : Future<List<TreasuryBalance>>.value(
                const <TreasuryBalance>[
                  TreasuryBalance(
                    treasuryId: 't1',
                    name: 'خزنة الفرع الرئيسي',
                    kind: 'main',
                    cashAccountId: 'acc-1',
                    balance: 3242,
                  ),
                  TreasuryBalance(
                    treasuryId: 't2',
                    name: 'عهد QA Rep 2',
                    kind: 'rep_custody',
                    cashAccountId: 'acc-2',
                    balance: 130,
                  ),
                ],
              ),
      ),
    ];

void main() {
  setUpAll(loadGoldenFonts);

  testWidgets('الخزنة (ديسكتوب): «—» مش 0.00 والأرصدة لسه بتتحمل', (
    WidgetTester tester,
  ) async {
    await pumpGolden(
      tester,
      const CashRegisterPage(),
      size: const Size(1366, 900),
      overrides: _overrides(treasuriesPending: true),
    );

    // خمس شرطات: إجمالي النقدية + «خزائن» + وارد/صادر/صافي اليوم.
    // المزوّدين مثبّتين على «لسه بيحمّل» فوق، فده مطابق للي المستخدم بيشوفه
    // على الحي في أول ثانية.
    expect(
      find.text('—'),
      findsAtLeastNWidgets(5),
      reason: 'الإجمالي وشريط المؤشرات كلهم لازم يقولوا «—» مش صفر',
    );
    expect(find.textContaining('0.00'), findsNothing,
        reason: 'صفر كرقم حقيقي على شاشة فلوس قبل ما البيانات توصل');
    expect(find.textContaining('بيتم تحميل الأرصدة'), findsOneWidget);
  });

  testWidgets('الخزنة (موبايل): «—» مش 0.00 والأرصدة لسه بتتحمل', (
    WidgetTester tester,
  ) async {
    await pumpGolden(
      tester,
      const CashRegisterPage(),
      size: const Size(390, 844),
      overrides: _overrides(treasuriesPending: true),
    );

    expect(find.text('—'), findsWidgets);
    expect(find.textContaining('0.00'), findsNothing);
  });

  testWidgets('الخزنة: الأرصدة وصلت وحالة الوردية لسه — الكارت كله «—»', (
    WidgetTester tester,
  ) async {
    await pumpGolden(
      tester,
      const CashRegisterPage(),
      size: const Size(1366, 900),
      overrides: _overrides(treasuriesPending: false, shiftPending: true),
    );

    // الرقم الكبير ما يظهرش قبل ما الدرج يبقى معروف.
    expect(find.textContaining('3,372'), findsNothing,
        reason: 'الإجمالي بيظهر وسطر الدرج «—» — تناقض في نفس الكارت');
    expect(find.textContaining('بيتم تحميل الوردية'), findsOneWidget);
    expect(find.text('—'), findsWidgets);
  });

  testWidgets('الخزنة: الأرقام بترجع طبيعية لما الأرصدة توصل', (
    WidgetTester tester,
  ) async {
    await pumpGolden(
      tester,
      const CashRegisterPage(),
      size: const Size(1366, 900),
      overrides: _overrides(treasuriesPending: false),
    );

    expect(find.textContaining('3,372'), findsWidgets);
    expect(find.textContaining('بيتم تحميل الأرصدة'), findsNothing);
  });
}
