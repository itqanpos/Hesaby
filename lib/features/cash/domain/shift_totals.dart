// lib/features/cash/domain/shift_totals.dart

import 'entities/cash_entities.dart';

/// مجاميع درج الوردية من حركاتها.
///
/// معادلة واحدة للتطبيق كله: قايمة الورديات، وشيت القفل، وتقرير الوردية، وأي
/// مكان بيسأل «المتوقع كام». قبل كده كانت مكتوبة مرتين (واحدة في التقرير وواحدة
/// في مزوّد النقد المتاح) والاتنين مختلفين في تفاصيل، والقايمة مكانتش بتحسبها
/// أصلًا للوردية المفتوحة — فكانت بتعرض الافتتاحي على إنه «المتوقع»، والكاشير
/// يدخّل المعدود على أساسه، والفرق يطلع وهمي وقت الإقفال.
///
/// التفصيل ([salesCash]، [salesReturns]، [supplierPayments]، [otherNet]) هو
/// نفس الأرقام اللي شيت القفل بيعرضها. أي حركة نقدية بتقع في سطر واحد بالظبط،
/// فالسطور بتجمع على [netCash] مهما كانت الحركات اللي على الوردية.
class ShiftTotals {
  const ShiftTotals({
    required this.cashIn,
    required this.cardIn,
    required this.cashOut,
    required this.returnsOut,
    this.salesCash = 0,
    this.salesReturns = 0,
    this.supplierPayments = 0,
    this.otherNet = 0,
    this.lastMovement,
  });

  /// نقد داخل الدرج.
  final double cashIn;

  /// بطاقة داخل (مش في الدرج، للعرض بس).
  final double cardIn;

  /// نقد خارج من الدرج.
  final double cashOut;

  /// مرتجعات وإلغاءات نقدية (للعرض).
  final double returnsOut;

  /// بيع نقدي: حركات الكاش اللي مصدرها فاتورة بيع.
  final double salesCash;

  /// مرتجعات البيع والإلغاءات النقدية.
  final double salesReturns;

  /// دفعات المورد النقدية.
  final double supplierPayments;

  /// صافي كل حركة نقدية تانية (مصروف، راتب، سلفة، مشتريات نقدية، تحويل عهدة،
  /// حركة يدوية، دفعة عميل، استرداد مورد…). بالإشارة: موجب = دخل الدرج.
  final double otherNet;

  /// وقت آخر حركة على الوردية (غير الافتتاحي)، أو `null` لو لسه مفيش حركة.
  final DateTime? lastMovement;

  /// صافي النقدي = كل حركات الدرج بإشاراتها.
  double get netCash => cashIn - cashOut;

  /// المتوقع = الافتتاحي + الصافي. الافتتاحي إقرار، مش حركة.
  double expectedFrom(double openingBalance) =>
      drawerCash(openingFloat: openingBalance, netCash: netCash);

  /// السطور اللي شيت القفل بيعرضها تحت «صافي النقد». «أخرى» بيظهر بس لما
  /// يكون فيه حركة تانية، عشان الشيت يجمع على [netCash] دايمًا من غير سطر
  /// صفر دايم على الشاشة.
  List<ShiftCashLine> get cashLines => <ShiftCashLine>[
        ShiftCashLine(label: 'بيع نقدي', amount: salesCash, incoming: true),
        ShiftCashLine(label: 'مرتجعات', amount: salesReturns, incoming: false),
        ShiftCashLine(
          label: 'دفعة مورد',
          amount: supplierPayments,
          incoming: false,
        ),
        if (otherNet.abs() > 0.004)
          ShiftCashLine(
            label: 'أخرى',
            // `amount` بالموجب دايمًا والإشارة في `incoming` — سطر «أخرى»
            // كان بياخد الصافي بإشارته، فعمود «صادر» على الورق كان بيطلع
            // «-57.50» جوه عمود المفروض كله موجب.
            amount: otherNet.abs(),
            incoming: otherNet >= 0,
          ),
      ];
}

/// حركات وصلت بعد ما الوردية اتقفلت.
///
/// البيعة أو المصروف أو التحصيل اللي بيتعمل أوفلاين وبيتزامن بعد ساعات
/// بيتحسب على ورديته الصح (ده الصح محاسبيًا)، لكن الأرقام اللي اتخزنت وقت
/// الإقفال — المتوقع والفرق — مش بتتغيّر. من غير السطر ده صاحب المحل بيشوف
/// وردية مقفولة بفرق صفر وبعدين الدرج مش مطابق ومش عارف ليه.
///
/// [net] بإشارتها: موجب = دخل الدرج بعد القفل، سالب = خرج منه.
class LateMovements {
  const LateMovements({required this.count, required this.net});

