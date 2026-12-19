// lib/features/product_import/domain/services/import_match_source.dart

import '../../../products/domain/entities/product.dart';

/// مصدر معرفة الأصناف الموجودة في الشركة وقت الاستيراد.
///
/// الاستيراد بيسأل عن مفاتيح الملف بس (باركود واسم)، مش بيسحب كتالوج الشركة
/// كله. شركة عندها ١٠ آلاف صنف بتتصرّف زي شركة عندها عشرة.
abstract interface class ImportMatchSource {
  /// بيرجّع الأصناف الموجودة اللي باركودها أو اسمها من ضمن المفاتيح دي.
  Future<List<Product>> findMatches({
    required String companyId,
    required Iterable<String> barcodes,
    required Iterable<String> names,
  });

  /// رصيد الأصناف دي في الفرع، عشان شاشة التأكيد تحسب فرق «رصيد فعلي».
  /// الأصناف اللي مالهاش رصيد مش بترجع.
  Future<Map<String, double>> findStockQuantities({
    required String companyId,
    required String branchId,
    required Iterable<String> productIds,
  });

  /// عدد حركات المخزون اللي اتكتبت قبل كده لنفس اسم الملف — حارس التكرار.
  Future<int> countPreviousRuns({
    required String companyId,
    required String fileName,
  });
}
