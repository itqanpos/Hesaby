// Manual render harness — NOT named *_test.dart, so CI never picks it up.
//
// بيطبع كشف حساب حقيقي (٨٠ مم) بكود التطبيق نفسه عشان يبان باج الياء
// المنفصلة قبل/بعد:
//
//   flutter test test/manual/statement_yaa_render_manual.dart
//
// الـPDF بينزل في /downloads/yaa_<label>.pdf.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/money/money.dart';
import 'package:hesabi/features/pos/data/services/pdf_receipt_builder.dart';
import 'package:hesabi/features/sales/data/services/pdf_statement_builder.dart';
import 'package:hesabi/features/sales/domain/entities/customer_statement.dart';
import 'package:hesabi/features/sales/domain/entities/sale_entities.dart';

const String _label = String.fromEnvironment('YAA_LABEL', defaultValue: 'after');

final DateTime _day = DateTime(2026, 12, 25);

void main() {
  test('كشف حساب ٨٠ مم — الياء المنفصلة', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final Customer customer = Customer(
      id: 'c1',
      companyId: 'co1',
      name: 'شاي العروسة',
      balance: 0,
      isActive: true,
      createdAt: _day,
      updatedAt: _day,
      phone: '01000000000',
    );

    final List<CustomerStatementEntry> entries = <CustomerStatementEntry>[
      CustomerStatementEntry(
        id: 'e1',
        type: StatementEntryType.sale,
        date: _day,
        debit: 240,
        credit: 0,
        reference: 'أرز مصري 5 كيلو',
      ),
      CustomerStatementEntry(
        id: 'e2',
        type: StatementEntryType.sale,
        date: _day,
        debit: 180,
        credit: 0,
        reference: 'شاي العروسة 250 جم',
      ),
      CustomerStatementEntry(
        id: 'e3',
        type: StatementEntryType.payment,
        date: _day,
        debit: 0,
        credit: 100,
        reference: 'وادي النيل',
      ),
    ];

    final CustomerStatement statement = CustomerStatement(
      customer: customer,
      entries: entries,
      openingBalance: 0,
      closingBalance: Money.fromDouble(320),
      generatedAt: _day,
    );

    final Uint8List pdf = await PdfStatementBuilder.build(
      statement: statement,
      size: ReceiptPaperSize.mm80,
      companyName: 'سوبر ماركت الأمانة',
      branchName: 'الفرع الرئيسي',
    );

    final File out = File('/downloads/yaa_$_label.pdf');
    await out.writeAsBytes(pdf);
    expect(await out.length(), greaterThan(1000));
  });
}
