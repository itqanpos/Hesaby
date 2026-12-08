// lib/features/notifications/data/models/company_notification.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

/// How loud a notification is. Drives its colour in the inbox.
enum NotificationSeverity {
  info,
  warning,
  critical;

  /// Maps the database value. Anything unknown is treated as [info] so a new
  /// kind of alert added later still renders instead of crashing the page.
  static NotificationSeverity fromValue(String? raw) {
    switch (raw) {
      case 'warning':
        return NotificationSeverity.warning;
      case 'critical':
        return NotificationSeverity.critical;
      default:
        return NotificationSeverity.info;
    }
  }
}

/// One row of `public.notifications`, as returned by `my_notifications`.
///
/// A notification belongs to a company, not to a single user: every member of
/// the company sees it, and [isRead] is the signed-in user's own read state
/// (`notification_reads`), not the company's.
@immutable
class CompanyNotification extends Equatable {
  const CompanyNotification({
    required this.id,
    required this.companyId,
    required this.type,
    required this.severity,
    required this.title,
    required this.body,
    required this.route,
    required this.entityId,
    required this.createdAt,
    required this.isRead,
  });

  factory CompanyNotification.fromMap(Map<String, dynamic> map) {
    return CompanyNotification(
      id: map['id'] as String,
      companyId: map['company_id'] as String? ?? '',
      type: map['type'] as String? ?? 'info',
      severity: NotificationSeverity.fromValue(map['severity'] as String?),
      title: map['title'] as String? ?? '',
      body: map['body'] as String?,
      route: map['route'] as String?,
      entityId: map['entity_id'] as String?,
      createdAt: _parseDate(map['created_at']) ?? DateTime.now(),
      isRead: map['is_read'] as bool? ?? false,
    );
  }

  final String id;
  final String companyId;

  /// Alert kind: `low_stock`, `out_of_stock`, `unpaid_sales`,
  /// `subscription_expiring`, or any future kind.
  final String type;

  final NotificationSeverity severity;
  final String title;

  /// Second line of the alert. Optional.
  final String? body;

  /// App route name to open when the row is tapped (`inventory`, `sales`,
  /// `subscription`, …). `null` means the notification has no destination.
  final String? route;

  /// The row the alert is about (a product id, …), when there is one.
  final String? entityId;

  final DateTime createdAt;
  final bool isRead;

  CompanyNotification copyWith({bool? isRead}) {
    return CompanyNotification(
      id: id,
      companyId: companyId,
      type: type,
      severity: severity,
      title: title,
      body: body,
      route: route,
      entityId: entityId,
      createdAt: createdAt,
      isRead: isRead ?? this.isRead,
    );
  }

  static DateTime? _parseDate(Object? raw) {
    if (raw is! String || raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }

  @override
  List<Object?> get props => <Object?>[
        id,
        companyId,
        type,
        severity,
        title,
        body,
        route,
        entityId,
        createdAt,
        isRead,
      ];
}
