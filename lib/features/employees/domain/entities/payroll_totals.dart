// lib/features/employees/domain/entities/payroll_totals.dart
//
// إجماليات السلف والرواتب كما بيرجّعها السيرفر.
//
// الشاشة كانت بتجمع الصفوف المحمّلة (آخر 200 سلفة، وآخر 500 راتب)، فالرقم
// اللي فوق كان بيكذب أول ما العميل يعدّي الحد ده. الأرقام دي بتيجي من
// employee_advances_totals وpayroll_totals على كل البيانات.

class AdvancesTotals {
  const AdvancesTotals({
    this.advancesCount = 0,
    this.openCount = 0,
    this.openRemaining = 0,
    this.totalPaid = 0,
  });

  static const AdvancesTotals empty = AdvancesTotals();

  /// عدد كل السلف المسجّلة.
  final int advancesCount;

  /// عدد السلف اللي لسه عليها مبلغ.
  final int openCount;

  /// مجموع المتبقي على السلف غير المخصومة.
  final double openRemaining;

  /// مجموع مبالغ كل السلف (اللي اتصرف أصلاً).
  final double totalPaid;
}

class PayrollTotals {
  const PayrollTotals({
    this.salariesCount = 0,
    this.netTotal = 0,
    this.paidTotal = 0,
    this.unpaidTotal = 0,
  });

  static const PayrollTotals empty = PayrollTotals();

  final int salariesCount;

  /// مجموع الصافي لكل رواتب الشهر.
  final double netTotal;

  /// الصافي المدفوع (له paid_at).
  final double paidTotal;

  /// الصافي غير المدفوع.
  final double unpaidTotal;
}
