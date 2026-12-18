// lib/features/accounting/domain/entities/journal_entry.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/money/money.dart';
import 'gl_account.dart' show asJsonMap;

/// One side of one account in a journal entry that is being built.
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

  /// The payload `gl_post_manual_entry` takes.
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
  List<Object?> get props =>
      <Object?>[entryDate, sourceType, sourceId, memo, lines];
}

/// Arabic label for the document an entry came from.
String glSourceLabel(String sourceType) {
  switch (sourceType) {
    case 'sale':
      return 'فاتورة بيع';
    case 'sale_return':
      return 'مرتجع بيع';
    case 'purchase':
      return 'فاتورة شراء';
    case 'purchase_return':
      return 'مرتجع شراء';
    case 'customer_payment':
      return 'دفعة عميل';
    case 'supplier_payment':
      return 'دفعة مورد';
    case 'expense':
      return 'مصروف';
    case 'payroll':
      return 'راتب';
    case 'stock_adjustment':
      return 'تسوية مخزون';
    case 'opening':
      return 'رصيد افتتاحي';
    case 'manual':
      return 'قيد يدوي';
    case 'cash_manual':
      return 'حركة خزنة يدوية';
    case 'custody_transfer':
      return 'عهدة موظف';
    case 'shift_opening':
      return 'رصيد افتتاحي للوردية';
    case 'shift_close':
      return 'إغلاق وردية';
    case 'payment':
      return 'دفعة';
    case 'return':
      return 'مرتجع';
    case 'salary':
      return 'راتب';
    case 'advance':
      return 'سلفة';
    default:
      // أي نوع جديد مش متعرّف: بنعرضه زي ما هو بدل ما نرمي.
      return sourceType;
  }
}

/// A posted entry as the journal lists it (`gl_journal_entries`).
@immutable
class JournalEntryRow extends Equatable {
  const JournalEntryRow({
    required this.id,
    required this.entryNo,
    required this.entryDate,
    required this.sourceType,
    required this.status,
    this.memo,
    this.isReversal = false,
    this.debitTotal = Money.zero,
    this.creditTotal = Money.zero,
  });

  factory JournalEntryRow.fromJson(Map<String, dynamic> json) {
    final String rawDate = json['entry_date'] as String? ?? '';
    return JournalEntryRow(
      id: json['id'] as String? ?? '',
      entryNo: (json['entry_no'] as num?)?.toInt() ?? 0,
      entryDate: DateTime.tryParse(rawDate) ?? DateTime.now(),
      sourceType: json['source_type'] as String? ?? 'manual',
      status: json['status'] as String? ?? 'posted',
      memo: json['memo'] as String?,
      isReversal: json['reversal_of'] != null,
    );
  }

  final String id;
  final int entryNo;
  final DateTime entryDate;
  final String sourceType;
  final String status;
  final String? memo;

  /// True when this entry reverses another one.
  final bool isReversal;

  /// Filled in by the journal once the entry's lines are read.
  final Money debitTotal;
  final Money creditTotal;

  JournalEntryRow withTotals({required Money debit, required Money credit}) =>
      JournalEntryRow(
        id: id,
        entryNo: entryNo,
        entryDate: entryDate,
        sourceType: sourceType,
        status: status,
        memo: memo,
        isReversal: isReversal,
        debitTotal: debit,
        creditTotal: credit,
      );

  @override
  List<Object?> get props => <Object?>[
        id, entryNo, entryDate, sourceType, status, memo, isReversal,
        debitTotal, creditTotal,
      ];
}

/// One posted line (`gl_journal_lines` joined to its account).
@immutable
class JournalEntryLine extends Equatable {
  const JournalEntryLine({
    required this.entryId,
    required this.accountCode,
    required this.accountName,
    this.debit = Money.zero,
    this.credit = Money.zero,
    this.memo,
    this.partyType,
  });

  factory JournalEntryLine.fromJson(Map<String, dynamic> json) {
    final Map<String, dynamic>? account = asJsonMap(json['account']);
    return JournalEntryLine(
      entryId: json['entry_id'] as String? ?? '',
      accountCode: account == null ? '' : account['code'] as String? ?? '',
      accountName: account == null ? '' : account['name'] as String? ?? '',
      debit: Money.fromDouble((json['debit'] as num?)?.toDouble() ?? 0),
      credit: Money.fromDouble((json['credit'] as num?)?.toDouble() ?? 0),
      memo: json['memo'] as String?,
      partyType: json['party_type'] as String?,
    );
  }

  final String entryId;
  final String accountCode;
  final String accountName;
  final Money debit;
  final Money credit;
  final String? memo;
  final String? partyType;

  @override
  List<Object?> get props =>
      <Object?>[entryId, accountCode, debit, credit, memo, partyType];
}
