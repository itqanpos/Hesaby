// lib/features/admin/data/repositories/admin_audit_log_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/logger.dart';
import '../models/admin_audit_log_entry.dart';

/// Reads the newest administrative actions.
class AdminAuditLogRepository {
  const AdminAuditLogRepository(this._client);

  final SupabaseClient _client;

  /// The newest 100 audit rows.
  Future<List<AdminAuditLogEntry>> fetchLogs() async {
    final List<dynamic> rows;
    try {
      rows = await _client
          .from('audit_logs')
          .select()
          .order('created_at', ascending: false)
          .limit(100);
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر تحميل سجل التدقيق', error, stackTrace);
      throw NetworkException(
        message: 'تعذّر تحميل سجل التدقيق.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
    return <AdminAuditLogEntry>[
      for (final dynamic row in rows)
        if (row is Map<String, dynamic>) AdminAuditLogEntry.fromMap(row),
    ];
  }
}
