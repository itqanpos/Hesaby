// test/features/suppliers/supplier_statement_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/money/money.dart';
import 'package:hesabi/features/suppliers/domain/entities/supplier.dart';
import 'package:hesabi/features/suppliers/domain/entities/supplier_statement.dart';

/// The supplier statement is what we hand a supplier who disputes what the
/// shop owes him, so the running balance is pinned here and kept exact.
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

  test('a purchase raises what we owe and a payment lowers it', () {
    final SupplierStatement statement = SupplierStatement.build(
      supplier: supplier,
      openingBalance: 200,
      entries: <SupplierStatementEntry>[
        entry(
          id: 'purchase-1',
          type: SupplierStatementEntryType.purchase,
          date: DateTime.utc(2026, 2, 1),
          debit: 100,
        ),
        entry(
          id: 'payment-1',
          type: SupplierStatementEntryType.payment,
          date: DateTime.utc(2026, 2, 3),
          credit: 60,
        ),
      ],
    );

    expect(statement.entries.first.balanceAfter, 300);
    expect(statement.entries.last.balanceAfter, 240);
    expect(statement.closingBalance, Money.parseOrZero('240'));
    expect(statement.isOwedToSupplier, isTrue);
    expect(statement.isSettled, isFalse);
  });

  test('entries arrive unordered and come back sorted by date', () {
    final SupplierStatement statement = SupplierStatement.build(
      supplier: supplier,
      openingBalance: 0,
      entries: <SupplierStatementEntry>[
        entry(
          id: 'payment-1',
          type: SupplierStatementEntryType.payment,
          date: DateTime.utc(2026, 3, 9),
          credit: 25,
        ),
        entry(
          id: 'purchase-1',
          type: SupplierStatementEntryType.purchase,
          date: DateTime.utc(2026, 3, 2),
          debit: 75,
        ),
      ],
    );

    expect(
      statement.entries.map((SupplierStatementEntry e) => e.id).toList(),
      <String>['purchase-1', 'payment-1'],
    );
    expect(
      statement.entries.map((SupplierStatementEntry e) => e.balanceAfter),
      <double>[75, 50],
    );
    expect(statement.closingBalance, Money.parseOrZero('50'));
  });

  test('the balance stays exact with decimal amounts', () {
    final SupplierStatement statement = SupplierStatement.build(
      supplier: supplier,
      openingBalance: 0,
      entries: <SupplierStatementEntry>[
        entry(
          id: 'purchase-1',
          type: SupplierStatementEntryType.purchase,
          date: DateTime.utc(2026, 2, 1),
          debit: 0.1,
        ),
        entry(
          id: 'purchase-2',
          type: SupplierStatementEntryType.purchase,
          date: DateTime.utc(2026, 2, 2),
          debit: 0.2,
        ),
      ],
    );

    expect(statement.closingBalance, Money.parseOrZero('0.3'));
    expect(statement.entries.last.balanceAfter, Money.parseOrZero('0.3').toDouble());
  });

  test('paying more than we owe settles the account in advance', () {
    final SupplierStatement statement = SupplierStatement.build(
      supplier: supplier,
      openingBalance: 40,
      entries: <SupplierStatementEntry>[
        entry(
          id: 'payment-1',
          type: SupplierStatementEntryType.payment,
          date: DateTime.utc(2026, 2, 1),
          credit: 100,
        ),
      ],
    );

    expect(statement.closingBalance, Money.parseOrZero('-60'));
    expect(statement.isSettled, isTrue);
    expect(statement.isOwedToSupplier, isFalse);
  });

  test('no entries keeps the opening balance', () {
    final SupplierStatement statement = SupplierStatement.build(
      supplier: supplier,
      openingBalance: 12.5,
      entries: const <SupplierStatementEntry>[],
    );

    expect(statement.isEmpty, isTrue);
    expect(statement.entryCount, 0);
    expect(statement.closingBalance, Money.parseOrZero('12.5'));
    expect(statement.totalDebit, 0);
    expect(statement.totalCredit, 0);
  });
}