  static const LateMovements none = LateMovements(count: 0, net: 0);

  final int count;
  final double net;

  bool get isEmpty => count == 0;
}

/// حركات الوردية اللي `created_at` بتاعها بعد `closed_at` بتاعها.
///
/// الافتتاحي مستثنى زي [computeShiftTotals]: هو إقرار، مش حركة.
LateMovements lateMovements(
  Shift shift,
  List<CashTransaction> transactions,
) {
  final DateTime? closedAt = shift.closedAt;
  if (closedAt == null) return LateMovements.none;

  int count = 0;
  double net = 0;
  for (final CashTransaction tx in transactions) {
    if (tx.sourceType == 'shift_opening') continue;
    final DateTime? createdAt = tx.createdAt;
    if (createdAt == null || !createdAt.isAfter(closedAt)) continue;
    count += 1;
    if (tx.accountType != CashAccountType.cash) continue;
    net += tx.direction == CashDirection.inFlow ? tx.amount : -tx.amount;
  }
  return LateMovements(count: count, net: net);
}

/// سطر في تفصيل «صافي النقد»: بند ورقمه وإشارته.
class ShiftCashLine {
  const ShiftCashLine({
    required this.label,
    required this.amount,
    required this.incoming,
  });

  final String label;

  /// المبلغ بالموجب دايمًا؛ الإشارة في [incoming].
  final double amount;
  final bool incoming;

  /// المبلغ بإشارته للعرض: داخل بموجب، خارج بسالب. الصفر بلا إشارة، عشان
  /// ما يطلعش «-0.00» على الشاشة ولا على الورق.
  double get signedAmount {
    if (amount.abs() < 0.005) return 0;
    return incoming ? amount : -amount;
  }
}

/// بيحسب مجاميع الدرج من حركات وردية واحدة.
ShiftTotals computeShiftTotals(List<CashTransaction> transactions) {
  double cashIn = 0;
  double cardIn = 0;
  double cashOut = 0;
  double returnsOut = 0;
  double salesCash = 0;
  double salesReturns = 0;
  double supplierPayments = 0;
  double otherIn = 0;
  double otherOut = 0;
  DateTime? lastMovement;

  for (final CashTransaction tx in transactions) {
    // صفوف قديمة بس: الافتتاحي كان بيتكتب كحركة كاش. هو محسوب أصلًا في
    // openingBalance، فعدّه تاني بيضاعف الرصيد ويخلي الدرج ينزل تحت الصفر
    // من غير ما حد ياخد باله.
    if (tx.sourceType == 'shift_opening') continue;

    final DateTime when = tx.transactionDate;
    if (lastMovement == null || when.isAfter(lastMovement)) {
      lastMovement = when;
    }

    final bool isCash = tx.accountType == CashAccountType.cash;

    if (tx.direction == CashDirection.inFlow) {
      if (isCash) {
        cashIn += tx.amount;
        if (tx.sourceType == 'sale') {
          salesCash += tx.amount;
        } else {
          otherIn += tx.amount;
        }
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
      if (isCash) salesReturns += tx.amount;
    } else if (isCash && tx.sourceType == 'supplier_payment') {
      supplierPayments += tx.amount;
    } else if (isCash) {
      otherOut += tx.amount;
    }
  }

  return ShiftTotals(
    cashIn: cashIn,
    cardIn: cardIn,
    cashOut: cashOut,
    returnsOut: returnsOut,
    salesCash: salesCash,
    salesReturns: salesReturns,
    supplierPayments: supplierPayments,
    otherNet: otherIn - otherOut,
    lastMovement: lastMovement,
  );
}

/// النقدية اللي في الدرج فعلًا: افتتاحي الوردية + صافي حركاتها.
///
/// القاعدة الواحدة اللي كل مكان بيقرأ منها: شيت القفل، وقايمة الورديات،
/// وحارس الصرف النقدي، ورصيد الخزنة على الشاشة. الافتتاحي **إقرار بمكان
/// الفلوس** (حكم المحاسب في #214)، مش إيداع جديد: الفلوس كانت في الخزنة
/// وانتقلت للدرج، وعشان كده مابتتكتبش حركة في دفتر الخزنة. النتيجة إن
/// رصيد الدفتر وحده بيقول صفر والدرج فيه فلوس — فكل مكان لازم يضيف
/// الافتتاحي مرة واحدة على حركات الوردية، من هنا.
double drawerCash({required double openingFloat, required double netCash}) =>
    openingFloat + netCash;
