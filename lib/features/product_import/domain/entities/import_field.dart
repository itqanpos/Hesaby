// lib/features/product_import/domain/entities/import_field.dart

/// الحقول اللي الاستيراد بيعرف ياخدها من ملف العميل.
///
/// دي أعمدة التطبيق، مش أعمدة الملف: ملف كل محل ليه أسماء وعمدان مختلفة،
/// والمستخدم هو اللي بيربط عموده بالحقل اللي هنا.
enum ImportField {
  name,
  unit,
  conversionFactor,
  salePrice,
  costPrice,
  barcode,
  openingQuantity,
}

extension ImportFieldText on ImportField {
  /// الاسم اللي بيظهر في شاشة ربط الأعمدة.
  String get label => switch (this) {
        ImportField.name => 'الاسم',
        ImportField.unit => 'الوحدة',
        ImportField.conversionFactor => 'معامل التحويل',
        ImportField.salePrice => 'سعر البيع',
        ImportField.costPrice => 'التكلفة',
        ImportField.barcode => 'الباركود',
        ImportField.openingQuantity => 'الكمية الافتتاحية',
      };

  /// الحقول اللي مفيش صنف من غيرها. الباقي اختياري.
  bool get isRequired => switch (this) {
        ImportField.name => true,
        ImportField.unit => true,
        ImportField.conversionFactor => false,
        ImportField.salePrice => true,
        ImportField.costPrice => false,
        ImportField.barcode => false,
        ImportField.openingQuantity => false,
      };
}
