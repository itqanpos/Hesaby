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

  test('الرصيد المعكوس بيترحّل في الجهة المقابلة مش بيتشال', () {
    // الحالة المختلطة: عميل مدين + عميل داين (دفع زيادة) + مورد علينا +
    // مورد دفعنا له زيادة. الأرقام مستقلة عن الكود:
    //   مدين: مخزون 5000 + نقدية 12000 + عملاء مدينين 3000 + مورد مدين 150
    //   دائن: عملاء دائنين 986 + موردون 2000
    //   رأس المال = (الأصول) 5000+12000+3000−986 = 19014 ناقص (الالتزامات)
    //               2000−150 = 1850  ←  17164
    final OpeningSuggestion s = suggestOpeningBalances(
      stockValue: 5000,
      cashTotal: 12000,
      receivables: 3000,
      customerCredits: 986,
      payables: 2000,
      supplierDebits: 150,
      accountCodes: _chart,
    );

    expect(s.warnings, isEmpty, reason: 'مفيش رقم سالب بيترحّل، فمفيش تحذير');

    // 1201 فيه الاتجاهين: مدين بالمدينين ودائن باللي دفعوا زيادة.
    final List<OpeningSuggestionLine> recv = s.lines
        .where((OpeningSuggestionLine l) => l.code == OpeningAccounts.receivables)
        .toList();
    expect(recv.length, 2);
    expect(recv.firstWhere((OpeningSuggestionLine l) => l.isDebit).debit, 3000);
    expect(recv.firstWhere((OpeningSuggestionLine l) => !l.isDebit).credit, 986);

    // 2201 نفس الحكاية: موردون علينا، ومورد دفعنا له زيادة (مدين).
    final List<OpeningSuggestionLine> pay = s.lines
        .where((OpeningSuggestionLine l) => l.code == OpeningAccounts.payables)
        .toList();
    expect(pay.length, 2);
    expect(pay.firstWhere((OpeningSuggestionLine l) => !l.isDebit).credit, 2000);
    expect(pay.firstWhere((OpeningSuggestionLine l) => l.isDebit).debit, 150);

    // رأس المال: 17164 دائن — والفرق مش بيشيل الـ986 ولا الـ150.
    final OpeningSuggestionLine capital = s.lines
        .firstWhere((OpeningSuggestionLine l) => l.code == OpeningAccounts.capital);
    expect(capital.credit, 17164);
    expect(capital.debit, 0);

    // القيد متوازن، والإجماليات مطابقة للحساب المستقل.
    expect(s.debitTotal, 20150);
    expect(s.creditTotal, 20150);
    expect(s.debitTotal, s.creditTotal);

    // والمستخدم بيعرف إن ده مش خطأ: سطرين معلومات مش تحذير.
    expect(s.notes.length, 2);
    expect(s.notes.join(' '), contains('986.00'));
    expect(s.notes.join(' '), contains('150.00'));
  });

  test('النقدية السالبة لسه حارس: تحذير ومش بتتحسب', () {
    final OpeningSuggestion s = suggestOpeningBalances(
      stockValue: 1000,
      cashTotal: -250,
      receivables: 0,
      payables: 0,
      accountCodes: _chart,
    );
    expect(
      s.lines.any((OpeningSuggestionLine l) => l.code == OpeningAccounts.cash),
      isFalse,
      reason: 'نقدية سالبة اترحلت',
    );
    expect(s.warnings.join(' '), contains('النقدية'));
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
