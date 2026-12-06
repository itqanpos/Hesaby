// lib/features/admin/data/repositories/admin_overview_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/logger.dart';

/// Reads the platform-wide summaries the admin dashboard shows.
///
/// The two RPCs and the unread-notification count used to be written straight
/// inside the admin widgets: a failure surfaced as an untyped exception the
/// widget formatted itself, and nothing was logged. Every call now leaves a
/// log line and throws an [AppException] the UI can show.
class AdminOverviewRepository {
  const AdminOverviewRepository(this._client);

  final SupabaseClient _client;

  /// `get_super_admin_overview`: one row of platform totals.
  Future<Map<String, Object?>> fetchPlatformOverview() =>
      _fetchSingleRow('get_super_admin_overview', 'ملخص المنصة');

  /// `get_database_usage`: one row of database usage figures.
  Future<Map<String, Object?>> fetchDatabaseUsage() =>
      _fetchSingleRow('get_database_usage', 'استهلاك قاعدة البيانات');

  /// How many admin notifications are still unread.
  Future<int> countUnreadNotifications() async {
    try {
      final List<dynamic> rows = await _client
          .from('admin_notifications')
          .select('id')
          .eq('is_read', false);
      return rows.length;
    } catch (error, stackTrace) {
      AppLogger.error(
        'تعذّر تحميل عدد الإشعارات غير المقروءة',
        error,
        stackTrace,
      );
      throw NetworkException(
        message: 'تعذّر تحميل عدد الإشعارات.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<Map<String, Object?>> _fetchSingleRow(String rpc, String label) async {
    final Object? response;
    try {
      response = await _client.rpc(rpc);
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر تحميل $label ($rpc)', error, stackTrace);
      throw NetworkException(
        message: 'تعذّر تحميل $label.',
        cause: error,
        stackTrace: stackTrace,
      );
    }

    return singleRowFromRpc(response, rpc: rpc, label: label);
  }
}

/// The one row an admin summary RPC is expected to return.
///
/// Anything else is a server change the screen cannot render, so it fails here
/// with a message the UI can show instead of a cast error deeper in the widget.
Map<String, Object?> singleRowFromRpc(
  Object? response, {
  required String rpc,
  required String label,
}) {
  if (response is! Map) {
    AppLogger.error(
      'استجابة غير صالحة من $rpc (${response.runtimeType})',
    );
    throw UnexpectedException(
      message: 'استجابة غير صالحة من الخادم ($rpc).',
    );
  }
  return Map<String, Object?>.from(response);
}
