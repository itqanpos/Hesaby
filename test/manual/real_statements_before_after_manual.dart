// Manual harness — نفس بيانات المستندين الحقيقيين اللي طارق طبعهما
// (`statement-CUS-01` و`supplier-statement-SUP-01`) بعد الإصلاح، للمقارنة
// قبل/بعد.
//
// الأرقام والتواريخ مأخوذة من الـPDF الحقيقي نفسه، بس بتوقيت UTC (زي اللي
// جاي من القاعدة) عشان التاريخ المحلي يبان صح.
//
//   flutter test --no-pub test/manual/real_statements_before_after_manual.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import 'package:hesabi/features/sales/data/services/pdf_statement_builder.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/sales/domain/entities/customer_statement.dart';
import 'package:hesabi/features/suppliers/data/services/pdf_supplier_statement_builder.dart';
import 'package:hesabi/features/suppliers/domain/entities/supplier.dart';
import 'package:hesabi/features/suppliers/domain/entities/supplier_statement.dart';

void main() {
  test('real statements after fix', () async {
    final Customer customer = Customer(
      id: 'c-1',
      companyId: 'company-1',
      name: 'مطعم الشرق',
      code: 'CUS-01',
      phone: '01011112222',
      balance: 423.25,
      isActive: true,
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 1, 1),
    );

    CustomerStatementEntry e(
      String id,
      String type,
      DateTime at,
      double debit,
      double credit,
      String? ref,
      String desc,
    ) =>
        CustomerStatementEntry(
          id: id,
          type: type,
          date: at,
          debit: debit,
          credit: credit,
          reference: ref,
          description: desc,
        );

    final DateTime d = DateTime(2026, 12, 16);
    final CustomerStatement customerStatement = CustomerStatement.build(
      customer: customer,
      entries: <CustomerStatementEntry>[
        e('1', StatementEntryType.sale, d.add(const Duration(hours: 3)),
            380, 0, 'INV-2026-0054', 'فاتورة بيع'),
        e('2', StatementEntryType.sale, d.add(const Duration(hours: 3)),
            60, 0, 'INV-2026-0006', 'فاتورة بيع'),
        e('3', StatementEntryType.sale, d.add(const Duration(hours: 3)),
            220, 0, 'INV-2026-0030', 'فاتورة بيع'),
        e('4', StatementEntryType.payment, d.add(const Duration(hours: 3)),
            0, 24, 'INV-2026-0006 · نقدي', 'دفعة — سداد فاتورة'),
        e('5', StatementEntryType.payment, d.add(const Duration(hours: 10, minutes: 35)),
            0, 88, 'INV-2026-0030 · نقدي', 'دفعة — سداد فاتورة'),
        e('6', StatementEntryType.payment, d.add(const Duration(hours: 10, minutes: 35)),
            0, 152, 'INV-2026-0054 · نقدي', 'دفعة — سداد فاتورة'),
        e('7', StatementEntryType.payment, d.add(const Duration(hours: 10, minutes: 35)),
            0, 32, 'INV-2026-0058 · نقدي', 'دفعة — سداد فاتورة'),
        e('8', StatementEntryType.sale, d.add(const Duration(hours: 10, minutes: 19)),
            32, 0, 'INV-2026-0058', 'فاتورة بيع'),
        e('9', StatementEntryType.payment, d.add(const Duration(hours: 10, minutes: 19)),
            0, 0.75, null, 'دفعة — نقدي'),
        e('10', StatementEntryType.sale, d.add(const Duration(hours: 10, minutes: 19)),
            28, 0, 'INV-2026-0062', 'فاتورة بيع'),
      ],
      openingBalance: 0,
      fromDate: DateTime(2026, 12, 16),
      toDate: DateTime(2026, 12, 16, 23, 59),
    );

    final Uint8List c = await PdfStatementBuilder.build(
      statement: customerStatement,
      size: ReceiptPaperSize.mm80,
      companyName: 'سوبر ماركت الأمانة',
      branchName: 'الفرع الرئيسي',
    );
    await File('/downloads/real-customer-after.pdf').writeAsBytes(c);

    // ---- supplier: نفس حركات SUP-01 بالتاريخ الحقيقي بتوقيت UTC ----
    final SupplierStatement supplierStatement = SupplierStatement.build(
      supplier: Supplier(
        id: 's-1',
        companyId: 'company-1',
        name: 'شركة النيل للمشروبات',
        code: 'SUP-01',
        phone: '01000000002',
        isActive: true,
        createdAt: DateTime(2026, 1, 1),
        updatedAt: DateTime(2026, 1, 1),
      ),
      entries: <SupplierStatementEntry>[
        // 21/11 محليًا = 20/11 22:00 UTC (نفس اللي طلع 20/11 على الورق)
        SupplierStatementEntry(
          id: 'p1',
          type: SupplierStatementEntryType.purchase,
          date: DateTime.utc(2026, 11, 20, 22),
          debit: 10495,
          credit: 0,
          reference: 'PO-1002',
        ),
        SupplierStatementEntry(
          id: 'p2',
          type: SupplierStatementEntryType.purchase,
          date: DateTime.utc(2026, 12, 10, 22),
          debit: 8565,
          credit: 0,
          reference: 'PO-1006',
        ),
        SupplierStatementEntry(
          id: 'p3',
          type: SupplierStatementEntryType.purchaseReturn,
          date: DateTime.utc(2026, 12, 15, 22),
          debit: 0,
          credit: 14,
          reference: 'PRET-2026-0001',
        ),
      ],
      openingBalance: 0,
    );

    final Uint8List s = await PdfSupplierStatementBuilder.build(
      statement: supplierStatement,
      size: ReceiptPaperSize.mm80,
      companyName: 'سوبر ماركت الأمانة',
      branchName: 'الفرع الرئيسي',
    );
    await File('/downloads/real-supplier-after.pdf').writeAsBytes(s);

    expect(c.length, greaterThan(1000));
    expect(s.length, greaterThan(1000));
  });
}
