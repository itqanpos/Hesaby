// lib/features/admin/data/models/admin_notification.dart

import 'package:flutter/foundation.dart';

import 'admin_dates.dart';

/// One row of `admin_notifications`.
@immutable
class AdminNotification {
  const AdminNotification({
    required this.id,
    required this.title,
    required this.message,
    required this.type,
    required this.isRead,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String message;
  final String type;
  final bool isRead;
  final DateTime createdAt;

  factory AdminNotification.fromMap(Map<String, dynamic> map) {
    return AdminNotification(
      id: map['id'] as String,
      title: map['title'] as String? ?? '',
      message: map['message'] as String? ?? '',
      type: map['type'] as String? ?? 'system',
      isRead: map['is_read'] as bool? ?? false,
      createdAt: parseAdminDate(map['created_at']) ?? DateTime.now(),
    );
  }
}
