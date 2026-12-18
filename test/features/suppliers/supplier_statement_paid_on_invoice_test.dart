// test/features/suppliers/supplier_statement_paid_on_invoice_test.dart

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/suppliers/domain/entities/supplier.dart';
import 'package:hesabi/features/suppliers/domain/entities/supplier_statement.dart';
import 'package:hesabi/features/suppliers/domain/entities/supplier_stats.dart';

/// فاتورة شراء مسددة وقت الإنشاء بتتسجل في `purchases.paid_amount` وحركة
/// خزنة، من غير صف في `supplier_payments`. الكشف كان بيقرا الجدول بس، فكان
/// بيوري كل المشتريات مدين ومفيش مقابلها أي دائن: 24,633 مستحقة على مورد
/// دفع 24,633 ومرتجع 580، والصح إنه ليه عندنا 580.
///
/// الحساب المشترك هو `SupplierTotals.balance = purchased − paid − returned`،
/// والكشف لازم يطلع نفس الرقم.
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

  test('paid-at-creation purchase settles the statement like the balance', () {
    final SupplierStatement statement = SupplierStatement.build(
      supplier: supplier,
      openingBalance: 0,
      entries: <SupplierStatementEntry>[
        entry(
          id: 'p1',
          type: SupplierStatementEntryType.purchase,
          date: DateTime.utc(2026, 12, 1),
          debit: 24633,
        ),
        // مدفوع مع الفاتورة — السطر اللي كان ناقص.
        entry(
          id: 'p1-initial',
          type: SupplierStatementEntryType.payment,
          date: DateTime.utc(2026, 12, 1),
          credit: 24633,
        ),
        entry(
          id: 'r1',
          type: SupplierStatementEntryType.purchaseReturn,
          date: DateTime.utc(2026, 12, 16),
          credit: 580,
        ),
      ],
    );

    // نفس رقم شاشة الموردين بالحرف.
    const SupplierTotals totals = SupplierTotals(
      purchased: 24633,
      paid: 24633,
      returned: 580,
    );
    expect(statement.closingBalance.toDouble(), totals.balance);
    expect(statement.closingBalance.toDouble(), -580);
  });
}
