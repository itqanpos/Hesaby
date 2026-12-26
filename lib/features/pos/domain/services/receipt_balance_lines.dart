// lib/features/pos/domain/services/receipt_balance_lines.dart
//
// سطور الرصيد على الإيصال: «الرصيد السابق» و«المطلوب».
//
// الاتنين كانوا بيطبعوا رقم مجرّد من غير اتجاه، والاتنين بيتحسبوا في مكانين
// (ESC/POS للطابعة الحرارية، وPDF للورق) — فأي إصلاح لازم يكون في دالة واحدة
// يستخدمها الاتنين، وإلا الورقتين يقولوا حاجتين مختلفتين.

import '../../../../l10n/app_localizations.dart';

/// سطر مبلغ على الإيصال: العنوان + النص المنسّق للمبلغ.
class ReceiptMoneyLine {
  const ReceiptMoneyLine({required this.label, required this.amount});

  final String label;
  final String amount;
}

/// «الرصيد السابق» باتجاهه.
///
/// كان بيطبع `abs()` تحت «الرصيد السابق» وبس: عميل له عندنا ٤ جنيه، الإيصال
/// يقول «الرصيد السابق 4.00» جنب إجمالي 606 ومطلوب 602 — القارئ يفهم إن الـ٤
/// اتخصمت من الفاتورة، والورقة مش بتقول الاتجاه. دلوقتي زي «الرصيد الجديد»
/// بالحرف: موجب = عليه، سالب = له عندنا، صفر = مفيش سطر.
ReceiptMoneyLine? receiptPreviousBalanceLine(
  double? previous,
  String Function(double) money,
) {
  final double value = previous ?? 0;
  if (value == 0) return null;
  if (value > 0) {
    return ReceiptMoneyLine(
      label: L10n.current.previousBalance,
      amount: money(value),
    );
  }
  return ReceiptMoneyLine(
    label: L10n.current.previousBalanceInHisFavour,
    amount: money(value.abs()),
  );
}

/// «المطلوب» = إجمالي الفاتورة + الرصيد السابق.
///
/// لو رصيد العميل الدائن أكبر من الفاتورة، المطلوب رياضيًا بيطلع سالب. طباعة
/// «-94.00» على ورقة عميل غلط: المطلوب وقتها صفر، والباقي بيظهر في «الرصيد
/// الجديد (له عندنا)» اللي بيتطبع تحته.
ReceiptMoneyLine receiptDueLine(
  double total,
  double? previous,
  String Function(double) money,
) {
  final double owed = total + (previous ?? 0);
  return ReceiptMoneyLine(
    label: L10n.current.due,
    amount: money(owed < 0 ? 0 : owed),
  );
}
