// lib/features/admin/data/models/admin_company_directory.dart

import 'package:flutter/foundation.dart';

/// A subscription plan row from `subscription_plans`.
@immutable
class AdminSubscriptionPlan {
  const AdminSubscriptionPlan({
    required this.id,
    required this.name,
    required this.label,
    required this.price,
    this.durationDays,
  });

  final String id;
  final String name;
  final String label;
  final double price;
  final int? durationDays;

  factory AdminSubscriptionPlan.fromMap(Map<String, dynamic> map) {
    return AdminSubscriptionPlan(
      id: map['id'] as String,
      name: map['name'] as String,
      label: map['label'] as String,
      price: (map['price'] as num).toDouble(),
      durationDays: map['duration_days'] as int?,
    );
  }
}

/// The end date a company gets when it renews [plan].
///
/// A company that still has time left keeps it: the plan's days are added to
/// [currentEnd]. An expired or missing end date restarts from [now]. Plans
/// without a duration (lifetime licences) return null, meaning "no end date".
DateTime? subscriptionExpiryFor({
  required AdminSubscriptionPlan plan,
  required DateTime now,
  DateTime? currentEnd,
}) {
  final int? days = plan.durationDays;
  if (days == null) return null;
  final DateTime base =
      (currentEnd != null && currentEnd.isAfter(now)) ? currentEnd : now;
  return base.add(Duration(days: days));
}

/// A `companies` row as the admin directory lists it.
@immutable
class AdminCompanyDirectoryEntry {
  const AdminCompanyDirectoryEntry({
    required this.id,
    required this.name,
    required this.isActive,
    required this.subscriptionStatus,
    required this.createdAt,
    this.phone,
    this.suspensionReason,
    this.subscriptionEnd,
  });

  final String id;
  final String name;
  final bool isActive;
  final String subscriptionStatus;
  final DateTime createdAt;
  final String? phone;
  final String? suspensionReason;
  final DateTime? subscriptionEnd;

  factory AdminCompanyDirectoryEntry.fromMap(Map<String, dynamic> map) {
    return AdminCompanyDirectoryEntry(
      id: map['id'] as String,
      name: map['name'] as String? ?? 'شركة بدون اسم',
      isActive: map['is_active'] as bool? ?? true,
      subscriptionStatus: map['subscription_status'] as String? ?? 'trial',
      createdAt: _parseDate(map['created_at']) ?? DateTime.now(),
      phone: map['phone'] as String?,
      suspensionReason: map['suspension_reason'] as String?,
      subscriptionEnd: _parseDate(map['subscription_end']),
    );
  }

  /// Postgres hands timestamps back as ISO strings, sometimes with a space
  /// separator or a bare `+00` suffix that [DateTime.tryParse] rejects.
  /// Returns null when the value is missing or unreadable, so a broken date
  /// shows as "no date" instead of silently becoming "now".
  static DateTime? _parseDate(Object? value) {
    if (value is DateTime) return value.toLocal();
    if (value is! String) return null;
    DateTime? parsed = DateTime.tryParse(value);
    if (parsed == null) {
      String normalized = value.trim();
      if (normalized.contains(' ')) normalized = normalized.replaceFirst(' ', 'T');
      if (normalized.endsWith('+00')) {
        normalized = normalized.replaceAll('+00', 'Z');
      }
      parsed = DateTime.tryParse(normalized);
    }
    return parsed?.toLocal();
  }
}

/// One row of `subscription_payments`, as the payments dialog lists it.
@immutable
class AdminCompanyPayment {
  const AdminCompanyPayment({
    required this.amount,
    required this.createdAt,
    required this.method,
    this.notes,
  });

  final double amount;
  final DateTime createdAt;
  final String method;
  final String? notes;

  factory AdminCompanyPayment.fromMap(Map<String, dynamic> map) {
    final Object? rawDate = map['created_at'];
    final DateTime createdAt = rawDate is String
        ? (DateTime.tryParse(rawDate)?.toLocal() ?? DateTime.now())
        : DateTime.now();
    return AdminCompanyPayment(
      amount: (map['amount'] as num?)?.toDouble() ?? 0,
      createdAt: createdAt,
      method: map['payment_method'] as String? ?? '',
      notes: map['notes'] as String?,
    );
  }

  /// Arabic label for the stored payment method.
  ///
  /// Unknown values are shown as they came from the database rather than
  /// hidden, so a new method added server-side is visible before the app
  /// learns its label.
  String get methodLabel {
    switch (method) {
      case 'cash':
        return 'نقدي';
      case 'card':
        return 'بطاقة';
      case 'bank':
        return 'تحويل بنكي';
      default:
        return method;
    }
  }
}
