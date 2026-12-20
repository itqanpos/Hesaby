// هل شاشة الخزنة بتتحدّث لما حالة الوردية تتغيّر من برّه؟

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/pages/cash_register_page.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';

import '../../goldens/golden_harness.dart';

class _ShiftState {
  static bool open = true;
}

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
  Future<Shift?> build() async => _ShiftState.open ? _shift() : null;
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

  testWidgets('الخزنة بتقرأ الوردية من الprovider مش من نسخة محفوظة', (
    WidgetTester tester,
  ) async {
    _ShiftState.open = true;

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

    // النص على الشاشة: «وردية مفتوحة 2026/12/20 21:40» — فالبحث على الوقت.
    expect(find.textContaining('21:40'), findsOneWidget);

    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(CashRegisterPage)),
    );
    _ShiftState.open = false;
    container.invalidate(activeShiftProvider);
    await tester.pumpAndSettle();

    // «لا توجد وردية مفتوحة» فيها نفس الكلمة، فالفحص على وقت الفتح.
    expect(
      find.textContaining('21:40'),
      findsNothing,
      reason: 'الصفحة لسه بتعرض وردية مقفولة — يبقى عندها نسخة محفوظة',
    );
    expect(find.textContaining('لا توجد وردية مفتوحة'), findsOneWidget);
  });
}
