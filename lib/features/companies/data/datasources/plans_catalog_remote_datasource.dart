// lib/features/companies/data/datasources/plans_catalog_remote_datasource.dart

import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

/// قراءة كتالوج الباقات من دالة `app_plans_catalog()` على السيرفر.
///
/// الدالة بترجع الباقات النشطة بس، وبحقول محددة — التطبيق مش بيقرا الجدول
/// مباشرة، فالسياسة الحالية (مدير المنصة فقط) بتفضل زي ما هي.
class PlansCatalogRemoteDataSource {
  const PlansCatalogRemoteDataSource(this._client);

  final SupabaseClient? _client;

  bool get isAvailable => _client != null;

  Future<List<Map<String, dynamic>>> fetchCatalog() async {
    final SupabaseClient client = _requireClient();

    final dynamic response = await client.rpc('app_plans_catalog');

    if (response is! List) {
      throw const FormatException('app_plans_catalog did not return a list');
    }

    final List<Map<String, dynamic>> rows = <Map<String, dynamic>>[];
    for (final dynamic item in response) {
      if (item is Map) {
        rows.add(Map<String, dynamic>.from(item));
      }
    }
    return rows;
  }

  SupabaseClient _requireClient() {
    final SupabaseClient? client = _client;
    if (client == null) {
      throw StateError('Supabase client is not initialised.');
    }
    return client;
  }
}
