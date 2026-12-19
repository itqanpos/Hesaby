// lib/features/product_import/domain/services/contact_match_source.dart

import '../entities/contact_import.dart';

/// مطابقة العملاء/الموردين الموجودين — بالتليفون الأول وبعده الاسم.
///
/// زي الأصناف: بيسأل عن مفاتيح الملف بس، مش بيسحب كل العملاء في الذاكرة.
abstract interface class ContactMatchSource {
  Future<List<ExistingContact>> findMatches({
    required ContactImportKind kind,
    required String companyId,
    required Iterable<String> phones,
    required Iterable<String> names,
  });

  /// عدد السجلات اللي اتستوردت قبل كده بنفس اسم الملف — حارس التكرار.
  Future<int> countPreviousRuns({
    required ContactImportKind kind,
    required String companyId,
    required String fileName,
  });
}

/// كتابة الرصيد الافتتاحي لعميل موجود/جديد.
abstract interface class ContactBalanceWriter {
  Future<void> addCustomerBalance({
    required String companyId,
    required String customerId,
    required double amount,
    required String reason,
    required String notes,
  });
}
