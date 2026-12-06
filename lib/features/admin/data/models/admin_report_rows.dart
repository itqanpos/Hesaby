// lib/features/admin/data/models/admin_report_rows.dart

import 'package:flutter/foundation.dart';

/// One company line of the companies report.
@immutable
class AdminCompanyReportRow {
  const AdminCompanyReportRow({
    required this.name,
    required this.isActive,
    this.createdAt,
    this.phone,
    this.subscriptionStatus,
  });

  final String name;
  final bool isActive;
  final DateTime? createdAt;
  final String? phone;
  final String? subscriptionStatus;

  factory AdminCompanyReportRow.fromMap(Map<String, dynamic> map) {
    return AdminCompanyReportRow(
      name: map['name'] as String? ?? '',
      isActive: map['is_active'] as bool? ?? false,
      createdAt: parseAdminDate(map['created_at']),
      phone: map['phone'] as String?,
      subscriptionStatus: map['subscription_status'] as String?,
    );
  }
}

/// One payment line of the revenue report.
@immutable
class AdminRevenueReportRow {
  const AdminRevenueReportRow({
    required this.amount,
    this.paidAt,
    this.companyName,
    this.planLabel,
    this.notes,
  });

  final double? amount;
  final DateTime? paidAt;
  final String? companyName;
  final String? planLabel;
  final String? notes;

  factory AdminRevenueReportRow.fromMap(Map<String, dynamic> map) {
    final Map<String, dynamic>? company = _nested(map['companies']);
    final Map<String, dynamic>? plan = _nested(map['subscription_plans']);
    return AdminRevenueReportRow(
      amount: (map['amount'] as num?)?.toDouble(),
      // The report has always read `payment_date`; rows written by the
      // renewal dialog leave it empty, which shows as a blank date column.
      paidAt: parseAdminDate(map['payment_date']),
      companyName: company?['name'] as String?,
      planLabel: plan?['label'] as String?,
      notes: map['notes'] as String?,
    );
  }

  static Map<String, dynamic>? _nested(Object? value) =>
      value is Map<String, dynamic> ? value : null;
}

/// One user line of the users report.
@immutable
class AdminUserReportRow {
  const AdminUserReportRow({
    required this.isPlatformAdmin,
    required this.isBanned,
    this.fullName,
    this.email,
    this.createdAt,
  });

  final bool isPlatformAdmin;
  final bool isBanned;
  final String? fullName;
  final String? email;
  final DateTime? createdAt;

  factory AdminUserReportRow.fromMap(Map<String, dynamic> map) {
    return AdminUserReportRow(
      isPlatformAdmin: map['is_platform_admin'] as bool? ?? false,
      isBanned: map['banned_until'] != null,
      fullName: map['full_name'] as String?,
      email: map['email'] as String?,
      createdAt: parseAdminDate(map['created_at']),
    );
  }
}

/// Postgres timestamps reach the app as ISO strings, sometimes with a space
/// separator or a bare `+00` suffix that [DateTime.tryParse] rejects.
/// Returns null when the value is missing or unreadable so a broken date
/// prints as blank instead of the current time.
DateTime? parseAdminDate(Object? value) {
  if (value is DateTime) return value.toLocal();
  if (value is! String) return null;
  DateTime? parsed = DateTime.tryParse(value);
  if (parsed == null) {
    String normalized = value.trim();
    if (normalized.contains(' ')) {
      normalized = normalized.replaceFirst(' ', 'T');
    }
    if (normalized.endsWith('+00')) {
      normalized = normalized.replaceAll('+00', 'Z');
    }
    parsed = DateTime.tryParse(normalized);
  }
  return parsed?.toLocal();
}
