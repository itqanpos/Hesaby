import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/core/money/money.dart';
import 'package:hesabi/features/accounting/domain/entities/gl_account.dart';
import 'package:hesabi/features/accounting/domain/entities/journal_entry.dart';
import 'package:hesabi/features/accounting/domain/entities/ledger.dart';

Money _m(double value) => Money.fromDouble(value);

JournalEntryRow _entry(String id, int no, DateTime date) => JournalEntryRow(
      id: id,
      entryNo: no,
      entryDate: date,
      sourceType: 'sale',
      status: 'posted',
    );

JournalEntryLine _line(
  String entryId,
  String code, {
  double debit = 0,
  double credit = 0,
}) =>
    JournalEntryLine(
      entryId: entryId,
      accountCode: code,
      accountName: code,
      debit: _m(debit),
      credit: _m(credit),
    );

void main() {
  group('دفتر الأستاذ — الرصيد الجاري', () {
    test('حساب مدين: الرصيد بيزيد بالمدين ويقل بالدائن', () {
      final Ledger ledger = buildLedger(
        entries: <JournalEntryRow>[
          _entry('e1', 1, DateTime(2026, 12, 1)),
          _entry('e2', 2, DateTime(2026, 12, 2)),
        ],
        lines: <String, List<JournalEntryLine>>{
          'e1': <JournalEntryLine>[_line('e1', '1101', debit: 1000)],
          'e2': <JournalEntryLine>[_line('e2', '1101', credit: 400)],
        },
        accountCode: '1101',
        normalSide: GlNormalSide.debit,
      );

      expect(ledger.rows, hasLength(2));
      expect(ledger.rows[0].running, _m(1000));
      expect(ledger.rows[1].running, _m(600));
      expect(ledger.totalDebit, _m(1000));
      expect(ledger.totalCredit, _m(400));
      expect(ledger.closing, _m(600));
    });

    test('حساب دائن: الرصيد بيزيد بالدائن ويقل بالمدين', () {
      final Ledger ledger = buildLedger(
        entries: <JournalEntryRow>[
          _entry('e1', 1, DateTime(2026, 12, 1)),
          _entry('e2', 2, DateTime(2026, 12, 2)),
        ],
        lines: <String, List<JournalEntryLine>>{
          'e1': <JournalEntryLine>[_line('e1', '3101', credit: 5000)],
          'e2': <JournalEntryLine>[_line('e2', '3101', debit: 1500)],
        },
        accountCode: '3101',
        normalSide: GlNormalSide.credit,
      );

      expect(ledger.rows[0].running, _m(5000));
      expect(ledger.rows[1].running, _m(3500));
      expect(ledger.closing, _m(3500));
    });

    test('سطور حساب تاني مابتظهرش ومابتأثرش على الرصيد', () {
      final Ledger ledger = buildLedger(
        entries: <JournalEntryRow>[_entry('e1', 1, DateTime(2026, 12, 1))],
        lines: <String, List<JournalEntryLine>>{
          'e1': <JournalEntryLine>[
            _line('e1', '1101', debit: 300),
            _line('e1', '4101', credit: 300),
          ],
        },
        accountCode: '1101',
        normalSide: GlNormalSide.debit,
      );

      expect(ledger.rows, hasLength(1));
      expect(ledger.closing, _m(300));
    });

    test('الترتيب بالتاريخ ثم رقم القيد مهما كان ترتيب الدخل', () {
      final Ledger ledger = buildLedger(
        entries: <JournalEntryRow>[
          _entry('e2', 7, DateTime(2026, 12, 5)),
          _entry('e1', 3, DateTime(2026, 12, 5)),
          _entry('e0', 1, DateTime(2026, 12, 1)),
        ],
        lines: <String, List<JournalEntryLine>>{
          'e2': <JournalEntryLine>[_line('e2', '1101', debit: 1)],
          'e1': <JournalEntryLine>[_line('e1', '1101', debit: 2)],
          'e0': <JournalEntryLine>[_line('e0', '1101', debit: 4)],
        },
        accountCode: '1101',
        normalSide: GlNormalSide.debit,
      );

      expect(
        ledger.rows.map((LedgerRow r) => r.entryNo).toList(),
        <int>[1, 3, 7],
      );
      expect(ledger.closing, _m(7));
    });

    test('مفيش حركة: دفتر فاضي ورصيد صفر', () {
      final Ledger ledger = buildLedger(
        entries: <JournalEntryRow>[],
        lines: <String, List<JournalEntryLine>>{},
        accountCode: '1101',
        normalSide: GlNormalSide.debit,
      );

      expect(ledger.isEmpty, isTrue);
      expect(ledger.closing, Money.zero);
    });
  });
}
