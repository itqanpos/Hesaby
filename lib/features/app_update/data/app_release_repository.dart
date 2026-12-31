// lib/features/app_update/data/app_release_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException, SupabaseClient;

import '../../../../core/utils/logger.dart';
import '../domain/app_release.dart';

/// بيقرأ آخر إصدار منشور من `app_releases`.
///
/// الأفضلية للي اللوحة علّمته «آخر إصدار» (`is_latest`)، ولو مفيش، أعلى رقم
/// بناء منشور. أي فشل بيرجع null: التطبيق مايتقفلش عشان فحص تحديث.
class AppReleaseRepository {
  const AppReleaseRepository(this._client);

  final SupabaseClient? _client;

  Future<AppRelease?> latestPublished({String app = 'hesaby'}) async {
    final SupabaseClient? client = _client;
    if (client == null) return null;
    try {
      final Map<String, dynamic>? row = await client
          .from('app_releases')
          .select('id,app,version_name,build_number,release_notes,'
              'download_url,is_mandatory,is_published,is_latest,file_size_bytes')
          .eq('app', app)
          .eq('is_published', true)
          .order('is_latest', ascending: false)
          .order('build_number', ascending: false)
          .limit(1)
          .maybeSingle();
      if (row == null) return null;
      return AppRelease.fromMap(row);
    } on PostgrestException catch (error, stackTrace) {
      AppLogger.error('تعذّر قراءة آخر إصدار منشور', error, stackTrace);
      return null;
    }
  }
}
