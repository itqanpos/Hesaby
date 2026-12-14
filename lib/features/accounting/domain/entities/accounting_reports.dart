// lib/features/accounting/domain/entities/accounting_reports.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/money/money.dart';
import 'gl_account.dart';

Money _money(Object? raw) => Money.fromDouble((raw as num?)?.toDouble() ?? 0);

/// One line of ميزان المراجعة (`gl_trial_balance`).
@immutable
class TrialBalanceRow extends Equatable {
  const TrialBalanceRow({
    required this.code,
    required this.name,
    required this.kind,
    required this.openingDebit,
    required this.openingCredit,
    required this.periodDebit,
    required this.periodCredit,
    required this.closingDebit,
    required this.closingCredit,
  });

  factory TrialBalanceRow.fromJson(Map<String, dynamic> json) =>
      TrialBalanceRow(
        code: json['code'] as String? ?? '',
        name: json['name'] as String? ?? '',
        kind: GlAccount.kindFromDb(json['kind'] as String?),
        openingDebit: _money(json['opening_debit']),
        openingCredit: _money(json['opening_credit']),
        periodDebit: _money(json['period_debit']),
        periodCredit: _money(json['period_credit']),
        closingDebit: _money(json['closing_debit']),
        closingCredit: _money(json['closing_credit']),
      );

  final String code;
  final String name;
  final GlAccountKind kind;
  final Money openingDebit;
  final Money openingCredit;
  final Money periodDebit;
  final Money periodCredit;
  final Money closingDebit;
  final Money closingCredit;

  bool get isEmpty =>
      openingDebit.isZero &&
      openingCredit.isZero &&
      periodDebit.isZero &&
      periodCredit.isZero &&
      closingDebit.isZero &&
      closingCredit.isZero;

  @override
  List<Object?> get props => <Object?>[
        code,
        openingDebit,
        openingCredit,
        periodDebit,
        periodCredit,
        closingDebit,
        closingCredit,
      ];
}

/// ميزان المراجعة كامل، بمجاميعه.
@immutable
class TrialBalance extends Equatable {
  const TrialBalance({required this.rows, required this.hideEmpty});

  factory TrialBalance.fromRows(
    List<TrialBalanceRow> rows, {
    bool hideEmpty = true,
  }) =>
      TrialBalance(rows: rows, hideEmpty: hideEmpty);

  final List<TrialBalanceRow> rows;
  final bool hideEmpty;

  List<TrialBalanceRow> get visibleRows =>
      hideEmpty ? rows.where((TrialBalanceRow r) => !r.isEmpty).toList() : rows;

  Money get totalOpeningDebit => _sum(
      visibleRows.map((TrialBalanceRow r) => r.openingDebit));
  Money get totalOpeningCredit => _sum(
      visibleRows.map((TrialBalanceRow r) => r.openingCredit));
  Money get totalPeriodDebit => _sum(
      visibleRows.map((TrialBalanceRow r) => r.periodDebit));
  Money get totalPeriodCredit => _sum(
      visibleRows.map((TrialBalanceRow r) => r.periodCredit));
  Money get totalClosingDebit => _sum(
      visibleRows.map((TrialBalanceRow r) => r.closingDebit));
  Money get totalClosingCredit => _sum(
      visibleRows.map((TrialBalanceRow r) => r.closingCredit));

  bool get isBalanced =>
      totalClosingDebit == totalClosingCredit &&
      totalPeriodDebit == totalPeriodCredit;

  static Money _sum(Iterable<Money> values) =>
      values.fold(Money.zero, (Money a, Money b) => a + b);

  @override
  List<Object?> get props => <Object?>[rows, hideEmpty];
}

/// Where a row sits on the balance sheet.
enum BalanceSection { asset, liability, equity }

BalanceSection balanceSectionFromDb(String? raw) {
  switch (raw) {
    case 'liability':
      return BalanceSection.liability;
    case 'equity':
      return BalanceSection.equity;
    default:
      return BalanceSection.asset;
  }
}

String balanceSectionLabel(BalanceSection section) {
  switch (section) {
    case BalanceSection.asset:
      return 'الأصول';
    case BalanceSection.liability:
      return 'الخصوم';
    case BalanceSection.equity:
      return 'حقوق الملكية';
  }
}

/// One line of الميزانية (`gl_balance_sheet`).
@immutable
class BalanceSheetRow extends Equatable {
  const BalanceSheetRow({
    required this.section,
    required this.code,
    required this.name,
    required this.amount,
  });

  factory BalanceSheetRow.fromJson(Map<String, dynamic> json) =>
      BalanceSheetRow(
        section: balanceSectionFromDb(json['section'] as String?),
        code: json['code'] as String? ?? '',
        name: json['name'] as String? ?? '',
        amount: _money(json['amount']),
      );

  final BalanceSection section;
  final String code;
  final String name;
  final Money amount;

  @override
  List<Object?> get props => <Object?>[section, code, name, amount];
}

/// الميزانية: الأصول في مواجهة الخصوم وحقوق الملكية.
@immutable
class BalanceSheet extends Equatable {
  const BalanceSheet({required this.rows, required this.asOf});

  final List<BalanceSheetRow> rows;
  final DateTime asOf;

  List<BalanceSheetRow> of(BalanceSection section) =>
      rows.where((BalanceSheetRow r) => r.section == section).toList();

  Money totalOf(BalanceSection section) =>
      of(section).fold(Money.zero, (Money a, BalanceSheetRow r) => a + r.amount);

  Money get totalAssets => totalOf(BalanceSection.asset);
  Money get totalLiabilities => totalOf(BalanceSection.liability);
  Money get totalEquity => totalOf(BalanceSection.equity);

  /// The amount by which the two sides disagree. Zero on a sound ledger; the
  /// page shows it in red instead of hiding it when it is not.
  Money get imbalance =>
      totalAssets - (totalLiabilities + totalEquity);

  bool get isBalanced => imbalance.isZero;

  @override
  List<Object?> get props => <Object?>[rows, asOf];
}

/// قائمة الدخل للفترة (`gl_income_statement`).
@immutable
class IncomeStatementRow extends Equatable {
  const IncomeStatementRow({
    required this.code,
    required this.name,
    required this.isRevenue,
    required this.amount,
  });

  factory IncomeStatementRow.fromJson(Map<String, dynamic> json) =>
      IncomeStatementRow(
        code: json['code'] as String? ?? '',
        name: json['name'] as String? ?? '',
        isRevenue: (json['kind'] as String?) == 'revenue',
        amount: _money(json['amount']),
      );

  final String code;
  final String name;
  final bool isRevenue;
  final Money amount;

  @override
  List<Object?> get props => <Object?>[code, name, isRevenue, amount];
}

@immutable
class IncomeStatement extends Equatable {
  const IncomeStatement({required this.rows});

  final List<IncomeStatementRow> rows;

  Money get totalRevenue => rows
      .where((IncomeStatementRow r) => r.isRevenue)
      .fold(Money.zero, (Money a, IncomeStatementRow r) => a + r.amount);

  Money get totalExpense => rows
      .where((IncomeStatementRow r) => !r.isRevenue)
      .fold(Money.zero, (Money a, IncomeStatementRow r) => a + r.amount);

  Money get profit => totalRevenue - totalExpense;

  @override
  List<Object?> get props => <Object?>[rows];
}
