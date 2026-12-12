// lib/features/accounting/domain/entities/journal_entry.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/money/money.dart';

/// One side of one account in a journal entry.
///
/// A line carries either a debit or a credit, never both and never zero: a
/// zero line or a two-sided line is always a mistake in the caller, and the
/// database refuses it (`gl_journal_lines_one_side`).
@immutable
class JournalLine extends Equatable {
  JournalLine({
    required this.accountCode,
    this.debit = Money.zero,
    this.credit = Money.zero,
    this.memo,
  }) : assert(
          (debit.units > 0 && credit.units == 0) ||
              (credit.units > 0 && debit.units == 0),
          'a journal line moves one side of one account',
        );

  final String accountCode;
  final Money debit;
  final Money credit;
  final String? memo;

  bool get isDebit => debit.units > 0;

  Map<String, Object?> toJson() => <String, Object?>{
        'account': accountCode,
        'debit': debit.toDouble(),
        'credit': credit.toDouble(),
        if (memo != null) 'memo': memo,
      };

  @override
  List<Object?> get props => <Object?>[accountCode, debit, credit, memo];
}

/// Thrown when an entry's debits and credits do not agree.
class JournalImbalanceException implements Exception {
  const JournalImbalanceException(this.debit, this.credit);

  final Money debit;
  final Money credit;

  @override
  String toString() =>
      'Journal entry does not balance: debit ${debit.toDouble()} '
      'vs credit ${credit.toDouble()}';
}

/// A journal entry that has not been written yet.
@immutable
class JournalEntryDraft extends Equatable {
  const JournalEntryDraft({
    required this.entryDate,
    required this.sourceType,
    required this.lines,
    this.sourceId,
    this.memo,
  });

  final DateTime entryDate;

  /// What produced the entry: `sale`, `sale_return`, `customer_payment`, ...
  /// Matches the `source_type` check on `gl_journal_entries`.
  final String sourceType;

  /// The document that produced it. The database posts one entry per source.
  final String? sourceId;

  final String? memo;
  final List<JournalLine> lines;

  Money get totalDebit =>
      lines.fold(Money.zero, (Money sum, JournalLine line) => sum + line.debit);

  Money get totalCredit =>
      lines.fold(Money.zero, (Money sum, JournalLine line) => sum + line.credit);

  bool get isBalanced => totalDebit == totalCredit;

  /// The payload `gl_post_entry` takes.
  List<Map<String, Object?>> toJsonLines() =>
      lines.map((JournalLine line) => line.toJson()).toList();

  /// Refuses an entry that cannot be posted, with the reason.
  void validate() {
    if (lines.isEmpty) {
      throw StateError('A journal entry needs at least one line.');
    }
    if (!isBalanced) {
      throw JournalImbalanceException(totalDebit, totalCredit);
    }
    if (totalDebit.units == 0) {
      throw StateError('A journal entry with no value is not posted.');
    }
  }

  @override
  List<Object?> get props => <Object?>[entryDate, sourceType, sourceId, memo, lines];
}
