// lib/features/product_import/presentation/providers/contact_import_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../sales/presentation/providers/sales_providers.dart';
import '../../../suppliers/presentation/providers/supplier_providers.dart';
import '../../data/contact_import_executor.dart';
import '../../data/services/supabase_contact_match_source.dart';
import '../../domain/services/contact_match_source.dart';

/// مطابقة العملاء/الموردين من القاعدة — بمفاتيح الملف بس.
final Provider<ContactMatchSource> contactMatchSourceProvider =
    Provider<ContactMatchSource>((Ref ref) {
  return const SupabaseContactMatchSource();
});

/// كتابة الرصيد الافتتاحي للعميل.
final Provider<ContactBalanceWriter> contactBalanceWriterProvider =
    Provider<ContactBalanceWriter>((Ref ref) {
  return const SupabaseContactBalanceWriter();
});

/// تنفيذ استيراد العملاء/الموردين.
final Provider<ContactImportExecutor> contactImportExecutorProvider =
    Provider<ContactImportExecutor>((Ref ref) {
  return SupabaseContactImportExecutor(
    customers: ref.watch(customerRepositoryProvider),
    suppliers: ref.watch(supplierRepositoryProvider),
    balances: ref.watch(contactBalanceWriterProvider),
  );
});
