// lib/features/sales/domain/sale_paid_totals.dart

/// تعريف واحد لـ«المدفوع» و«المتبقي» على فاتورة بيع.
///
/// `sales.paid_amount` و`sale_payments` **نفس الحقيقة** مش حاجتين منفصلتين:
/// التطبيق بيحسب `paid_amount` من مجموع الدفعات (`salePaidAmount`) وبيكتب
/// الاتنين مع بعض. فجمعهم — زي ما بنعمل في المشتريات — بيحسب المبلغ مرتين.
///
/// عشان كده المدفوع هنا = الأعلى بين الرقم المسجل على الفاتورة ومجموع الدفعات:
/// على البيانات السليمة الاتنين متساويين، ولو واحد منهم قديم أو ناقص (فاتورة
/// جاية من نسخة قديمة أو من استرجاع نسخة احتياطية) الأعلى هو اللي فيه الحقيقة.
library;

double paidTotalForSale({
  required double paidAmount,
  required double payments,
}) =>
    payments > paidAmount ? payments : paidAmount;

/// رصيد العميل بعد الفاتورة، زي ما بيتعرض على شاشة تفاصيل الفاتورة.
///
/// الترتيب مقصود:
/// 1. **رصيد العميل الحالي** — نفس الرقم اللي قائمة العملاء وكشف الحساب
///    بيقروا منه، فالشاشات ما تتناقضش.
/// 2. **snapshot الفاتورة** لو العميل مش معروف.
/// 3. آخر حل: الاشتقاق من `paid_amount`.
///
/// الاشتقاق كان بيشتغل دايمًا، وده اللي كان بيطلّع «الرصيد 312» لعميل رصيده
/// صفر: `paid_amount` هو المخصص للفاتورة، مش اللي العميل دفعه. الجزء اللي
/// سدّد رصيدًا قديمًا بيتسجل في `customer_payments` ومش بيظهر في العمود ده.
///
/// **ليه الرصيد الحالي قبل الـsnapshot:** الـsnapshot بيتكتب وقت البيع من
/// `total_required − paid_amount`، وده بيهمل تحصيل الرصيد القديم اللي راح في
/// `customer_payments` — يعني الرقم المخزّن نفسه غلط في أي فاتورة سدّدت رصيدًا
/// قديمًا (INV-2026-0063: مخزّن 312 والصح 0). المقابل: فاتورة قديمة بعدها
/// حركات جديدة بتعرض رصيد العميل الحالي مش اللي كان وقت الفاتورة. اخترنا
/// الرصيد الحالي عشان الشاشة ما تخالفش قائمة العملاء ولا كشف الحساب.
double customerBalanceAfterInvoice({
  required double? snapshotNewBalance,
  required double? customerBalance,
  required double requiredTotal,
  required double paidAmount,
}) {
  if (customerBalance != null) return customerBalance;
  if (snapshotNewBalance != null) return snapshotNewBalance;
  return requiredTotal - paidAmount;
}

/// المتبقي على الفاتورة = الإجمالي − المدفوع − مرتجعات البيع المؤكدة.
///
/// سالب مسموح زي المشتريات: الشاشة بتعرض الرقم بدل ما تخبّيه.
double remainingForSale({
  required double total,
  required double paidAmount,
  required double payments,
  double returns = 0,
}) =>
    total -
    paidTotalForSale(paidAmount: paidAmount, payments: payments) -
    returns;

/// المدفوع لكل فاتورة، مفتاحه `sale_id`.
Map<String, double> paidTotalsBySale({
  required Iterable<({String saleId, double paidAmount})> sales,
  required Iterable<({String saleId, double amount})> payments,
}) {
  final Map<String, double> bySale = <String, double>{};
  for (final ({String saleId, double paidAmount}) row in sales) {
    bySale[row.saleId] = row.paidAmount;
  }
  final Map<String, double> paymentsBySale = <String, double>{};
  for (final ({String saleId, double amount}) row in payments) {
    paymentsBySale[row.saleId] =
        (paymentsBySale[row.saleId] ?? 0) + row.amount;
  }
  for (final MapEntry<String, double> entry in paymentsBySale.entries) {
    bySale[entry.key] = paidTotalForSale(
      paidAmount: bySale[entry.key] ?? 0,
      payments: entry.value,
    );
  }
  return bySale;
}
