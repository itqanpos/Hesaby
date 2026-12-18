// lib/features/purchases/domain/purchase_paid_totals.dart

/// تعريف واحد لـ«المدفوع» و«المتبقي» على فاتورة شراء.
///
/// `purchases.paid_amount` هو المبلغ المدفوع وقت إنشاء الفاتورة، والدفعات
/// اللي بتتسجل بعد كده بتتحفظ في `supplier_payments`. أي شاشة بتقرا واحد منهم
/// بس بتطلع رقم مختلف عن التانية على نفس البيانات — وده اللي كان بيخلي شاشة
/// المشتريات تقول «مدفوع بالكامل» وشاشة الموردين تقول «مستحق بالكامل».
///
/// ملاحظة مهمة: وقت إنشاء فاتورة مدفوعة، التطبيق بيكتب `paid_amount` **وكمان**
/// بيدرج صف في `supplier_payments` بنفس المبلغ بعلامة [initialSupplierPaymentMarker]
/// (عشان كشف حساب المورد يبان صح). يعني جمع `paid_amount` مع كل صفوف
/// `supplier_payments` بيحسب الدفعة الأولى مرتين. الصفوف المعلّمة بتتخطى هنا،
/// وده اللي بيخلي الحساب صح على الفواتير القديمة (اللي ليها `paid_amount`
/// بدون صف) والجديدة (اللي ليها الاتنين) في نفس الوقت.
library;

/// العلامة اللي بتتحفظ في `supplier_payments.notes` للصف اللي بينسخ
/// `purchases.paid_amount` وقت إنشاء الفاتورة.
const String initialSupplierPaymentMarker = 'دفعة عند الإنشاء';

/// هل الصف ده نسخة من `paid_amount` مش دفعة إضافية؟
bool isInitialSupplierPaymentNote(String? notes) =>
    notes != null && notes.trim() == initialSupplierPaymentMarker;

/// المدفوع على الفاتورة = المبلغ المدفوع وقت الإنشاء + دفعات المورد المسجلة
/// بعد كده (بدون صفوف [initialSupplierPaymentMarker]).
double paidTotalForPurchase({
  required double paidAmount,
  required double payments,
}) =>
    paidAmount + payments;

/// المتبقي = الإجمالي − المدفوع − مرتجعات الشراء المؤكدة، **بحد أدنى صفر**.
///
/// قرار محمد (18 ديسمبر): «يخصم من رصيد المورد مثل العملاء». يعني:
/// - المتبقي على الفاتورة ما ينزلش تحت الصفر: فاتورة 10 مدفوعة 10 ومترجعة 10
///   متبقيها 0.00 — مش −10.00.
/// - أثر المرتجع مش بيضيع: بينزل على **رصيد المورد** في كشف حسابه وفي شاشة
///   الموردين (`SupplierTotals.balance = purchased − paid − returned`)،
///   والرصيد ده ممكن يبقى سالب (لينا عنده) زي العملاء بالظبط.
///
/// **القاعدة دي هي الحساب الوحيد** للمتبقي في المشتريات: شاشة التفاصيل
/// والقايمة وكشف المورد كلهم بينادوا عليها، عشان ما يطلعش رقمين مختلفين
/// لنفس الفاتورة.
double remainingFromPaidTotals({
  required double total,
  required double paidTotal,
  double returns = 0,
}) {
  final double raw = total - paidTotal - returns;
  return raw < 0 ? 0 : raw;
}

/// نفس الحساب لما تكون عارف `paid_amount` ودفعات المورد منفصلين.
double remainingForPurchase({
  required double total,
  required double paidAmount,
  required double payments,
  double returns = 0,
}) =>
    remainingFromPaidTotals(
      total: total,
      paidTotal: paidTotalForPurchase(
        paidAmount: paidAmount,
        payments: payments,
      ),
      returns: returns,
    );

/// المدفوع لكل فاتورة، مفتاحه `purchase_id`.
///
/// [purchases] هي كل فواتير الشركة (أو المؤكدة بس حسب الشاشة)، و[payments]
/// كل صفوف `supplier_payments`. الصفوف اللي من غير `purchase_id` (دفعة على
/// الحساب) مش بتتحسب على فاتورة معيّنة.
Map<String, double> paidTotalsByPurchase({
  required Iterable<({String purchaseId, double paidAmount})> purchases,
  required Iterable<({String? purchaseId, double amount, String? notes})>
      payments,
}) {
  final Map<String, double> paid = <String, double>{};
  for (final ({String purchaseId, double paidAmount}) row in purchases) {
    paid[row.purchaseId] = (paid[row.purchaseId] ?? 0) + row.paidAmount;
  }
  for (final ({String? purchaseId, double amount, String? notes}) row
      in payments) {
    final String? id = row.purchaseId;
    if (id == null || id.isEmpty) continue;
    if (isInitialSupplierPaymentNote(row.notes)) continue;
    paid[id] = (paid[id] ?? 0) + row.amount;
  }
  return paid;
}

/// نفس الحساب على مستوى المورد — ده اللي شاشة الموردين بتستخدمه.
///
/// لازم يطلع نفس مجموع [paidTotalsByPurchase] لنفس البيانات، وده اللي
/// الاختبار `test/features/purchases/paid_totals_parity_test.dart` بيثبته.
Map<String, double> paidTotalsBySupplier({
  required Iterable<({String supplierId, double paidAmount})> purchases,
  required Iterable<({String supplierId, double amount, String? notes})>
      payments,
}) {
  final Map<String, double> paid = <String, double>{};
  for (final ({String supplierId, double paidAmount}) row in purchases) {
    paid[row.supplierId] = (paid[row.supplierId] ?? 0) + row.paidAmount;
  }
  for (final ({String supplierId, double amount, String? notes}) row
      in payments) {
    if (isInitialSupplierPaymentNote(row.notes)) continue;
    paid[row.supplierId] = (paid[row.supplierId] ?? 0) + row.amount;
  }
  return paid;
}
