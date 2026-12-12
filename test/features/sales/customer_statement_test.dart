// test/features/sales/customer_statement_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/money/money.dart';
import 'package:hesabi/features/sales/domain/entities/customer_statement.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';

/// The customer statement is what the shop shows a customer who disputes his
/// balance, so the running balance and the totals are pinned here.
void main() {
  final Customer customer = Customer(
    id: 'customer-1',
    companyId: 'company-1',
    name: 'عميل تجريبي',
    balance: 0,
    isActive: true,
    createdAt: DateTime.utc(2026, 1, 1),
    updatedAt: DateTime.utc(2026, 1, 1),
  );

  CustomerStatementEntry entry({
    required String id,
    required String type,
    required DateTime date,
    double debit = 0,
    double credit = 0,
  }) {
    return CustomerStatementEntry(
      id: id,
      type: type,
      date: date,
      debit: debit,
      credit: credit,
    );
  }

  test('a sale raises the balance and a payment lowers it', () {
    final CustomerStatement statement = CustomerStatement.build(
      customer: customer,
      openingBalance: 100,
      entries: <CustomerStatementEntry>[
        entry(
          id: 'sale-1',
          type: StatementEntryType.sale,
          date: DateTime.utc(2026, 2, 1),
          debit: 50,
        ),
        entry(
          id: 'payment-1',
          type: StatementEntryType.payment,
          date: DateTime.utc(2026, 2, 2),
          credit: 30,
        ),
      ],
    );

    expect(statement.entries.first.balanceAfter, 150);
    expect(statement.entries.last.balanceAfter, 120);
    expect(statement.closingBalance, Money.parseOrZero('120'));
    expect(statement.totalDebit, 50);
    expect(statement.totalCredit, 30);
    expect(statement.isInDebt, isTrue);
    expect(statement.isSettled, isFalse);
  });

  test('entries arrive unordered and come back sorted by date', () {
    final CustomerStatement statement = CustomerStatement.build(
      customer: customer,
      openingBalance: 0,
      entries: <CustomerStatementEntry>[
        entry(
          id: 'payment-1',
          type: StatementEntryType.payment,
          date: DateTime.utc(2026, 2, 5),
          credit: 40,
        ),
        entry(
          id: 'sale-1',
          type: StatementEntryType.sale,
          date: DateTime.utc(2026, 2, 1),
          debit: 100,
        ),
        entry(
          id: 'adjustment-1',
          type: StatementEntryType.adjustment,
          date: DateTime.utc(2026, 2, 3),
          credit: 10,
        ),
      ],
    );

    expect(
      statement.entries.map((CustomerStatementEntry e) => e.id).toList(),
      <String>['sale-1', 'adjustment-1', 'payment-1'],
    );
    expect(
      statement.entries.map((CustomerStatementEntry e) => e.balanceAfter),
      <double>[100, 90, 50],
    );
    expect(statement.closingBalance, Money.parseOrZero('50'));
  });

  test('two entries on the same day are ordered by id', () {
    final DateTime sameDay = DateTime.utc(2026, 3, 1);

    final CustomerStatement statement = CustomerStatement.build(
      customer: customer,
      openingBalance: 0,
      entries: <CustomerStatementEntry>[
        entry(
          id: 'b-sale',
          type: StatementEntryType.sale,
          date: sameDay,
          debit: 20,
        ),
        entry(
          id: 'a-sale',
          type: StatementEntryType.sale,
          date: sameDay,
          debit: 10,
        ),
      ],
    );

    expect(
      statement.entries.map((CustomerStatementEntry e) => e.id).toList(),
      <String>['a-sale', 'b-sale'],
    );
    expect(statement.closingBalance, Money.parseOrZero('30'));
  });

  test('totals stay exact with decimal amounts', () {
    final CustomerStatement statement = CustomerStatement.build(
      customer: customer,
      openingBalance: 0,
      entries: <CustomerStatementEntry>[
        entry(
          id: 'sale-1',
          type: StatementEntryType.sale,
          date: DateTime.utc(2026, 2, 1),
          debit: 0.1,
        ),
        entry(
          id: 'sale-2',
          type: StatementEntryType.sale,
          date: DateTime.utc(2026, 2, 2),
          debit: 0.2,
        ),
      ],
    );

    // Both the totals and the running balance are exact now.
    expect(statement.totalDebit, Money.parseOrZero('0.3').toDouble());
    expect(statement.closingBalance, Money.parseOrZero('0.3'));
    expect(statement.entries.last.balanceAfter, Money.parseOrZero('0.3').toDouble());
  });

  test('an overpayment settles the account with a credit balance', () {
    final CustomerStatement statement = CustomerStatement.build(
      customer: customer,
      openingBalance: 50,
      entries: <CustomerStatementEntry>[
        entry(
          id: 'payment-1',
          type: StatementEntryType.payment,
          date: DateTime.utc(2026, 2, 1),
          credit: 80,
        ),
      ],
    );

    expect(statement.closingBalance, Money.parseOrZero('-30'));
    expect(statement.isSettled, isTrue);
    expect(statement.isInDebt, isFalse);
  });

  test('no entries keeps the opening balance', () {
    final CustomerStatement statement = CustomerStatement.build(
      customer: customer,
      openingBalance: 75,
      entries: const <CustomerStatementEntry>[],
    );

    expect(statement.isEmpty, isTrue);
    expect(statement.entryCount, 0);
    expect(statement.closingBalance, Money.parseOrZero('75'));
    expect(statement.totalDebit, 0);
    expect(statement.totalCredit, 0);
  });

  _sameInstantSuite(customer);
}

// ---------------------------------------------------------------------------
// Same-instant ordering
// ---------------------------------------------------------------------------

void _sameInstantSuite(Customer customer) {
  group('same instant', () {
    test('the sale comes before the payment that settled it', () {
      final DateTime at = DateTime.utc(2026, 12, 11, 22);
      final CustomerStatement statement = CustomerStatement.build(
        customer: customer,
        openingBalance: 100,
        entries: <CustomerStatementEntry>[
          // Payment first in the input, deliberately.
          CustomerStatementEntry(
            id: 'p1',
            type: StatementEntryType.payment,
            date: at,
            debit: 0,
            credit: 3694,
          ),
          CustomerStatementEntry(
            id: 's1',
            type: StatementEntryType.sale,
            date: at,
            debit: 3694,
            credit: 0,
          ),
        ],
      );

      expect(
        statement.entries.map((CustomerStatementEntry e) => e.id).toList(),
        <String>['s1', 'p1'],
      );
      // 100 -> 3,794 after the sale -> 100 after the payment.
      expect(statement.entries.first.balanceAfter, 3794);
      expect(statement.entries.last.balanceAfter, 100);
      expect(statement.closingBalance.toDouble(), 100);
    });
  });
}
