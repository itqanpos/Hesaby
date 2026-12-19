// lib/features/product_import/domain/services/import_cell_reader.dart

import '../../../../core/money/pasted_number.dart';

/// قراءة خلية رقمية من ملف محل.
///
/// الملفات بتيجي من مصادر مختلفة، فنفس الرقم بيتكتب بأشكال كتير:
/// «25»، «25.00»، «٢٥»، «25,00»، «1,250.50»، «25 ج.م». الغلط في الفاصلة
/// بيضاعف السعر مية مرة، عشان كده القاعدة: نحوّل اللي مالوش إلا معنى واحد،
/// وأي حاجة غامضة تترفض بصراحة بدل ما تتخمّن.
class CellAmount {
  const CellAmount._(this.value, this.problem);

  const CellAmount.blank() : this._(null, null);
  const CellAmount.value(double value) : this._(value, null);
  const CellAmount.problem(String problem) : this._(null, problem);

  final double? value;

  /// سبب الرفض بالعربي، أو null.
  final String? problem;

  bool get isBlank => value == null && problem == null;
  bool get isValid => value != null;
}

CellAmount readCellAmount(
  String raw, {
  required String label,
  bool allowNegative = false,
}) {
  final String trimmed = raw.trim();
  if (trimmed.isEmpty) return const CellAmount.blank();

  final String latin = toLatinDigits(trimmed);
  final bool negative = allowNegative &&
      (latin.contains('-') ||
          trimmed.startsWith('(') ||
          latin.trim().startsWith('−'));
  if (latin.contains('-') && !allowNegative) {
    return CellAmount.problem('$label سالب');
  }

  // بنسيب الأرقام والفواصل وبس: «25 ج.م» و«25 EGP» أرقام عادية.
  String cleaned = latin.replaceAll(RegExp(r'[^0-9.,]'), '');
  if (cleaned.isEmpty) return CellAmount.problem('$label مش رقم');

  final bool hasDot = cleaned.contains('.');
  final bool hasComma = cleaned.contains(',');

  if (hasDot && hasComma) {
    // الاتنين مع بعض: الفاصلة آلاف دايمًا.
    cleaned = cleaned.replaceAll(',', '');
  } else if (hasComma) {
    final List<String> parts = cleaned.split(',');
    final bool grouping = parts.length > 2 ||
        (parts.length == 2 && parts.first.isNotEmpty && parts.last.length == 3);
    cleaned = grouping ? parts.join() : parts.join('.');
  }

  if ('.'.allMatches(cleaned).length > 1) {
    return CellAmount.problem('$label مش رقم');
  }

  double? value = double.tryParse(cleaned);
  if (value != null && negative) value = -value;
  if (value == null) return CellAmount.problem('$label مش رقم');
  return CellAmount.value(value);
}

/// قراءة باركود.
///
/// Excel بيسجّل الباركود كرقم، فبيطلع «6221031.0» — الجزء العشري ده مش جزء
/// من الباركود، ولو اتسجل بيه مش هيتلاقى وقت البيع.
String? readBarcode(String raw) {
  final String trimmed = toLatinDigits(raw).trim();
  if (trimmed.isEmpty) return null;
  final String compact = trimmed.replaceAll(RegExp(r'\s+'), '');
  if (RegExp(r'^\d+\.0+$').hasMatch(compact)) {
    return compact.split('.').first;
  }
  return compact;
}
