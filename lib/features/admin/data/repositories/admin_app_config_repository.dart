// lib/features/admin/data/repositories/admin_app_config_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/logger.dart';
import '../models/admin_app_config.dart';

/// Reads and writes the `app_config` singleton row.
class AdminAppConfigRepository {
  const AdminAppConfigRepository(this._client);

  static const String _singletonId = 'singleton';
  static const Duration _timeout = Duration(seconds: 5);

  final SupabaseClient _client;

  /// The stored config, or `null` when the row does not exist yet.
  ///
  /// A failure is logged and answered with `null`: the caller falls back to
  /// [AdminAppConfig.defaults], because a missing config must never stop the
  /// app from opening.
  Future<AdminAppConfig?> fetch() async {
    try {
      final Map<String, dynamic>? row = await _client
          .from('app_config')
          .select()
          .eq('id', _singletonId)
          .maybeSingle()
          .timeout(_timeout);
      return row == null ? null : AdminAppConfig.fromMap(row);
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر تحميل إعدادات التطبيق (غير حرج)', error, stackTrace);
      return null;
    }
  }

  /// Saves the config. Throws when the write fails: the admin has to know the
  /// setting was not stored.
  Future<void> save(AdminAppConfig config) async {
    try {
      await _client
          .from('app_config')
          .update(config.toMap())
          .eq('id', _singletonId);
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر حفظ إعدادات التطبيق', error, stackTrace);
      throw NetworkException(
        message: 'تعذّر حفظ إعدادات التطبيق.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }
}
