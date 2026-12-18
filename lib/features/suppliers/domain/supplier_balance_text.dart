// lib/features/suppliers/domain/supplier_balance_text.dart

/// لغة واحدة لرصيد المورد في كل الشاشات.
///
/// رصيد المورد **موقّع**:
/// * موجب  = علينا له (مشتريات أكتر من المدفوع والمرتجع).
/// * سالب  = **له عندنا**: مرتجعات شراء مؤكدة أكتر من اللي علينا، أو دفعة زيادة.
/// * صفر   = مسدَّد.
///
/// رقم سالب في خانة «الرصيد» بيتقري غلط، و«دفعة مقدمة» تسمية كاذبة لما يكون
/// المصدر مرتجعات. نفس لغة كشف حساب المورد: «له» / «عليه» / «مسدَّد».
library;

/// أي ناحية بيشاور عليها الرصيد.
enum SupplierBalanceSide { owedByUs, dueToUs, settled }

/// الناحية من قيمة الرصيد. [epsilon] بيعامل الفروق الصغيرة كصفر.
SupplierBalanceSide supplierBalanceSideOf(double balance, {double epsilon = 0.005}) {
  if (balance > epsilon) return SupplierBalanceSide.owedByUs;
  if (balance < -epsilon) return SupplierBalanceSide.dueToUs;
  return SupplierBalanceSide.settled;
}

/// «علينا» / «لينا عنده» / «مسدَّد» — الكلمة بس.
///
/// **مش «له» و«عليه» المجرّدتين:** في المحاسبة «له» = دائن = إحنا اللي علينا
/// له، و«عليه» = مدين = هو اللي عليه لنا. نفس الكلمتين بيتقروا بالعكس حسب
/// مين الطرف، فالصيغة الصريحة دي مقصودة عشان مفيش لبس.
String supplierBalanceWordOf(double balance) =>
    switch (supplierBalanceSideOf(balance)) {
      SupplierBalanceSide.owedByUs => 'علينا',
      SupplierBalanceSide.dueToUs => 'لينا عنده',
      SupplierBalanceSide.settled => 'مسدَّد',
    };

/// عنوان خانة الرصيد في الكروت والبانل.
String supplierBalanceLabelOf(double balance) =>
    switch (supplierBalanceSideOf(balance)) {
      SupplierBalanceSide.owedByUs => 'علينا له',
      SupplierBalanceSide.dueToUs => 'لينا عنده',
      SupplierBalanceSide.settled => 'مسدَّد',
    };

/// «علينا 24,454.60» / «لينا عنده 580.00» / «مسدَّد».
///
/// [format] بياخد القيمة **المطلقة**، عشان الرقم يفضل موجب والكلمة هي اللي
/// تحدد الناحية.
String supplierBalanceTextOf(
  double balance,
  String Function(double magnitude) format,
) {
  switch (supplierBalanceSideOf(balance)) {
    case SupplierBalanceSide.owedByUs:
      // موجب = إحنا اللي علينا له (مشتريات أكتر من المدفوع والمرتجع).
      return 'علينا ${format(balance)}';
    case SupplierBalanceSide.dueToUs:
      // سالب = لينا عنده: دفعنا/رجعنا أكتر من اللي اشتريناه.
      return 'لينا عنده ${format(-balance)}';
    case SupplierBalanceSide.settled:
      return 'مسدَّد';
  }
}

/// نص رصيد المورد لكشف الحساب.
///
/// `AppFormatters.balanceText` مشترك مع كشف العميل، وسلوكه هناك صح ومش
/// بيتغيّر: عند العميل السالب = رصيد ليه عندنا («له»). عند المورد السالب =
/// العكس تماماً (لينا عنده). فالمورد ليه formatter خاص، ومحدش يلمس المشترك.
String supplierStatementBalanceText(
  double balance,
  String Function(double magnitude) format,
) =>
    supplierBalanceTextOf(balance, format);
