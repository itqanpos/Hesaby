// lib/features/purchases/domain/purchase_status_labels.dart

import 'entities/purchase.dart';

/// الكلمة العربية لحالة أمر الشراء — **مصدر واحد** لكل الأماكن: الشارة في
/// القايمة، شاشة التفاصيل، الفلتر، والورق (A4 والحراري).
///
/// قبل كده كانت الحالة مكتوبة أربع مرات: هنا، ونسخة في `pdf_purchase_receipt_
/// builder`، ونسخة في `esc_pos_purchase_receipt_builder`، وقايمة فلتر الديسكتوب
/// كانت بتقول «معتمدة» بينما كل الباقي «مؤكدة». نفس الأمر بمصطلحين على نفس
/// الشاشة.
///
/// الاختيار: «مؤكدة» — لأن قيمة الحالة في قاعدة البيانات `confirmed`، وده
/// المعنى الحرفي، وهي الكلمة المستخدمة في القايمة والتفاصيل والورق والفلتر
/// على الموبايل. «اعتماد» تفضل فعلًا (زرار «اعتماد الفاتورة»)، مش حالة.
String purchaseStatusLabel(String status) {
  switch (status) {
    case PurchaseStatus.draft:
      return 'مسودة';
    case PurchaseStatus.confirmed:
      return 'مؤكدة';
    case PurchaseStatus.cancelled:
      return 'ملغاة';
    default:
      return 'غير معروفة';
  }
}

/// خيارات فلتر الحالة، بنفس الكلمات اللي بتظهر في الشارة. `all` = بدون فلتر.
List<(String, String)> purchaseStatusFilterOptions({bool includeAll = true}) {
  return <(String, String)>[
    if (includeAll) ('all', 'الكل'),
    (PurchaseStatus.draft, purchaseStatusLabel(PurchaseStatus.draft)),
    (PurchaseStatus.confirmed, purchaseStatusLabel(PurchaseStatus.confirmed)),
    (PurchaseStatus.cancelled, purchaseStatusLabel(PurchaseStatus.cancelled)),
  ];
}
