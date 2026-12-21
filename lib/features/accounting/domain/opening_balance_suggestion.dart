// lib/features/accounting/domain/opening_balance_suggestion.dart

import 'package:equatable/equatable.dart';

/// بند مقترح في القيد الافتتاحي.
class OpeningSuggestionLine extends Equatable {
  const OpeningSuggestionLine({
    required this.code,
    required this.debit,
    required this.credit,
  });

  final String code;
  final double debit;
  final double credit;

  double get amount => debit > 0 ? debit : credit;
  bool get isDebit => debit > 0;

  @override
  List<Object?> get props => <Object?>[code, debit, credit];
}

/// نتيجة «احسب من الوضع الحالي».
///
/// دي **معاينة** بس: الصفحة بتحط الأرقام في الخانات، والمستخدم بيراجع ويعدّل
/// وبعدين بيرحّل بنفسه. مفيش ترحيل أوتوماتيك من هنا.
class OpeningSuggestion extends Equatable {
  const OpeningSuggestion({
    required this.lines,
    required this.warnings,
    this.notes = const <String>[],
  });

  final List<OpeningSuggestionLine> lines;

  /// حالات مستحيلة أو ناقصة: رصيد سالب، حساب مش موجود في الدليل، مفيش أرصدة.
  /// البند المرفوض بيتشال من [lines] عشان مايترحّلش.
  final List<String> warnings;

  /// سطور معلوماتية: مش خطأ، بس المستخدم لازم يعرفها — زي عميل رصيده
  /// دائن (دفع زيادة) اترحّل في الجهة المقابلة. بتتعرض بلون محايد مش أحمر.
  final List<String> notes;

  double get debitTotal =>
      lines.fold(0, (double sum, OpeningSuggestionLine l) => sum + l.debit);

  double get creditTotal =>
      lines.fold(0, (double sum, OpeningSuggestionLine l) => sum + l.credit);

  bool get isEmpty => lines.isEmpty;

  @override
  List<Object?> get props => <Object?>[lines, warnings, notes];
}

/// أكواد دليل الحسابات اللي البنود بتقع عليها (نفس دليل التطبيق).
abstract final class OpeningAccounts {
  static const String cash = '1101';
  static const String receivables = '1201';
  static const String stock = '1301';
  static const String payables = '2201';
  static const String capital = '3101';
}

/// بيبني بنود القيد الافتتاحي من وضع الشركة الحالي.
///
/// - المخزون بقيمة الكمية × متوسط التكلفة، النقد من أرصدة الحسابات النقدية،
///   العملاء المدينة (مدين)، الموردون الدائنون (دائن).
/// - الأرصدة المعكوسة بتترحّل في الجهة المقابلة بدل ما تتشال: عميل رصيده
///   دائن (دفع زيادة) = التزام علينا ناحيته، فبيتكتب **دائن** على 1201
///   (contra)، ومورد رصيده مدين بيتكتب **مدين** على 2201. شيلها كان بيحوّل
///   المبلغ لرأس المال، فرأس المال يطلع بالزيادة والالتزامات ناقصة.
/// - الفرق كله بيروح على رأس المال [OpeningAccounts.capital] عشان القيد
///   يتوازن — نفس الاقتراح اللي الشاشة بتقوله للمستخدم.
/// - أي رقم سالب (نقدية سالبة مثلًا) أو حساب مش موجود في الدليل بيتشال من
///   البنود وبينزل في [OpeningSuggestion.warnings]، فمستحيل يترحّل بالغلط.
OpeningSuggestion suggestOpeningBalances({
  required double stockValue,
  required double cashTotal,
  required double receivables,
  required double payables,
  double customerCredits = 0,
  double supplierDebits = 0,
  required Set<String> accountCodes,
}) {
  final List<OpeningSuggestionLine> lines = <OpeningSuggestionLine>[];
  final List<String> warnings = <String>[];
  final List<String> notes = <String>[];

  void addDebit(String code, double amount, String label) {
    if (amount == 0) return;
    if (amount < 0) {
      warnings.add('$label سالب (${amount.toStringAsFixed(2)}) — '
          'مش هيتحسب. صحّح الرقم أو أدخله يدوي.');
      return;
    }
    if (!accountCodes.contains(code)) {
      warnings.add('مفيش حساب $code ($label) في دليل الحسابات — البند اتشال.');
      return;
    }
    lines.add(OpeningSuggestionLine(code: code, debit: amount, credit: 0));
  }

  void addCredit(String code, double amount, String label) {
    if (amount == 0) return;
    if (amount < 0) {
      warnings.add('$label سالب (${amount.toStringAsFixed(2)}) — '
          'مش هيتحسب. صحّح الرقم أو أدخله يدوي.');
      return;
    }
    if (!accountCodes.contains(code)) {
      warnings.add('مفيش حساب $code ($label) في دليل الحسابات — البند اتشال.');
      return;
    }
    lines.add(OpeningSuggestionLine(code: code, debit: 0, credit: amount));
  }

  addDebit(OpeningAccounts.stock, stockValue, 'قيمة المخزون');
  addDebit(OpeningAccounts.cash, cashTotal, 'النقدية');
  addDebit(OpeningAccounts.receivables, receivables, 'أرصدة العملاء');
  addCredit(OpeningAccounts.receivables, customerCredits, 'أرصدة عملاء دائنة');
  addCredit(OpeningAccounts.payables, payables, 'أرصدة الموردين');
  addDebit(OpeningAccounts.payables, supplierDebits, 'أرصدة موردين مدينة');

  if (customerCredits > 0) {
    notes.add('في عملاء رصيدهم دائن (دفعوا زيادة) '
        '${customerCredits.toStringAsFixed(2)} — اترحّل في الجهة المقابلة '
        'كالتزام علينا، مش رأس مال.');
  }
  if (supplierDebits > 0) {
    notes.add('في موردين رصيدهم مدين (دفعنا زيادة) '
        '${supplierDebits.toStringAsFixed(2)} — اترحّل في الجهة المقابلة '
        'كحق لنا عندهم.');
  }

  final double debit = lines.fold(
      0, (double sum, OpeningSuggestionLine l) => sum + l.debit);
  final double credit = lines.fold(
      0, (double sum, OpeningSuggestionLine l) => sum + l.credit);
  final double diff = debit - credit;

  if (diff != 0) {
    if (!accountCodes.contains(OpeningAccounts.capital)) {
      warnings.add('مفيش حساب ${OpeningAccounts.capital} (رأس المال) '
          'عشان يستقبل الفرق — القيد مش هيتوازن.');
    } else if (diff > 0) {
      lines.add(OpeningSuggestionLine(
          code: OpeningAccounts.capital, debit: 0, credit: diff));
    } else {
      lines.add(OpeningSuggestionLine(
          code: OpeningAccounts.capital, debit: -diff, credit: 0));
    }
  }

  if (lines.isEmpty) {
    warnings.add('مفيش أرصدة حالية تتولّد منها بنود — أدخلها يدوي.');
  }

  return OpeningSuggestion(lines: lines, warnings: warnings, notes: notes);
}
