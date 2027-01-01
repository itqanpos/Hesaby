// Manual render harness — NOT named *_test.dart, so CI never runs it.
//
//   flutter test test/manual/web_80mm_preview_manual.dart
//
// يكتب المستندين اللي المتصفح بيستلمهم على الويب (إيصال البيع وكشف الحساب)
// في مقاس ٨٠ مم، عشان نتأكد من مقاس الورقة (MediaBox) ونشوف الشكل بالعين.
// المسار من `PDF_OUT` (الافتراضي /tmp/pdf-preview).

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart';
import 'package:hesabi/features/pos/domain/entities/receipt.dart';
import 'package:hesabi/features/sales/data/services/pdf_statement_builder.dart';
import 'package:hesabi/features/sales/domain/entities/customer_statement.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';

String get _outDir => Platform.environment['PDF_OUT'] ?? '/tmp/pdf-preview';

const String _companyName = 'شركة اختبار — Instinct';
const String _branchName = 'الفرع الرئيسي';
const String _companyPhone = '0100 000 0000';

/// إيصال بيع حقيقي: صنفين، خصم، رصيد سابق، دفعة، وQR — نفس عناصر إيصال
/// نقطة البيع وبنفس الترتيب.
Receipt _receipt() => Receipt(
      saleId: 'sale-preview',
      invoiceNumber: 'INV-2026-0184',
      dateTime: DateTime(2026, 12, 31, 13, 30),
      companyName: _companyName,
      branchName: _branchName,
      companyAddress: 'المنشية — الدقهلية',
      companyPhone: _companyPhone,
      cashierName: 'محمد السنباطي',
      customerName: 'أحمد علي حسن',
      customerPhone: '01001234567',
      lines: const <ReceiptLine>[
        ReceiptLine(
          productName: 'أرز مصري كيلو',
          unitName: 'كيلو',
          quantity: 2,
          unitPrice: 32,
          lineTotal: 64,
        ),
        ReceiptLine(
          productName: 'زيت عافية ١ لتر',
          unitName: 'زجاجة',
          quantity: 1,
          unitPrice: 78.5,
          lineTotal: 78.5,
        ),
      ],
      subtotal: 142.5,
      discount: 2.5,
      taxAmount: 0,
      total: 140,
      paidAmount: 200,
      payments: const <ReceiptPayment>[
        ReceiptPayment(method: 'cash', amount: 200),
      ],
      previousBalance: 60,
      newBalance: 0,
      showCurrencySymbol: true,
      showQrOnPrint: true,
      footer: 'شكرًا لتعاملكم معنا',
    );

Customer _customer() => Customer(
      id: 'd7bc0865-8124-4678-bcf9-320c84da0ca0',
      companyId: 'c1e86976-6aa6-4878-bc82-5dbae0633848',
      name: 'أحمد علي حسن',
      code: 'C-0001',
      phone: '0100 123 4567',
      balance: 30,
      isActive: true,
      createdAt: DateTime(2026, 12, 1),
      updatedAt: DateTime(2026, 12, 31),
    );

CustomerStatementEntry _entry(
  String id,
  String type,
  DateTime at,
  double debit,
  double credit,
  String reference,
  String description,
) {
  return CustomerStatementEntry(
    id: id,
    type: type,
    date: at,
    debit: debit,
    credit: credit,
    reference: reference,
    description: description,
  );
}

CustomerStatement _statement() {
  final List<CustomerStatementEntry> entries = <CustomerStatementEntry>[
    _entry('e1', StatementEntryType.sale, DateTime(2026, 12, 24, 16, 43), 140, 0,
        'INV-2026-0184', 'فاتورة بيع'),
    _entry('e2', StatementEntryType.payment, DateTime(2026, 12, 24, 16, 44), 0,
        140, 'INV-2026-0184', 'دفعة — سداد فاتورة INV-2026-0184 · نقدي'),
    _entry('e3', StatementEntryType.sale, DateTime(2026, 12, 27, 11, 10), 95.5, 0,
        'INV-2026-0191', 'فاتورة بيع'),
    _entry('e4', StatementEntryType.saleReversal,
        DateTime(2026, 12, 28, 9, 5), 0, 35, 'RET-2026-0007',
        'مرتجع مبيعات — رصيد'),
    _entry('e5', StatementEntryType.payment, DateTime(2026, 12, 30, 20, 12), 0,
        60.5, 'INV-2026-0191', 'دفعة — سداد فاتورة INV-2026-0191 · نقدي'),
  ];

  return CustomerStatement.build(
    customer: _customer(),
    entries: entries,
    openingBalance: 0,
    fromDate: DateTime(2026, 12, 1),
    toDate: DateTime(2026, 12, 31, 23, 59, 59),
  );
}

void main() {
  test('web 80mm previews', () async {
    final Directory dir = Directory(_outDir)..createSync(recursive: true);

    final Uint8List invoice = await PdfReceiptBuilder.build(
      receipt: _receipt(),
      size: ReceiptPaperSize.mm80,
    );
    File('${dir.path}/invoice-80mm.pdf').writeAsBytesSync(invoice);

    final Uint8List statement = await PdfStatementBuilder.build(
      statement: _statement(),
      size: ReceiptPaperSize.mm80,
      companyName: _companyName,
      branchName: _branchName,
      companyPhone: _companyPhone,
    );
    File('${dir.path}/statement-80mm.pdf').writeAsBytesSync(statement);

    expect(invoice.length, greaterThan(1000));
    expect(statement.length, greaterThan(1000));
  });
}
