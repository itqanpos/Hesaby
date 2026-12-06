// lib/features/admin/data/models/support_ticket.dart

import 'package:flutter/foundation.dart';

import 'admin_dates.dart';

/// A support ticket as the admin list shows it.
@immutable
class AdminSupportTicket {
  const AdminSupportTicket({
    required this.id,
    required this.subject,
    required this.description,
    required this.status,
    required this.priority,
    required this.createdAt,
    this.companyName,
  });

  final String id;
  final String subject;
  final String description;
  final String status;
  final String priority;
  final DateTime createdAt;
  final String? companyName;

  factory AdminSupportTicket.fromMap(Map<String, dynamic> map) {
    return AdminSupportTicket(
      id: map['id'] as String,
      subject: map['subject'] as String? ?? 'بدون عنوان',
      description: map['description'] as String? ?? '',
      status: map['status'] as String? ?? 'new',
      priority: map['priority'] as String? ?? 'medium',
      createdAt: parseAdminDate(map['created_at']) ?? DateTime.now(),
      companyName: _companyName(map['companies']),
    );
  }

  /// The joined `companies(name)` row, when the query asked for it.
  static String? _companyName(Object? value) =>
      value is Map ? value['name'] as String? : null;

  /// Arabic label for the stored status. An unknown status shows as stored
  /// rather than disappearing, so a new state added server-side is visible.
  String get statusLabel {
    switch (status) {
      case 'new':
        return 'جديدة';
      case 'in_progress':
        return 'قيد المعالجة';
      case 'resolved':
        return 'تم الحل';
      default:
        return status;
    }
  }

  String get priorityLabel {
    switch (priority) {
      case 'high':
        return 'عالية';
      case 'medium':
        return 'متوسطة';
      case 'low':
        return 'منخفضة';
      default:
        return priority;
    }
  }
}

/// One message in a ticket thread.
@immutable
class AdminTicketReply {
  const AdminTicketReply({
    required this.id,
    required this.message,
    required this.isAdminReply,
    required this.createdAt,
  });

  final String id;
  final String message;
  final bool isAdminReply;
  final DateTime createdAt;

  factory AdminTicketReply.fromMap(Map<String, dynamic> map) {
    return AdminTicketReply(
      id: map['id'] as String,
      message: map['message'] as String? ?? '',
      isAdminReply: map['is_admin_reply'] as bool? ?? false,
      createdAt: parseAdminDate(map['created_at']) ?? DateTime.now(),
    );
  }
}
