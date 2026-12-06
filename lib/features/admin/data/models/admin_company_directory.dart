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

/// The `companies.billing_cycle` value a plan renews on.
///
/// The column holds 'monthly' | 'yearly' | 'lifetime' (what [BillingCycle]
/// and the admin actions dialog read), while a `subscription_plans` row only
/// carries a duration. So the cycle is derived from that duration: no
/// duration means a lifetime licence, a year or more counts as yearly,
/// anything shorter is monthly.
String billingCycleFor(AdminSubscriptionPlan plan) {
  final int? days = plan.durationDays;
  if (days == null) return 'lifetime';
  return days >= 365 ? 'yearly' : 'monthly';
}

/// The `companies` columns a renewal writes (fallback path, and the contract
/// the RPC mirrors).
///
/// `plan_id` is deliberately absent: the live table checks it against
/// ('basic', 'pro') (`companies_plan_id_valid`), and a `subscription_plans`
/// row id is neither. `billing_cycle` is checked against ('monthly',
/// 'yearly'), so a lifetime licence leaves it alone and is carried by
/// `is_lifetime` instead.
Map<String, dynamic> renewalCompanyUpdate({
  required AdminSubscriptionPlan plan,
  DateTime? expiry,
}) {
  final String cycle = billingCycleFor(plan);
  final String? until = expiry?.toUtc().toIso8601String();
  return <String, dynamic>{
    'subscription_status': 'active',
    'subscribed_until': until,
    'subscription_end': until,
    if (cycle != 'lifetime') 'billing_cycle': cycle,
    'is_lifetime': cycle == 'lifetime',
    'is_active': true,
  };
}

/// The note stored on the payment row for a renewal.
///
/// `subscription_payments` has no plan and no expiry column, so the note is
/// the only place the revenue report can learn what was sold and until when.
String renewalNote({required AdminSubscriptionPlan plan, DateTime? expiry}) {
  final String end = expiry == null
      ? 'مدى الحياة'
      : 'ينتهي ${expiry.toUtc().toIso8601String().split('T').first}';
  return 'تجديد — ${plan.label} — $end';
}

/// Arabic wording for `companies.subscription_status`.
///
/// The admin card used to print the raw column value ("الاشتراك: trial"), the
/// one place in the admin area that showed an English enum to the operator.
String subscriptionStatusLabel(String raw) {
  switch (raw) {
    case 'active':
      return 'نشط';
    case 'trial':
      return 'تجربة';
    case 'expired':
      return 'منتهي';
    case 'cancelled':
      return 'ملغى';
    default:
      return raw;
  }
}

/// A `companies.plan_id` value the table accepts, or null for "leave it".
///
/// The live CHECK on the column (`companies_plan_id_valid`) allows only NULL,
/// 'basic' and 'pro'. Anything else is rejected here, before it reaches the
/// database, so a typo cannot turn into a failed renewal.
String? normalizeTier(String? raw) {
  final String value = (raw ?? '').trim();
  if (value.isEmpty) return null;
  if (value == 'basic' || value == 'pro') return value;
  throw ArgumentError.value(raw, 'tier', 'must be null, basic or pro');
}

/// The arguments `admin_renew_subscription` takes.
///
/// Kept as a plain function so the exact payload the RPC receives is testable
/// without a database: the renewal used to be written against columns that do
/// not exist, and nothing in the tests would have caught it.
Map<String, dynamic> renewalRpcParams({
  required String companyId,
  required AdminSubscriptionPlan plan,
  required DateTime? expiry,
  String? tier,
}) {
  final String? checkedTier = normalizeTier(tier);
  return <String, dynamic>{
    'p_company_id': companyId,
    'p_plan_id': plan.id,
    'p_plan_name': plan.label,
    'p_amount': plan.price,
    'p_expiry_date': expiry?.toUtc().toIso8601String(),
    // Sent only when a tier was actually picked. PostgREST resolves the
    // function by the parameter names it receives, so omitting it keeps the
    // five-argument call working on a database that has not run migration 008
    // yet; sending an explicit null would make that call unresolvable.
    if (checkedTier != null) 'p_tier': checkedTier,
  };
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
    this.planId,
    this.subscriptionEnd,
    this.isLifetime = false,
  });

  final String id;
  final String name;
  final bool isActive;
  final String subscriptionStatus;
  final DateTime createdAt;
  final String? phone;
  final String? suspensionReason;

  /// `companies.plan_id` as stored: 'basic', 'pro' or null. It is the tier the
  /// renewal dialog pre-selects, not a `subscription_plans` row id.
  final String? planId;

  /// End of the current paid or trial period: `subscribed_until` for a paid
  /// company, `trial_ends_at` while it is on trial. `subscription_end` is a
  /// parallel column the app does not read, so reading it gave null on every
  /// row and the list showed the raw status instead of a date.
  final DateTime? subscriptionEnd;

  /// A licence with no end date (مدى الحياة): either the `is_lifetime` flag or
  /// the 2100-01-30 sentinel the renewal RPC writes into `subscribed_until`.
  final bool isLifetime;

  factory AdminCompanyDirectoryEntry.fromMap(Map<String, dynamic> map) {
    final DateTime? paidUntil = _parseDate(map['subscribed_until']);
    return AdminCompanyDirectoryEntry(
      id: map['id'] as String,
      name: map['name'] as String? ?? 'شركة بدون اسم',
      isActive: map['is_active'] as bool? ?? true,
      subscriptionStatus: map['subscription_status'] as String? ?? 'trial',
      createdAt: _parseDate(map['created_at']) ?? DateTime.now(),
      phone: map['phone'] as String?,
      suspensionReason: map['suspension_reason'] as String?,
      planId: map['plan_id'] as String?,
      subscriptionEnd: paidUntil ?? _parseDate(map['trial_ends_at']),
      isLifetime: (map['is_lifetime'] as bool? ?? false) ||
          (paidUntil?.year ?? 0) >= 2100,
    );
  }

  /// Postgres hands timestamps back as ISO strings, sometimes with a space
  /// separator or a bare `+00` suffix that [DateTime.tryParse] rejects.
  /// Returns null when the value is missing or unreadable, so a broken date
  /// shows as "no date" instead of silently becoming "now".
  static final RegExp _zoneSuffix = RegExp(r'(?:Z|[+-]\d{2}:?\d{2})$');

  static DateTime? _parseDate(Object? value) {
    if (value is DateTime) return value.toLocal();
    if (value is! String) return null;
    String normalized = value.trim();
    if (normalized.isEmpty) return null;
    if (normalized.contains(' ')) {
      normalized = normalized.replaceFirst(' ', 'T');
    }
    if (normalized.endsWith('+00')) {
      normalized = normalized.replaceAll('+00', 'Z');
    }
    // Postgres hands back timestamptz without a zone once it is a string, and
    // that value is UTC. Parsing it as device-local moved every date by the
    // phone's offset, so the same row read differently in Cairo and in London.
    final bool hasTime = normalized.contains('T') || normalized.contains(':');
    if (hasTime && !_zoneSuffix.hasMatch(normalized)) {
      normalized = '${normalized}Z';
    }
    return DateTime.tryParse(normalized)?.toLocal();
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
    // Same rule as the directory entry: a zone-less timestamp is UTC.
    final DateTime createdAt =
        AdminCompanyDirectoryEntry._parseDate(map['created_at']) ??
            DateTime.now();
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
