// Regression test for the statement totals that print and screen share.
//
// The fixture is the real QA customer from the test company (شركة اختبار):
// four confirmed invoices (30, 30, 30, 90), three confirmed credit-note
// returns (30 each), two sale payments (30 each), no opening balance and a
// stored customer balance of 30.00.
//
// The screen (StatementSummaryBar / StatementClosingBalanceCard) and both
// print layouts (PdfStatementBuilder A4 and 80mm) read their numbers from the
// same CustomerStatement, so pinning these values pins print == screen, and
// the last assertion ties them to the stored customer balance.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/core/money/money.dart';
import 'package:hesabi/features/sales/domain/entities/customer_statement.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';

Customer _qaCustomer() => Customer(
      id: 'd7bc0865-8124-4678-bcf9-320c84da0ca0',
      companyId: 'c1e86976-6aa6-4878-bc82-5dbae0633848',
      name: 'عميل تجربة QA',
      code: 'C-0001',
      balance: 30,
      isActive: true,
      createdAt: DateTime.utc(2026, 12, 1),
      updatedAt: DateTime.utc(2026, 12, 7),
    );

CustomerStatementEntry _entry({
  required String id,
  required String type,
  required DateTime at,
  double debit = 0,
  double credit = 0,
  String? reference,
}) =>
    CustomerStatementEntry(
      id: id,
      type: type,
      date: at,
      debit: debit,
      credit: credit,
      reference: reference,
    );

/// The QA customer's movements, in the order the repository builds them.
List<CustomerStatementEntry> _qaEntries() => <CustomerStatementEntry>[
      _entry(
        id: 'sale-0003',
        type: StatementEntryType.sale,
        at: DateTime.utc(2026, 12, 3, 9),
        debit: 30,
        reference: 'INV-2026-0003',
      ),
      _entry(
        id: 'return-0001',
        type: StatementEntryType.saleReversal,
        at: DateTime.utc(2026, 12, 3, 11),
        credit: 30,
        reference: 'RET-2026-0001',
      ),
      _entry(
        id: 'return-0002',
        type: StatementEntryType.saleReversal,
        at: DateTime.utc(2026, 12, 4, 10),
        credit: 30,
        reference: 'RET-2026-0002',
      ),
      _entry(
        id: 'return-0003',
        type: StatementEntryType.saleReversal,
        at: DateTime.utc(2026, 12, 4, 12),
        credit: 30,
        reference: 'RET-2026-0003',
      ),
      _entry(
        id: 'sale-0005',
        type: StatementEntryType.sale,
        at: DateTime.utc(2026, 12, 5, 9),
        debit: 30,
        reference: 'INV-2026-0005',
      ),
      _entry(
        id: 'payment-0005',
        type: StatementEntryType.payment,
        at: DateTime.utc(2026, 12, 5, 10),
        credit: 30,
        reference: 'INV-2026-0005',
      ),
      _entry(
        id: 'sale-0006',
        type: StatementEntryType.sale,
        at: DateTime.utc(2026, 12, 6, 9),
        debit: 30,
        reference: 'INV-2026-0006',
      ),
      _entry(
        id: 'sale-0007',
        type: StatementEntryType.sale,
        at: DateTime.utc(2026, 12, 7, 9),
        debit: 90,
        reference: 'INV-2026-0007',
      ),
      _entry(
        id: 'payment-0007',
        type: StatementEntryType.payment,
        at: DateTime.utc(2026, 12, 7, 10),
        credit: 30,
        reference: 'INV-2026-0007',
      ),
    ];

void main() {
  group('QA customer statement totals', () {
    late CustomerStatement statement;

    setUp(() {
      statement = CustomerStatement.build(
        customer: _qaCustomer(),
        entries: _qaEntries(),
        openingBalance: 0,
      );
    });

    test('every movement is its own row', () {
      expect(statement.entryCount, 9);
      expect(
        statement.entries.map((CustomerStatementEntry e) => e.reference),
        <String>[
          'INV-2026-0003',
          'RET-2026-0001',
          'RET-2026-0002',
          'RET-2026-0003',
          'INV-2026-0005',
          'INV-2026-0005',
          'INV-2026-0006',
          'INV-2026-0007',
          'INV-2026-0007',
        ],
      );
    });

    test('a sale is debited for its full total, not its unpaid part', () {
      final CustomerStatementEntry inv7 = statement.entries.firstWhere(
        (CustomerStatementEntry e) => e.reference == 'INV-2026-0007' && e.isSale,
      );
      expect(inv7.debit, 90);
    });

    test('payments are credits of their own, one row each', () {
      final List<CustomerStatementEntry> payments = statement.entries
          .where((CustomerStatementEntry e) => e.isPayment)
          .toList();
      expect(payments, hasLength(2));
      expect(payments.map((CustomerStatementEntry e) => e.credit),
          <double>[30, 30]);
    });

    test('returns lower the balance without flooring at zero', () {
      // Opening 0, first row is a 30 debit; the next three rows are 30 credits
      // each, so the running balance must go 30 -> 0 -> -30 -> -60 instead of
      // stopping at 0.
      final List<double?> running = statement.entries
          .take(4)
          .map((CustomerStatementEntry e) => e.balanceAfter)
          .toList();
      expect(running, <double>[30, 0, -30, -60]);
    });

    test('totals are debit 180, credit 150, closing 30', () {
      expect(statement.totalDebit, 180);
      expect(statement.totalCredit, 150);
      expect(statement.closingBalance, Money.fromDouble(30));
    });

    test('closing equals opening plus debit minus credit', () {
      final double derived =
          statement.openingBalance + statement.totalDebit - statement.totalCredit;
      expect(statement.closingBalance.toDouble(), derived);
    });

    test('closing equals the stored customer balance', () {
      // The stored balance is what the customers list shows and what the print
      // footer reconciles against. If these ever drift, one of the two views
      // is lying.
      expect(
        statement.closingBalance.toDouble(),
        _qaCustomer().balance,
      );
    });
  });
}
