// lib/features/admin/data/models/admin_audit_log_entry.dart

import 'package:flutter/foundation.dart';

import 'admin_dates.dart';

/// One row of `audit_logs` as the admin audit tab renders it.
///
/// Named apart from the `AuditLogEntry` in `audit_logs_provider.dart`, which
/// models a different, paginated view of the same table.
@immutable
class AdminAuditLogEntry {
  const AdminAuditLogEntry({
    required this.id,
    required this.actorEmail,
    required this.action,
    required this.entityType,
    required this.createdAt,
    this.entityLabel,
    this.reason,
    this.metadata,
  });

  final String id;
  final String actorEmail;
  final String action;
  final String entityType;
  final DateTime createdAt;
  final String? entityLabel;
  final String? reason;
  final Map<String, dynamic>? metadata;

  factory AdminAuditLogEntry.fromMap(Map<String, dynamic> map) {
    return AdminAuditLogEntry(
      id: map['id'] as String,
      actorEmail: map['actor_email'] as String? ?? 'غير معروف',
      action: map['action'] as String? ?? 'حركة غير مسماة',
      entityType: map['entity_type'] as String? ?? '',
      createdAt: parseAdminDate(map['created_at']) ?? DateTime.now(),
      entityLabel: map['entity_label'] as String?,
      reason: map['reason'] as String?,
      metadata: map['metadata'] is Map<String, dynamic>
          ? map['metadata'] as Map<String, dynamic>
          : null,
    );
  }
}
