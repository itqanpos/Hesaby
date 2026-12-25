// lib/core/utils/optional_string.dart
//
// قراءة نص اختياري من خريطة JSON: القيمة الغايبة أو الفاضية بتبقى `null`،
// والنص بيترجع مقتطع (trim)، وأي نوع تاني بيترجع بـtoString().
//
// كانت النسخة دي متكررة في كل موديل، فبقت دالة واحدة هنا. الموديلين اللي
// بيرموا FormatException على النوع الغلط (customer_adjustment_model و
// customer_payment_model) ليهم نسختهم المحلية عن قصد — دي تحقق مش تكرار.
library;

String? optionalString(Map<String, dynamic> map, String key) =>
    optionalStringOf(map[key]);

/// نفس القاعدة لكن على قيمة جاهزة بدل خريطة ومفتاح.
String? optionalStringOf(Object? value) {
  if (value == null) return null;
  if (value is String) {
    final String trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
  return value.toString();
}
