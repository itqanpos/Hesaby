// lib/features/purchases/domain/purchase_paid_totals.dart

/// تعريف واحد لـ«المدفوع» و«المتبقي» على فاتورة شراء.
///
/// `purchases.paid_amount` هو المبلغ المدفوع وقت إنشاء الفاتورة، والدفعات
/// اللي بتتسجل بعد كده بتتحفظ في `supplier_payments`. أي شاشة بتقرا واحد منهم
/// بس بتطلع رقم مختلف عن التانية على نفس البيانات — وده اللي كان بيخلي شاشة
/// المشتريات تقول «مدفوع بالكامل» وشاشة الموردين تقول «مستحق بالكامل».
///
/// **قاعدة الاستثناء (تصحيح 18 ديسمبر، بناءً على أرقام الداتابيز):**
/// `purchases.paid_amount` **شامل كل دفعة مربوطة بفاتورة** (`purchase_id`
/// مش فاضي) — سواء الدفعة الأولية وقت الإنشاء أو دفعة اتسجلت بعد كده.
/// اتأكد من 12 صف مربوطة في شركة محمد: `paid_amount` = مجموع دفعاتهم بالقرش،
/// ومفيش فاتورة `paid_amount` بتاعها أكبر من مجموع دفعاتها.
///
/// يعني الصفوف المربوطة بفاتورة **مش دفعات إضافية** — لو اتجمعت مع
/// `paid_amount` بتتحسب مرتين. اللي بيتجمع مع `paid_amount` هو الصفوف
/// **المستقلة** بس (`purchase_id` فاضي): دفعة على الحساب مش مربوطة بفاتورة.
///
/// قبل التصحيح كان الاستثناء على «صفوف العلامة» بس (الدفعة الأولية)، فكل
/// دفعة مربوطة اتسجلت بعد الإنشاء كانت بتتحسب مرتين — 12,852.55 في شركة
/// واحدة على شاشة فلوس.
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

/// المدفوع على فاتورة واحدة = **الأعلى** بين `paid_amount` ومجموع الدفعات
/// المربوطة بيها.
///
/// مش الجمع، لأن الشركتين مختلفين في الكتابة:
/// * شركة بتكتب `paid_amount` شامل الدفعات المربوطة (فالجمع بيعدّها مرتين).
/// * شركة تانية `paid_amount` عندها صفر والدفعات المربوطة هي المدفوع الحقيقي
///   (فالاعتماد على `paid_amount` لوحده بيخسر المبلغ كله).
///
/// الأعلى بيغطي الحالتين، وهو نفس نمط العملاء (`sale_paid_totals.dart`)،
/// فالكود بيقول نفس القاعدة على الناحيتين. الدفعات المستقلة (بدون فاتورة)
/// بتتضاف على مستوى الطرف بس.
double paidForPurchase({
  required double paidAmount,
  required double linkedPayments,
}) =>
    paidAmount > linkedPayments ? paidAmount : linkedPayments;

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
  final Map<String, double> linked = <String, double>{};
  for (final ({String? purchaseId, double amount, String? notes}) row
      in payments) {
    final String? id = row.purchaseId;
    if (id == null || id.isEmpty) continue;
    linked[id] = (linked[id] ?? 0) + row.amount;
  }

  final Map<String, double> paid = <String, double>{};
  for (final ({String purchaseId, double paidAmount}) row in purchases) {
    paid[row.purchaseId] = paidForPurchase(
      paidAmount: row.paidAmount,
      linkedPayments: linked[row.purchaseId] ?? 0,
    );
  }
  return paid;
}

/// نفس الحساب على مستوى المورد — ده اللي شاشة الموردين بتستخدمه.
///
/// لازم يطلع نفس مجموع [paidTotalsByPurchase] لنفس البيانات، وده اللي
/// الاختبار `test/features/purchases/paid_totals_parity_test.dart` بيثبته.
Map<String, double> paidTotalsBySupplier({
  required Iterable<
          ({String purchaseId, String supplierId, double paidAmount})>
      purchases,
  required Iterable<
          ({
            String supplierId,
            String? purchaseId,
            double amount,
            String? notes,
          })>
      payments,
}) {
  final Map<String, double> linkedByPurchase = <String, double>{};
  for (final ({
        String supplierId,
        String? purchaseId,
        double amount,
        String? notes,
      }) row in payments) {
    final String? id = row.purchaseId;
    if (id == null || id.isEmpty) continue;
    linkedByPurchase[id] = (linkedByPurchase[id] ?? 0) + row.amount;
  }

  final Map<String, double> paid = <String, double>{};
  for (final ({String purchaseId, String supplierId, double paidAmount}) row
      in purchases) {
    paid[row.supplierId] = (paid[row.supplierId] ?? 0) +
        paidForPurchase(
          paidAmount: row.paidAmount,
          linkedPayments: linkedByPurchase[row.purchaseId] ?? 0,
        );
  }

  // الدفعات المستقلة (على الحساب) مش مربوطة بفاتورة، فبتتضاف على الطرف.
  for (final ({
        String supplierId,
        String? purchaseId,
        double amount,
        String? notes,
      }) row in payments) {
    final String? id = row.purchaseId;
    if (id != null && id.isNotEmpty) continue;
    paid[row.supplierId] = (paid[row.supplierId] ?? 0) + row.amount;
  }
  return paid;
}
