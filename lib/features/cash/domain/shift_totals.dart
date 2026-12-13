// lib/features/cash/domain/shift_totals.dart

import 'entities/cash_entities.dart';

/// مجاميع درج الوردية من حركاتها.
///
/// معادلة واحدة للتطبيق كله: قايمة الورديات، وتقرير الوردية، وأي مكان بيسأل
/// «المتوقع كام». قبل كده كانت مكتوبة مرتين (واحدة في التقرير وواحدة في
/// مزوّد النقد المتاح) والاتنين مختلفين في تفاصيل، والقايمة مكانتش بتحسبها
/// أصلًا للوردية المفتوحة — فكانت بتعرض الافتتاحي على إنه «المتوقع»، والكاشير
/// يدخّل المعدود على أساسه، والفرق يطلع وهمي وقت الإقفال.
class ShiftTotals {
  const ShiftTotals({
    required this.cashIn,
    required this.cardIn,
    required this.cashOut,
    required this.returnsOut,
  });

  /// نقد داخل الدرج.
  final double cashIn;

  /// بطاقة داخل (مش في الدرج، للعرض بس).
  final double cardIn;

  /// نقد خارج من الدرج.
  final double cashOut;

  /// مرتجعات وإلغاءات نقدية (للعرض).
  final double returnsOut;

  /// صافي النقدي = كل حركات الدرج بإشاراتها.
  double get netCash => cashIn - cashOut;

  /// المتوقع = الافتتاحي + الصافي. الافتتاحي إقرار، مش حركة.
  double expectedFrom(double openingBalance) => openingBalance + netCash;
}

/// بيحسب مجاميع الدرج من حركات وردية واحدة.
ShiftTotals computeShiftTotals(List<CashTransaction> transactions) {
  double cashIn = 0;
  double cardIn = 0;
  double cashOut = 0;
  double returnsOut = 0;

  for (final CashTransaction tx in transactions) {
    // صفوف قديمة بس: الافتتاحي كان بيتكتب كحركة كاش. هو محسوب أصلًا في
    // openingBalance، فعدّه تاني بيضاعف الرصيد ويخلي الدرج ينزل تحت الصفر
    // من غير ما حد ياخد باله.
    if (tx.sourceType == 'shift_opening') continue;

    final bool isCash = tx.accountType == CashAccountType.cash;

    if (tx.direction == CashDirection.inFlow) {
      if (isCash) {
        cashIn += tx.amount;
      } else if (tx.accountType == CashAccountType.card) {
        cardIn += tx.amount;
      }
      continue;
    }

    if (isCash) cashOut += tx.amount;

    // المرتجعات والإلغاءات = الحركات اللي هي عكس حركة أو مصدرها مرتجع.
    final bool isReversal = (tx.notes?.trim() ?? '').startsWith('عكس الحركة');
    if (isReversal || tx.sourceType == 'sale_return') {
      returnsOut += tx.amount;
    }
  }

  return ShiftTotals(
    cashIn: cashIn,
    cardIn: cardIn,
    cashOut: cashOut,
    returnsOut: returnsOut,
  );
}
