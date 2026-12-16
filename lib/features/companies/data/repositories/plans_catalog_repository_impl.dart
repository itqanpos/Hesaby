// lib/features/companies/data/repositories/plans_catalog_repository_impl.dart

import 'package:supabase_flutter/supabase_flutter.dart' as supabase;

import '../../domain/entities/plan_offer.dart';
import '../../domain/repositories/plans_catalog_repository.dart';
import '../datasources/plans_catalog_remote_datasource.dart';

/// تنفيذ [PlansCatalogRepository] فوق Supabase.
///
/// أي فشل بيتحوّل لـ[PlansCatalogException] بنوع آمن؛ رسائل الباك-إند الخام
/// ما بتوصلش للواجهة.
class PlansCatalogRepositoryImpl implements PlansCatalogRepository {
  const PlansCatalogRepositoryImpl(this._remoteDataSource);

  final PlansCatalogRemoteDataSource _remoteDataSource;

  @override
  Future<List<PlanOffer>> loadCatalog() async {
    try {
      final List<Map<String, dynamic>> rows = await _remoteDataSource
          .fetchCatalog();
      return rows.map(PlanOffer.fromMap).toList(growable: false);
    } on Object catch (error, stackTrace) {
      throw _map(error, stackTrace);
    }
  }

  PlansCatalogException _map(Object error, StackTrace stackTrace) {
    if (error is PlansCatalogException) return error;

    if (error is supabase.PostgrestException) {
      final String code = error.code ?? '';
      if (code == '28000' || code == '42501') {
        return PlansCatalogException(
          type: PlansCatalogFailureType.unauthorized,
          cause: error,
          stackTrace: stackTrace,
        );
      }
      return PlansCatalogException(
        type: PlansCatalogFailureType.unknown,
        cause: error,
        stackTrace: stackTrace,
      );
    }

    if (error is FormatException) {
      return PlansCatalogException(
        type: PlansCatalogFailureType.invalidResponse,
        cause: error,
        stackTrace: stackTrace,
      );
    }

    return PlansCatalogException(
      type: PlansCatalogFailureType.network,
      cause: error,
      stackTrace: stackTrace,
    );
  }
}
