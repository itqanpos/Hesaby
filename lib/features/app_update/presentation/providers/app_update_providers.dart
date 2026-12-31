// lib/features/app_update/presentation/providers/app_update_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';
import '../../../../core/utils/logger.dart';
import '../../data/app_release_repository.dart';
import '../../domain/app_release.dart';

final Provider<AppReleaseRepository> appReleaseRepositoryProvider =
    Provider<AppReleaseRepository>((Ref ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return AppReleaseRepository(client);
});

/// رقم البناء المتثبّت فعلًا على الجهاز (versionCode على أندرويد).
///
/// مش رقم مكتوب في الكود: بيجي من المنصة، عشان المقارنة مع `app_releases`
/// تبقى صح مهما اتبنى الإصدار.
final FutureProvider<int?> installedBuildNumberProvider =
    FutureProvider<int?>((Ref ref) async {
  try {
    final PackageInfo info = await PackageInfo.fromPlatform();
    return int.tryParse(info.buildNumber.trim());
  } on Object catch (error, stackTrace) {
    AppLogger.error('تعذّر قراءة رقم بناء التطبيق', error, stackTrace);
    return null;
  }
});

/// الإصدار اللي المفروض المستخدم يشوفه — أو null لو هو على الأحدث.
final FutureProvider<AppRelease?> pendingAppUpdateProvider =
    FutureProvider<AppRelease?>((Ref ref) async {
  final int? installed = await ref.watch(installedBuildNumberProvider.future);
  if (installed == null || installed <= 0) return null;

  final AppRelease? latest =
      await ref.watch(appReleaseRepositoryProvider).latestPublished();
  if (latest == null || !latest.hasDownloadUrl) return null;
  if (!latest.isNewerThan(installed)) return null;
  return latest;
});
