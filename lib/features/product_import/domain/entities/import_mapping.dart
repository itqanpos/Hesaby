// lib/features/product_import/domain/entities/import_mapping.dart

import 'package:equatable/equatable.dart';

import 'import_field.dart';

/// ربط أعمدة التطبيق بأعمدة الملف: كل حقل ← رقم العمود في الملف.
///
/// `null` معناه إن الحقل مش مربوط. الحقول الاختيارية بتفضل null من غير مشكلة.
class ImportMapping extends Equatable {
  const ImportMapping(this.columns);

  const ImportMapping.empty() : columns = const <ImportField, int>{};

  final Map<ImportField, int?> columns;

  int? columnFor(ImportField field) => columns[field];

  ImportMapping withColumn(ImportField field, int? column) {
    return ImportMapping(<ImportField, int?>{...columns, field: column});
  }

  /// الحقول المطلوبة اللي لسه مش مربوطة.
  List<ImportField> get missingRequired => ImportField.values
      .where((ImportField f) => f.isRequired && columns[f] == null)
      .toList(growable: false);

  bool get isComplete => missingRequired.isEmpty;

  @override
  List<Object?> get props => <Object?>[columns];
}

/// مفاتيح المقارنة: بتشيل التشكيل والتطويل وتوحّد الألف والياء والتاء المربوطة،
/// عشان «سعر البيع» و«سعر البيع » و«سعر  البيع» يتطابقوا.
String normalizeArabicKey(String raw) {
  String value = raw.trim().toLowerCase();
  value = value.replaceAll(RegExp(r'[\u064B-\u0652\u0670\u0640]'), '');
  value = value
      .replaceAll('أ', 'ا')
      .replaceAll('إ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAll('ؤ', 'و')
      .replaceAll('ئ', 'ي');
  value = value.replaceAll(RegExp(r'[_\-\u2013\u2014]'), ' ');
  value = value.replaceAll(RegExp(r'\s+'), ' ');
  return value;
}

/// أسماء شائعة لكل حقل، عربي وإنجليزي. الترتيب مش مهم؛ المطابقة بتاخد
/// أفضل نتيجة لكل حقل وعمود واحد ميتستخدمش مرتين.
const Map<ImportField, List<String>> _synonyms = <ImportField, List<String>>{
  ImportField.name: <String>[
    'اسم الصنف',
    'اسم المنتج',
    'الصنف',
    'المنتج',
    'اسم',
    'البيان',
    'item name',
    'product name',
    'product',
    'item',
    'name',
  ],
  ImportField.unit: <String>[
    'وحده القياس',
    'الوحده',
    'وحده',
    'unit',
    'uom',
    'unit of measure',
  ],
  ImportField.salePrice: <String>[
    'سعر البيع',
    'سعر بيع',
    'سعر القطاعي',
    'البيع',
    'selling price',
    'sale price',
    'sales price',
    'retail price',
    'price',
  ],
  ImportField.costPrice: <String>[
    'سعر الشراء',
    'سعر التكلفه',
    'التكلفه',
    'تكلفه',
    'الشراء',
    'cost price',
    'cost',
    'purchase price',
    'buy price',
  ],
  ImportField.barcode: <String>[
    'الباركود',
    'باركود',
    'كود الصنف',
    'الكود',
    'كود',
    'barcode',
    'bar code',
    'ean',
    'sku',
    'code',
  ],
  ImportField.conversionFactor: <String>[
    'معامل التحويل',
    'معامل',
    'المعامل',
    'كام وحده',
    'عدد الوحدات',
    'conversion',
    'conversion factor',
    'factor',
  ],
  ImportField.openingQuantity: <String>[
    'الكميه الافتتاحيه',
    'الرصيد الافتتاحي',
    'الكميه',
    'كميه',
    'الرصيد',
    'رصيد',
    'المخزون',
    'opening quantity',
    'opening stock',
    'quantity',
    'qty',
    'stock',
    'balance',
  ],
};

/// تخمين أولي للربط من عناوين الملف.
///
/// التخمين مش قرار: الشاشة بتعرضه والمستخدم بيغيّره. عشان كده بناخد أعلى
/// تطابق وبنسيب الباقي فاضي بدل ما نخمّن عمود غلط بصمت.
ImportMapping guessMapping(List<String> headers) {
  final List<String> keys =
      headers.map(normalizeArabicKey).toList(growable: false);
  final Set<int> used = <int>{};
  final Map<ImportField, int?> result = <ImportField, int?>{};

  // الحقول الأكتر تحديدًا الأول، عشان «سعر الشراء» ما ياخدش عمود «سعر البيع».
  const List<ImportField> order = <ImportField>[
    // «معامل التحويل» الأول: اسمه مميز ومش بيتلخبط مع سعر أو كمية.
    ImportField.conversionFactor,
    ImportField.costPrice,
    ImportField.salePrice,
    ImportField.openingQuantity,
    ImportField.barcode,
    ImportField.unit,
    ImportField.name,
  ];

  for (final ImportField field in order) {
    final List<String> synonyms = _synonyms[field] ?? const <String>[];
    int bestColumn = -1;
    int bestScore = 0;
    for (int i = 0; i < keys.length; i++) {
      if (used.contains(i)) continue;
      final String key = keys[i];
      if (key.isEmpty) continue;
      int score = 0;
      for (final String synonym in synonyms) {
        if (key == synonym) {
          score = 100;
          break;
        }
        if (key.contains(synonym) || synonym.contains(key)) {
          score = score < 50 ? 50 : score;
        }
      }
      if (score > bestScore) {
        bestScore = score;
        bestColumn = i;
      }
    }
    if (bestColumn >= 0) {
      result[field] = bestColumn;
      used.add(bestColumn);
    } else {
      result[field] = null;
    }
  }

  return ImportMapping(result);
}
