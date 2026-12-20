// «احسب من الوضع الحالي» في الأرصدة الافتتاحية: البنود لازم تتوازن، الفرق
// على رأس المال، وأي حالة مستحيلة تظهر تحذير ومتترحّلش.

import 'package:flutter_test/flutter_test.dart';

import 'package:hesabi/features/accounting/domain/opening_balance_suggestion.dart';

const Set<String> _chart = <String>{'1101', '1201', '1301', '2201', '3101'};

void main() {
  test('البنود بتتوازن والفرق بيروح على رأس المال', () {
    final OpeningSuggestion s = suggestOpeningBalances(
      stockValue: 128400,
      cashTotal: 45320,
      receivables: 12750,
      payables: 21600,
      accountCodes: _chart,
    );

    expect(s.warnings, isEmpty);
    expect(s.debitTotal, 186470);
    expect(s.creditTotal, 186470);
    expect(s.debitTotal, s.creditTotal);

    final OpeningSuggestionLine capital = s.lines
        .firstWhere((OpeningSuggestionLine l) => l.code == OpeningAccounts.capital);
    expect(capital.credit, 164870);
    expect(capital.debit, 0);
  });

  test('لو الدائنين أكتر، الفرق بيتحط مدين على رأس المال', () {
    final OpeningSuggestion s = suggestOpeningBalances(
      stockValue: 0,
      cashTotal: 0,
      receivables: 0,
      payables: 500,
      accountCodes: _chart,
    );
    final OpeningSuggestionLine capital = s.lines
        .firstWhere((OpeningSuggestionLine l) => l.code == OpeningAccounts.capital);
    expect(capital.debit, 500);
    expect(s.debitTotal, s.creditTotal);
  });

  test('رصيد عميل سالب بيطلع تحذير ومش بيتحسب', () {
    final OpeningSuggestion s = suggestOpeningBalances(
      stockValue: 1000,
      cashTotal: 0,
      receivables: -250,
      payables: 0,
      accountCodes: _chart,
    );
    expect(
      s.lines.any((OpeningSuggestionLine l) => l.code == OpeningAccounts.receivables),
      isFalse,
      reason: 'بند سالب اترحّل',
    );
    expect(s.warnings.join(' '), contains('أرصدة العملاء'));
    expect(s.debitTotal, s.creditTotal);
  });

  test('حساب مش موجود في الدليل بيتشال بتحذير', () {
    final OpeningSuggestion s = suggestOpeningBalances(
      stockValue: 700,
      cashTotal: 300,
      receivables: 0,
      payables: 0,
      accountCodes: <String>{'1101', '3101'},
    );
    expect(
      s.lines.any((OpeningSuggestionLine l) => l.code == OpeningAccounts.stock),
      isFalse,
    );
    expect(s.warnings.join(' '), contains('1301'));
    expect(s.debitTotal, s.creditTotal);
  });

  test('مفيش أي أرصدة: تحذير ومفيش بنود', () {
    final OpeningSuggestion s = suggestOpeningBalances(
      stockValue: 0,
      cashTotal: 0,
      receivables: 0,
      payables: 0,
      accountCodes: _chart,
    );
    expect(s.isEmpty, isTrue);
    expect(s.warnings, isNotEmpty);
  });
}
