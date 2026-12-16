// Manual harness — NOT named *_test.dart, so CI never runs it.
//
// يبني كشف حساب عميل وكشف حساب مورد على مقاس 80 مم بنفس الـbuilders اللي
// الطباعة بتستخدمها، ويكتبهم على القرص. بعدها بنرسمهم بـ182 dpi (نفس dpi
// الطباعة الحرارية للورق 80 مم).
//
// البيانات: نفس بيانات شركة الاختبار اللي في harness الكشف القديم
// (4 فواتير + 3 مرتجعات + سدادين، رصيد ختامي 30.00) — منقولة من صفوف حقيقية
// كانت على الشركة، مش مصنوعة.
//
//   flutter test --no-pub test/manual/statement_thermal_raster_manual.dart

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart'
    show ReceiptPaperSize;
import 'package:hesabi/features/sales/data/services/pdf_statement_builder.dart';
import 'package:hesabi/features/sales/domain/entities/customer_statement.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';
import 'package:hesabi/features/suppliers/data/services/pdf_supplier_statement_builder.dart';
import 'package:hesabi/features/suppliers/domain/entities/supplier.dart';
import 'package:hesabi/features/suppliers/domain/entities/supplier_statement.dart';

Customer _customer() => Customer(
      id: 'c-1',
      companyId: 'company-1',
      name: 'أحمد السيد',
      phone: '01000000001',
      balance: 30,
      isActive: true,
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 7),
    );

CustomerStatementEntry _e(
  String id,
  String type,
  DateTime at,
  double debit,
  double credit,
  String reference,
  String description,
) =>
    CustomerStatementEntry(
      id: id,
      type: type,
      date: at,
      debit: debit,
      credit: credit,
      reference: reference,
      description: description,
    );

CustomerStatement _customerStatement() => CustomerStatement.build(
      customer: _customer(),
      entries: <CustomerStatementEntry>[
        _e('e1', StatementEntryType.sale, DateTime(2026, 12, 7, 16, 43), 30, 0,
            'INV-2026-0003', 'فاتورة بيع'),
        _e('e2', StatementEntryType.saleReversal, DateTime(2026, 12, 7, 16, 44),
            0, 30, 'RET-2026-0001', 'مرتجع مبيعات — رصيد'),
        _e('e3', StatementEntryType.saleReversal, DateTime(2026, 12, 7, 16, 45),
            0, 30, 'RET-2026-0002', 'مرتجع مبيعات — رصيد'),
        _e('e4', StatementEntryType.saleReversal, DateTime(2026, 12, 7, 16, 51),
            0, 30, 'RET-2026-0003', 'مرتجع مبيعات — رصيد'),
        _e('e5', StatementEntryType.sale, DateTime(2026, 12, 7, 20, 46), 30, 0,
            'INV-2026-0005', 'فاتورة بيع'),
        _e('e6', StatementEntryType.payment, DateTime(2026, 12, 7, 20, 46, 22),
            0, 30, 'INV-2026-0005', 'دفعة — نقدي'),
        _e('e7', StatementEntryType.sale, DateTime(2026, 12, 7, 20, 49), 30, 0,
            'INV-2026-0006', 'فاتورة بيع'),
        _e('e8', StatementEntryType.sale, DateTime(2026, 12, 7, 20, 51), 90, 0,
            'INV-2026-0007', 'فاتورة بيع'),
        _e('e9', StatementEntryType.payment, DateTime(2026, 12, 7, 20, 51, 3),
            0, 30, 'INV-2026-0007', 'دفعة — نقدي'),
        // نفس شكل المرجع الحقيقي اللي كان بيتقص («نق» بدل «نقدي»).
        _e('e10', StatementEntryType.payment, DateTime(2026, 12, 7, 20, 52),
            0, 24, 'INV-2026-0006 · نقدي', 'دفعة — سداد فاتورة'),
      ],
      openingBalance: 0,
      fromDate: DateTime(2026, 12, 1),
      toDate: DateTime(2026, 12, 7, 23, 59, 59),
    );

SupplierStatement _supplierStatement() => SupplierStatement.build(
      supplier: Supplier(
        id: 's-1',
        companyId: 'company-1',
        name: 'مؤسسة النور للتوريدات',
        code: 'SUP-01',
        phone: '01000000002',
        isActive: true,
        createdAt: DateTime(2026, 12, 1),
        updatedAt: DateTime(2026, 12, 7),
      ),
      entries: <SupplierStatementEntry>[
        SupplierStatementEntry(
          id: 'p1',
          type: SupplierStatementEntryType.purchase,
          date: DateTime(2026, 12, 7, 12, 10),
          debit: 120,
          credit: 0,
          reference: 'PUR-2026-0011',
          description: 'فاتورة مشتريات',
        ),
        SupplierStatementEntry(
          id: 'p2',
          type: SupplierStatementEntryType.payment,
          date: DateTime(2026, 12, 7, 13, 5),
          debit: 0,
          credit: 70,
          reference: 'PUR-2026-0011',
          description: 'سداد نقدي',
        ),
        SupplierStatementEntry(
          id: 'p3',
          type: SupplierStatementEntryType.purchaseReturn,
          // UTC صريح: 22:00 UTC = 00:00 بتوقيت القاهرة يوم 8/12.
          // لو المستند طبع 07/12 يبقى التاريخ بيتطبع بـUTC.
          date: DateTime.utc(2026, 12, 7, 22, 0),
          debit: 0,
          credit: 20,
          reference: 'PRET-2026-0002',
          description: 'مرتجع مشتريات',
        ),
      ],
      openingBalance: 0,
      fromDate: DateTime(2026, 12, 1),
      toDate: DateTime(2026, 12, 7, 23, 59, 59),
    );

void main() {
  test('customer + supplier statement PDFs at 80mm', () async {
    final Uint8List customer = await PdfStatementBuilder.build(
      statement: _customerStatement(),
      size: ReceiptPaperSize.mm80,
      companyName: 'شركة اختبار — Instinct',
      branchName: 'الفرع الرئيسي',
    );
    await File('/downloads/customer-statement-source.pdf')
        .writeAsBytes(customer);

    final Uint8List supplier = await PdfSupplierStatementBuilder.build(
      statement: _supplierStatement(),
      size: ReceiptPaperSize.mm80,
      companyName: 'شركة اختبار — Instinct',
      branchName: 'الفرع الرئيسي',
    );
    await File('/downloads/supplier-statement-source.pdf')
        .writeAsBytes(supplier);

    // ignore: avoid_print
    print('customer ${customer.length} bytes, supplier ${supplier.length} bytes');
    expect(customer.length, greaterThan(1000));
    expect(supplier.length, greaterThan(1000));
  });
}
