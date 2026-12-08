// test/features/sales/statement_print_label_test.dart
//
// The movement column of the printed statement (A4 and 80mm) must carry the
// invoice number, the same way the payment row already does. A sale row used
// to print «فاتورة بيع» on its own because the invoice number lives in
// `reference`, which neither layout printed.

import 'package:flutter_test/flutter_test.dart';
import 'package:hesabi/features/sales/data/services/pdf_statement_builder.dart';
import 'package:hesabi/features/sales/domain/entities/customer_statement.dart';

CustomerStatementEntry _entry({
  String type = StatementEntryType.sale,
  String? description,
  String? reference,
}) {
  return CustomerStatementEntry(
    id: 'entry-1',
    type: type,
    date: DateTime.utc(2026, 12, 7, 10, 30),
    debit: 100,
    credit: 0,
    description: description,
    reference: reference,
  );
}

void main() {
  group('printed movement label', () {
    test('a sale row carries its invoice number', () {
      expect(
        PdfStatementBuilder.entryLabel(
          _entry(description: 'فاتورة بيع', reference: 'INV-2026-0007'),
        ),
        'فاتورة بيع INV-2026-0007',
      );
    });

    test('a cancelled sale keeps its wording and its invoice number', () {
      expect(
        PdfStatementBuilder.entryLabel(
          _entry(description: 'إلغاء فاتورة بيع', reference: 'INV-2026-0007'),
        ),
        'إلغاء فاتورة بيع INV-2026-0007',
      );
    });

    test('a payment row that already names the invoice is not doubled', () {
      expect(
        PdfStatementBuilder.entryLabel(
          _entry(
            type: StatementEntryType.payment,
            description: 'دفعة — سداد فاتورة INV-2026-0007 · نقدي',
            reference: 'INV-2026-0007',
          ),
        ),
        'دفعة — سداد فاتورة INV-2026-0007 · نقدي',
      );
    });

    test('an entry without a description falls back to its type label', () {
      expect(
        PdfStatementBuilder.entryLabel(
          _entry(description: null, reference: 'INV-2026-0008'),
        ),
        'فاتورة بيع INV-2026-0008',
      );
    });

    test('an entry without a reference keeps its description as it is', () {
      expect(
        PdfStatementBuilder.entryLabel(
          _entry(description: 'تسوية رصيد', reference: null),
        ),
        'تسوية رصيد',
      );
    });
  });
}
