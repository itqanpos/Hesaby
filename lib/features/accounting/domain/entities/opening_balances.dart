// lib/features/accounting/domain/entities/opening_balances.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/money/money.dart';

/// The opening entry of a company, as `gl_opening_balances` returns it.
@immutable
class OpeningBalances extends Equatable {
  const OpeningBalances({
    required this.entryId,
    required this.entryNo,
    required this.entryDate,
    required this.debitTotal,
    required this.creditTotal,
  });

  factory OpeningBalances.fromJson(Map<String, dynamic> json) =>
      OpeningBalances(
        entryId: json['entry_id'] as String? ?? '',
        entryNo: (json['entry_no'] as num?)?.toInt() ?? 0,
        entryDate: DateTime.tryParse(json['entry_date'] as String? ?? '') ??
            DateTime.now(),
        debitTotal:
            Money.fromDouble((json['debit_total'] as num?)?.toDouble() ?? 0),
        creditTotal:
            Money.fromDouble((json['credit_total'] as num?)?.toDouble() ?? 0),
      );

  final String entryId;
  final int entryNo;
  final DateTime entryDate;
  final Money debitTotal;
  final Money creditTotal;

  @override
  List<Object?> get props =>
      <Object?>[entryId, entryNo, entryDate, debitTotal, creditTotal];
}

/// سطر في القيد الافتتاحي المرحّل.
///
/// `gl_opening_balances` بترجّع الإجماليين بس، فالسطور بتيجي من
/// `gl_opening_lines`. من غيرها الشاشة بتقول «مرحّل» من غير ما تعرض الأرقام
/// اللي المستخدم عايز يشوفها.
class OpeningLine extends Equatable {
  const OpeningLine({
    required this.lineNo,
    required this.accountCode,
    required this.accountName,
    required this.debit,
    required this.credit,
  });

  factory OpeningLine.fromJson(Map<String, dynamic> map) => OpeningLine(
        lineNo: (map['line_no'] as num?)?.toInt() ?? 0,
        accountCode: (map['account_code'] as String?) ?? '',
        accountName: (map['account_name'] as String?) ?? '',
        debit: (map['debit'] as num?)?.toDouble() ?? 0,
        credit: (map['credit'] as num?)?.toDouble() ?? 0,
      );

  final int lineNo;
  final String accountCode;
  final String accountName;
  final double debit;
  final double credit;

  @override
  List<Object?> get props =>
      <Object?>[lineNo, accountCode, accountName, debit, credit];
}
