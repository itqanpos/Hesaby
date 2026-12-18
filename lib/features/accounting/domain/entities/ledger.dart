// lib/features/accounting/domain/entities/ledger.dart

import 'package:equatable/equatable.dart';

import '../../../../core/money/money.dart';
import 'gl_account.dart';
import 'journal_entry.dart';

/// سطر في دفتر الأستاذ: حركة واحدة على الحساب.
class LedgerRow extends Equatable {
  const LedgerRow({
    required this.date,
    required this.entryNo,
    required this.sourceType,
    required this.debit,
    required this.credit,
    required this.running,
    this.memo,
  });

  final DateTime date;
  final int entryNo;
  final String sourceType;
  final String? memo;
  final Money debit;
  final Money credit;

  /// الرصيد الجاري **باتجاه طبيعة الحساب**: في حساب مدين بيزيد بالمدين،
  /// وفي حساب دائن بيزيد بالدائن. مش الرصيد الرياضي (مدين − دائن).
  final Money running;

  @override
  List<Object?> get props =>
      <Object?>[date, entryNo, sourceType, memo, debit, credit, running];
}

/// دفتر أستاذ حساب واحد في مدى تاريخي.
class Ledger extends Equatable {
  const Ledger({
    required this.rows,
    required this.totalDebit,
    required this.totalCredit,
    required this.closing,
    required this.normalSide,
    this.opening = Money.zero,
  });

  final List<LedgerRow> rows;
  final Money totalDebit;
  final Money totalCredit;

  /// رصيد آخر الفترة باتجاه الطبيعة. صفر لو مفيش حركة.
  final Money closing;

  /// رصيد الحساب قبل أول يوم في الفترة، باتجاه الطبيعة كمان.
  final Money opening;

  final GlNormalSide normalSide;

  bool get isEmpty => rows.isEmpty;

  @override
  List<Object?> get props =>
      <Object?>[rows, totalDebit, totalCredit, closing, normalSide, opening];
}

/// يبني دفتر الأستاذ من القيود وسطورها.
///
/// الرصيد الجاري محسوب من أول حركة في الفترة (مش من رصيد افتتاحي)، وبترتيب
/// التاريخ ثم رقم القيد — عشان الترتيب مايتغيّرش لو القيود رجعت مش مرتبة.
Ledger buildLedger({
  required List<JournalEntryRow> entries,
  required Map<String, List<JournalEntryLine>> lines,
  required String accountCode,
  required GlNormalSide normalSide,
}) {
  final List<JournalEntryRow> ordered = <JournalEntryRow>[...entries]
    ..sort((JournalEntryRow a, JournalEntryRow b) {
      final int byDate = a.entryDate.compareTo(b.entryDate);
      return byDate != 0 ? byDate : a.entryNo.compareTo(b.entryNo);
    });

  final List<LedgerRow> rows = <LedgerRow>[];
  Money running = Money.zero;
  Money totalDebit = Money.zero;
  Money totalCredit = Money.zero;

  for (final JournalEntryRow entry in ordered) {
    for (final JournalEntryLine line
        in lines[entry.id] ?? const <JournalEntryLine>[]) {
      if (line.accountCode != accountCode) {
        continue;
      }
      // الطبيعة هي اللي بتحدد اتجاه الرصيد: حساب دائن بيزيد بالدائن.
      final Money delta = normalSide == GlNormalSide.debit
          ? line.debit - line.credit
          : line.credit - line.debit;
      running += delta;
      totalDebit += line.debit;
      totalCredit += line.credit;
      rows.add(
        LedgerRow(
          date: entry.entryDate,
          entryNo: entry.entryNo,
          sourceType: entry.sourceType,
          memo: line.memo ?? entry.memo,
          debit: line.debit,
          credit: line.credit,
          running: running,
        ),
      );
    }
  }

  return Ledger(
    rows: rows,
    totalDebit: totalDebit,
    totalCredit: totalCredit,
    closing: running,
    normalSide: normalSide,
  );
}

/// يبني الدفتر من صفوف RPC `gl_account_ledger` — الحساب كله على السيرفر.
Ledger ledgerFromRows(List<Map<String, dynamic>> rows) {
  if (rows.isEmpty) {
    return const Ledger(
      rows: <LedgerRow>[],
      totalDebit: Money.zero,
      totalCredit: Money.zero,
      closing: Money.zero,
      normalSide: GlNormalSide.debit,
    );
  }

  Money money(Object? value) =>
      Money.fromDouble((value as num?)?.toDouble() ?? 0);

  final List<LedgerRow> built = <LedgerRow>[];
  Money totalDebit = Money.zero;
  Money totalCredit = Money.zero;
  Money running = Money.zero;
  Money opening = Money.zero;
  GlNormalSide side = GlNormalSide.debit;

  for (final Map<String, dynamic> row in rows) {
    final Money debit = money(row['debit']);
    final Money credit = money(row['credit']);
    running = money(row['running']);
    opening = money(row['opening_balance']);
    if ((row['normal_side'] as String?) == 'credit') {
      side = GlNormalSide.credit;
    }
    totalDebit += debit;
    totalCredit += credit;
    built.add(
      LedgerRow(
        date: DateTime.tryParse('${row['entry_date']}') ?? DateTime.now(),
        entryNo: (row['entry_no'] as num?)?.toInt() ?? 0,
        sourceType: row['source_type'] as String? ?? 'manual',
        memo: row['memo'] as String?,
        debit: debit,
        credit: credit,
        running: running,
      ),
    );
  }

  return Ledger(
    rows: built,
    totalDebit: totalDebit,
    totalCredit: totalCredit,
    closing: running,
    normalSide: side,
    opening: opening,
  );
}
