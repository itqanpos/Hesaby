// lib/features/admin/data/repositories/admin_notifications_repository.dart

import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException, SupabaseClient;

import '../../../../core/errors/app_exception.dart';
import '../../../../core/utils/logger.dart';
import '../models/admin_notification.dart';

/// Reads the platform notifications and marks them read.
class AdminNotificationsRepository {
  const AdminNotificationsRepository(this._client);

  final SupabaseClient _client;

  /// The newest 50 notifications.
  Future<List<AdminNotification>> fetchNotifications() async {
    final List<dynamic> rows;
    try {
      rows = await _client
          .from('admin_notifications')
          .select()
          .order('created_at', ascending: false)
          .limit(50);
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر تحميل الإشعارات', error, stackTrace);
      throw NetworkException(
        message: 'تعذّر تحميل الإشعارات.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
    return <AdminNotification>[
      for (final dynamic row in rows)
        if (row is Map<String, dynamic>) AdminNotification.fromMap(row),
    ];
  }

  /// Marks one notification as read.
  Future<void> markRead(String notificationId) async {
    try {
      await _client
          .from('admin_notifications')
          .update(<String, dynamic>{'is_read': true}).eq('id', notificationId);
    } catch (error, stackTrace) {
      AppLogger.error('تعذّر تعليم الإشعار $notificationId كمقروء', error, stackTrace);
      throw StorageException(
        message: error is PostgrestException
            ? 'تعذّر تعليم الإشعار كمقروء: ${error.message}'
            : 'تعذّر تعليم الإشعار كمقروء.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }
}
