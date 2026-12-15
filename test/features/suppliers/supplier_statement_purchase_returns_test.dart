// test/features/suppliers/supplier_statement_purchase_returns_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/suppliers/domain/entities/supplier.dart';
import 'package:hesabi/features/suppliers/domain/entities/supplier_statement.dart';
import 'package:hesabi/features/suppliers/domain/entities/supplier_stats.dart';

/// A purchase return sends goods back to the supplier, so it lowers what the
/// shop owes exactly like a payment does. Before this, the statement and the
/// supplier balance summed purchases and payments only, so every pound ever
/// returned stayed in the debt.
void main() {
  final Supplier supplier = Supplier(
    id: 'supplier-1',
    companyId: 'company-1',
    name: 'مورد تجريبي',
    isActive: true,
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
  );

  SupplierStatementEntry entry({
    required String id,
    required String type,
    required DateTime date,
    double debit = 0,
    double credit = 0,
  }) {
    return SupplierStatementEntry(
      id: id,
      type: type,
      date: date,
      debit: debit,
      credit: credit,
    );
  }

  test('a confirmed purchase return lowers the closing balance', () {
    final SupplierStatement statement = SupplierStatement.build(
      supplier: supplier,
      openingBalance: 0,
      entries: <SupplierStatementEntry>[
        entry(
          id: 'p1',
          type: SupplierStatementEntryType.purchase,
          date: DateTime(2026, 12, 1),
          debit: 1000,
        ),
        entry(
          id: 'pay1',
          type: SupplierStatementEntryType.payment,
          date: DateTime(2026, 12, 5),
          credit: 400,
        ),
        entry(
          id: 'r1',
          type: SupplierStatementEntryType.purchaseReturn,
          date: DateTime(2026, 12, 8),
          credit: 150,
        ),
      ],
    );

    // 1000 - 400 - 150. Without the return the statement would say 600.
    expect(statement.closingBalance.toDouble(), closeTo(450, 0.0001));
    expect(statement.totalDebit, closeTo(1000, 0.0001));
    expect(statement.totalCredit, closeTo(550, 0.0001));
    expect(statement.entries.last.balanceAfter, closeTo(450, 0.0001));
    expect(statement.entries.last.isPurchaseReturn, isTrue);
  });

  test('the return is counted inside the period it was made in', () {
    final SupplierStatement statement = SupplierStatement.build(
      supplier: supplier,
      openingBalance: 600,
      entries: <SupplierStatementEntry>[
        entry(
          id: 'r1',
          type: SupplierStatementEntryType.purchaseReturn,
          date: DateTime(2026, 12, 8),
          credit: 150,
        ),
      ],
      fromDate: DateTime(2026, 12, 1),
      toDate: DateTime(2026, 12, 31),
    );

    expect(statement.openingBalance, closeTo(600, 0.0001));
    expect(statement.closingBalance.toDouble(), closeTo(450, 0.0001));
  });

  test('SupplierTotals.balance subtracts confirmed returns', () {
    const SupplierTotals withReturn = SupplierTotals(
      purchased: 1000,
      paid: 400,
      returned: 150,
    );
    const SupplierTotals withoutReturn = SupplierTotals(
      purchased: 1000,
      paid: 400,
    );

    expect(withReturn.balance, closeTo(450, 0.0001));
    expect(withoutReturn.balance, closeTo(600, 0.0001));
    expect(SupplierTotals.zero().balance, 0);
    // The two totals are no longer equal once a return exists, which is the
    // bug this guards: the supplier list used to show 600 for both.
    expect(withReturn, isNot(equals(withoutReturn)));
  });
}
