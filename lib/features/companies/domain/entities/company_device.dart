// lib/features/companies/domain/entities/company_device.dart

import 'package:equatable/equatable.dart';

/// جهاز مسجّل على شركة.
///
/// الحذف مش بيمسح الصف: بيحط [removedAt]. عشان كده الجهاز اللي اتشال مش
/// بيتعد، ويقدر يرجع تاني لو فيه مكان.
class CompanyDevice extends Equatable {
  const CompanyDevice({
    required this.id,
    required this.companyId,
    required this.deviceKey,
    required this.platform,
    required this.app,
    required this.firstSeenAt,
    this.label,
    this.lastUserId,
    this.lastSeenAt,
    this.removedAt,
  });

  final String id;
  final String companyId;
  final String deviceKey;
  final String platform;
  final String app;
  final DateTime firstSeenAt;
  final String? label;
  final String? lastUserId;
  final DateTime? lastSeenAt;
  final DateTime? removedAt;

  bool get isActive => removedAt == null;

  /// الاسم اللي بيتعرض: اسم الجهاز لو المستخدم سماه، وإلا نوعه.
  String get displayName {
    final String? named = label;
    if (named != null && named.trim().isNotEmpty) {
      return named.trim();
    }
    switch (platform) {
      case 'android':
        return 'تليفون أندرويد';
      case 'ios':
        return 'آيفون';
      case 'web':
        return 'متصفح';
      case 'windows':
        return 'كمبيوتر ويندوز';
      default:
        return 'جهاز';
    }
  }

  factory CompanyDevice.fromMap(Map<String, dynamic> map) {
    return CompanyDevice(
      id: map['id'] as String,
      companyId: map['company_id'] as String,
      deviceKey: (map['device_key'] as String?) ?? '',
      platform: (map['platform'] as String?) ?? 'unknown',
      app: (map['app'] as String?) ?? 'hesaby',
      firstSeenAt: _date(map['first_seen_at']) ?? DateTime.now(),
      label: map['label'] as String?,
      lastUserId: map['last_user_id'] as String?,
      lastSeenAt: _date(map['last_seen_at']),
      removedAt: _date(map['removed_at']),
    );
  }

  static DateTime? _date(Object? value) {
    if (value is DateTime) {
      return value;
    }
    if (value is String) {
      return DateTime.tryParse(value)?.toLocal();
    }
    return null;
  }

  @override
  List<Object?> get props => <Object?>[id, deviceKey, platform, label, lastSeenAt, removedAt];
}

/// نتيجة محاولة تسجيل جهاز — اللي بيرجع من `register_device`.
class DeviceRegistrationResult extends Equatable {
  const DeviceRegistrationResult({
    required this.allowed,
    required this.usage,
    required this.limit,
    this.deviceId,
    this.reactivated = false,
    this.message,
  });

  final bool allowed;
  final int usage;

  /// `null` = بلا حد.
  final int? limit;
  final String? deviceId;
  final bool reactivated;

  /// رسالة الرفض الجاهزة من السيرفر — بتتعرض زي ما هي.
  final String? message;

  factory DeviceRegistrationResult.fromMap(Map<String, dynamic> map) {
    return DeviceRegistrationResult(
      allowed: map['allowed'] == true,
      usage: (map['usage'] as num?)?.toInt() ?? 0,
      limit: (map['limit'] as num?)?.toInt(),
      deviceId: map['device_id'] as String?,
      reactivated: map['reactivated'] == true,
      message: map['message'] as String?,
    );
  }

  @override
  List<Object?> get props => <Object?>[allowed, usage, limit, deviceId, reactivated, message];
}

/// حد واستخدام بند واحد من بنود الباقة.
class PlanLimitItem extends Equatable {
  const PlanLimitItem({required this.usage, this.limit});

  final int usage;
  final int? limit;

  bool get isUnlimited => limit == null;
  bool get isAtLimit => limit != null && usage >= limit!;

  factory PlanLimitItem.fromMap(Map<String, dynamic> map) {
    return PlanLimitItem(
      usage: (map['usage'] as num?)?.toInt() ?? 0,
      limit: (map['limit'] as num?)?.toInt(),
    );
  }

  @override
  List<Object?> get props => <Object?>[usage, limit];
}

/// لقطة الحدود والاستخدام للشركة — من `company_limits_snapshot`.
class CompanyLimitsSnapshot extends Equatable {
  const CompanyLimitsSnapshot({
    required this.users,
    required this.branches,
    required this.reps,
    required this.products,
    required this.devices,
    this.plan,
  });

  final PlanLimitItem users;
  final PlanLimitItem branches;
  final PlanLimitItem reps;
  final PlanLimitItem products;
  final PlanLimitItem devices;
  final String? plan;

  factory CompanyLimitsSnapshot.fromMap(Map<String, dynamic> map) {
    final Map<String, dynamic> items =
        Map<String, dynamic>.from((map['items'] as Map?) ?? <String, dynamic>{});
    PlanLimitItem item(String key) {
      final Map? raw = items[key] as Map?;
      return PlanLimitItem.fromMap(
        raw == null ? <String, dynamic>{} : Map<String, dynamic>.from(raw),
      );
    }

    return CompanyLimitsSnapshot(
      users: item('users'),
      branches: item('branches'),
      reps: item('reps'),
      products: item('products'),
      devices: item('devices'),
      plan: map['plan'] as String?,
    );
  }

  @override
  List<Object?> get props => <Object?>[users, branches, reps, products, devices, plan];
}
