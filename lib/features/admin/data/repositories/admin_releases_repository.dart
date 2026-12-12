// lib/features/admin/data/repositories/admin_releases_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/logger.dart';
import '../models/app_release.dart';

/// Reads and writes the `app_releases` table.
///
/// The versions tab used to query it straight from its widget with its own
/// copy of the [AppRelease] model, and the update banner had a second query.
/// One repository now owns both, so a failure is logged and typed instead of
/// reaching the widget as a raw PostgrestException.
class AdminReleasesRepository {
  const AdminReleasesRepository(this._client);

  final SupabaseClient _client;

  /// Every release of one app, newest build first.
  ///
  /// [app] is `hesaby` by default, which is what the versions tab and the
  /// update banner show. A release recorded for the sales-rep app never shows
  /// up as an update for a Hesaby user.
  Future<List<AppRelease>> listReleases({
    String app = AppRelease.hesaby,
  }) async {
    final List<dynamic> rows;
    try {
      rows = await _client
          .from('app_releases')
          .select()
          .eq('app', app)
          .order('build_number', ascending: false);
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر تحميل قائمة الإصدارات', error, stackTrace);
      throw NetworkException(
        message: 'تعذّر تحميل قائمة الإصدارات.',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    return <AppRelease>[
      for (final dynamic row in rows)
        if (row is Map<String, dynamic>) AppRelease.fromMap(row),
    ];
  }

  /// The newest release, or `null` when the table is empty.
  ///
  /// A failure is logged and answered with `null` on purpose: the update banner
  /// must never stop the app, and "no update" is the safe answer for it.
  Future<AppRelease?> latestRelease({
    String app = AppRelease.hesaby,
  }) async {
    try {
      final Map<String, dynamic>? row = await _client
          .from('app_releases')
          .select()
          .eq('app', app)
          .order('build_number', ascending: false)
          .limit(1)
          .maybeSingle();
      return row == null ? null : AppRelease.fromMap(row);
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر تحميل آخر إصدار (غير حرج)', error, stackTrace);
      return null;
    }
  }

  /// Records a new release.
  ///
  /// [downloadUrl] is the direct link the update prompt opens. It is optional:
  /// a release without one is still recorded, and the prompt tells the user to
  /// contact support instead of showing a button that goes nowhere.
  Future<void> createRelease({
    required String versionName,
    required int buildNumber,
    required bool isMandatory,
    String? releaseNotes,
    String? downloadUrl,
    String app = AppRelease.hesaby,
  }) async {
    final String url = downloadUrl?.trim() ?? '';
    try {
      await _client.from('app_releases').insert(<String, dynamic>{
        'app': app,
        'version_name': versionName,
        'build_number': buildNumber,
        'release_notes': releaseNotes,
        'is_mandatory': isMandatory,
        'download_url': url.isEmpty ? null : url,
      });
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر تسجيل إصدار جديد', error, stackTrace);
      throw NetworkException(
        message: 'تعذّر تسجيل الإصدار الجديد.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }
}
