// lib/features/admin/presentation/providers/app_release_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';
import '../../../../core/utils/logger.dart';

import '../../data/models/app_release.dart';
import '../../data/repositories/admin_releases_repository.dart';

// ============================================================================
// Current app info (from pubspec.yaml at build time)
// ============================================================================

/// معلومات إصدار التطبيق الحالي (تُقرأ من pubspec.yaml).
///
/// يُستخدم `buildNumber` للمقارنة مع أحدث إصدار على الخادم.
final currentAppInfoProvider = FutureProvider<PackageInfo>((ref) async {
  return PackageInfo.fromPlatform();
});

// ============================================================================
// Latest release from database
// ============================================================================

/// Repository for the `app_releases` table (null when Supabase is not
/// configured, which the admin screens already treat as "nothing to show").
final Provider<AdminReleasesRepository?> adminReleasesRepositoryProvider =
    Provider<AdminReleasesRepository?>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return client == null ? null : AdminReleasesRepository(client);
});

/// أحدث إصدار مسجل في جدول `app_releases`.
///
/// إذا كان الجدول فارغاً، يُرجع `null`.
final latestReleaseProvider = FutureProvider<AppRelease?>((ref) async {
  final AdminReleasesRepository? repository =
      ref.watch(adminReleasesRepositoryProvider);
  if (repository == null) return null;
  return repository.latestRelease();
});

// ============================================================================
// Update availability (computed)
// ============================================================================

/// نتيجة المقارنة بين الإصدار الحالي وأحدث إصدار على الخادم.
class UpdateInfo {
  const UpdateInfo({
    required this.isAvailable,
    this.latest,
    this.currentBuildNumber,
  });

  /// هل هناك إصدار أحدث من التطبيق الحالي؟
  final bool isAvailable;

  /// أحدث إصدار على الخادم (إن وُجد).
  final AppRelease? latest;

  /// رقم البناء الحالي للتطبيق (من pubspec.yaml).
  final int? currentBuildNumber;

  const UpdateInfo.noUpdate()
      : isAvailable = false,
        latest = null,
        currentBuildNumber = null;
}

/// يُرجع معلومات التحديث إذا كان هناك إصدار أحدث متاح.
final updateAvailableProvider = FutureProvider<UpdateInfo>((ref) async {
  try {
    final PackageInfo current =
        await ref.watch(currentAppInfoProvider.future);
    final AppRelease? latest =
        await ref.watch(latestReleaseProvider.future);

    if (latest == null) {
      return const UpdateInfo.noUpdate();
    }

    final int currentBuild = int.tryParse(current.buildNumber) ?? 0;

    return UpdateInfo(
      isAvailable: latest.buildNumber > currentBuild,
      latest: latest,
      currentBuildNumber: currentBuild,
    );
  } on Object catch (error, stackTrace) {
    AppLogger.error('Failed to compute update availability', error, stackTrace);
    return const UpdateInfo.noUpdate();
  }
});
