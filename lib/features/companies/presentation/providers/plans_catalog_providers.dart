// lib/features/companies/presentation/providers/plans_catalog_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';
import '../../../../core/utils/logger.dart';
import '../../data/datasources/plans_catalog_remote_datasource.dart';
import '../../data/repositories/plans_catalog_repository_impl.dart';
import '../../domain/entities/plan_offer.dart';
import '../../domain/repositories/plans_catalog_repository.dart';

/// مستودع كتالوج الباقات.
final Provider<PlansCatalogRepository> plansCatalogRepositoryProvider =
    Provider<PlansCatalogRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return PlansCatalogRepositoryImpl(PlansCatalogRemoteDataSource(client));
});

/// الباقات النشطة اللي التطبيق بيعرضها.
///
/// أي فشل بيتسجل ويتعاد رميه، فالصفحة بتفضل تعرض حالة الخطأ بدل قائمة فاضية
/// توحي إن مفيش باقات.
final AutoDisposeFutureProvider<List<PlanOffer>> plansCatalogProvider =
    FutureProvider.autoDispose<List<PlanOffer>>((ref) async {
  try {
    return await ref.read(plansCatalogRepositoryProvider).loadCatalog();
  } on PlansCatalogException catch (error, stackTrace) {
    AppLogger.error('Failed to load the plans catalog', error, stackTrace);
    rethrow;
  }
});

/// نفس الباقات مجمّعة (باقة واحدة بكل دوراتها) للعرض.
final Provider<List<PlanPackage>> planPackagesProvider =
    Provider<List<PlanPackage>>((ref) {
  final AsyncValue<List<PlanOffer>> catalog = ref.watch(
    plansCatalogProvider,
  );
  return catalog.maybeWhen(
    data: groupPlans,
    orElse: () => const <PlanPackage>[],
  );
});
