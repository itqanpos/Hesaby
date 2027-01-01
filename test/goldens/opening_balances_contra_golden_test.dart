// رندر «احسب من الوضع الحالي» على 390 بعد تصحيح الأرصدة المعكوسة.
//
// الحالة المختلطة: عميل مدين + عميل داين (دفع زيادة) + مورد علينا + مورد
// دفعنا له زيادة. الغرض إثبات الشكل والسلوك على الشاشة الحقيقية:
//   * 1201 بياخد سطر مدين (المدينين) وسطر دائن (اللي دفعوا زيادة)
//   * 2201 بياخد سطر دائن (علينا) وسطر مدين (دفعنا زيادة)
//   * سطر معلومات محايد مش أحمر
//
// **البيانات مزيّفة** — دي أرقام هارنس للشكل، مش أرقام قاعدة الإنتاج.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/accounting/domain/entities/gl_account.dart';
import 'package:hesabi/features/accounting/presentation/pages/opening_balances_page.dart';
import 'package:hesabi/features/accounting/presentation/providers/accounting_providers.dart';
import 'package:hesabi/features/cash/domain/entities/cash_entities.dart';
import 'package:hesabi/features/cash/presentation/providers/cash_providers.dart';
import 'package:hesabi/features/reports/domain/entities/inventory_reports.dart';
import 'package:hesabi/features/reports/presentation/providers/reports_providers.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/presentation/providers/sales_providers.dart';
import 'package:hesabi/features/suppliers/presentation/providers/supplier_stats_providers.dart';

import 'package:hesabi/core/time/app_clock.dart';

import 'golden_harness.dart';

GlAccount _acc(
  String code,
  String name, {
  GlAccountKind kind = GlAccountKind.asset,
}) =>
    GlAccount(
      code: code,
      name: name,
      kind: kind,
      normalSide: kind == GlAccountKind.asset
          ? GlNormalSide.debit
          : GlNormalSide.credit,
    );

Customer _customer(String id, String name, double balance) => Customer(
      id: id,
      companyId: 'co-1',
      name: name,
      balance: balance,
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

class _FakeCustomers extends CustomersNotifier {
  @override
  Future<List<Customer>> build() async => <Customer>[
        _customer('c1', 'عميل مدين', 3000),
        _customer('c2', 'عميل دفع زيادة', -986),
      ];
}

class _FakeStock extends StockValuationNotifier {
  @override
  Future<StockValuationReport> build() async => const StockValuationReport(
        items: <StockValuationItem>[],
        totalValue: 5000,
        totalQuantity: 0,
      );
}

class _FakeCash extends CashOverviewNotifier {
  @override
  Future<CashOverview> build() async =>
      const CashOverview(balances: <CashAccountBalance>[], totalBalance: 12000);
}

void main() {
  // الساعة مثبّتة: تاريخ «احسب من الوضع الحالي» جزء من اللقطة.
  setUp(() => AppClock.freeze(DateTime(2026, 1, 1)));
  tearDown(AppClock.reset);

  setUpAll(loadGoldenFonts);

  testWidgets('الأرصدة الافتتاحية — أرصدة معكوسة على 390', (
    WidgetTester tester,
  ) async {
    await pumpGolden(
      tester,
      const OpeningBalancesPage(),
      overrides: <Override>[
        glAccountsProvider.overrideWith(
          (Ref ref) async => <GlAccount>[
            _acc('1101', 'النقدية بالخزنة'),
            _acc('1201', 'العملاء'),
            _acc('1301', 'المخزون'),
            _acc('2201', 'الموردون', kind: GlAccountKind.liability),
            _acc('3101', 'رأس المال', kind: GlAccountKind.equity),
          ],
        ),
        openingBalancesProvider.overrideWith((Ref ref) async => null),
        fiscalYearStartProvider.overrideWith((Ref ref) async => 1),
        customersProvider.overrideWith(_FakeCustomers.new),
        stockValuationProvider.overrideWith(_FakeStock.new),
        cashOverviewProvider.overrideWith(_FakeCash.new),
        supplierBalancesProvider.overrideWith(
          (Ref ref) async => <String, SupplierBalance>{
            // علينا 2000 (شرينا ومش دفعنا).
            's1': const SupplierBalance(
              supplierId: 's1',
              totalPurchased: 2000,
              totalPaid: 0,
            ),
            // دفعنا له زيادة 150 (دفعنا أكتر من اللي شرينا).
            's2': const SupplierBalance(
              supplierId: 's2',
              totalPurchased: 0,
              totalPaid: 150,
            ),
          },
        ),
      ],
    );

    // «احسب من الوضع الحالي».
    await tester.tap(find.textContaining('احسب'));
    await tester.pumpAndSettle();

    // السطر المعلوماتي موجود، والتحذير الأحمر مش موجود.
    expect(find.textContaining('دفعوا زيادة'), findsOneWidget);

    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/opening_balances_contra_390.png'),
    );
  });
}
