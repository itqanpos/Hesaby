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
