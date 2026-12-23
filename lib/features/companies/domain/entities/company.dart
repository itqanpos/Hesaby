// lib/features/companies/domain/entities/company.dart

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';

/// Represents a tenant company inside HESABI.
@immutable
class Company extends Equatable {
  const Company({
    required this.id,
    required this.name,
    required this.currency,
    required this.timezone,
    required this.isActive,
    required this.createdAt,
    required this.updatedAt,
    this.legalName,
    this.phone,
    this.email,
    this.address,
    this.taxNumber,
    this.commercialRegister,
    this.subscriptionStatus = 'trial',
    this.trialEndsAt,
    this.subscriptionStartedAt,
    this.planId,
    this.billingCycle,
    this.subscribedUntil,
    this.isLifetime = false,
    this.isSuspended = false,
    this.suspensionReason,
    this.maxUsers = 5,
    this.maxBranches = 1,
    this.creditLimitMode = 'warn',
    this.payrollDayBasis = 'fixed_30',
    this.payrollFixedDays = 30,
    this.overtimeMultiplier = 1.5,
    this.absenceDayFactor = 1,
    this.unpaidLeaveFactor = 1,
  });

  final String id;
  final String name;
  final String? legalName;
  final String? phone;
  final String? email;
  final String? address;

  /// Tax registration number (الرقم الضريبي).
  final String? taxNumber;

  /// Commercial register number (السجل التجاري).
  final String? commercialRegister;

  final String currency;
  final String timezone;
  final bool isActive;
  final DateTime createdAt;
  final DateTime updatedAt;

  // ---- Subscription ----

  final String subscriptionStatus;
  final DateTime? trialEndsAt;
  final DateTime? subscriptionStartedAt;
  final String? planId;
  final String? billingCycle;
  final DateTime? subscribedUntil;

  /// A licence with no end date (مدى الحياة).
  final bool isLifetime;

  // ---- Suspension & Limits ----

  final bool isSuspended;
  final String? suspensionReason;
  final int maxUsers;

  /// `companies.credit_limit_mode`: `warn` = تحذير بس، `block` = منع البيع.
  final String creditLimitMode;

  /// `companies.payroll_day_basis`: `fixed_30` أو `month_days`.
  final String payrollDayBasis;

  /// `companies.payroll_fixed_days`: أيام الأساس في وضع `fixed_30`.
  final int payrollFixedDays;

  /// `companies.overtime_multiplier`: معامل ساعة الإضافي.
  final double overtimeMultiplier;

  /// `companies.absence_day_factor`: خصم يوم الغياب كمعامل من أجر اليوم.
  final double absenceDayFactor;

  /// `companies.unpaid_leave_factor`: خصم يوم الإجازة غير المدفوعة.
  final double unpaidLeaveFactor;

  /// هل الشركة بتمنع البيع اللي بيعدّي حد الائتمان؟
  bool get blocksOverCreditLimit => creditLimitMode == 'block';
  final int maxBranches;

  // ---------------------------------------------------------------------------
  // Convenience
  // ---------------------------------------------------------------------------

  bool get hasTaxNumber =>
      taxNumber != null && taxNumber!.trim().isNotEmpty;

  bool get hasCommercialRegister =>
      commercialRegister != null && commercialRegister!.trim().isNotEmpty;

  // ---------------------------------------------------------------------------
  // copyWith
  // ---------------------------------------------------------------------------

  Company copyWith({
    String? name,
    String? legalName,
    bool clearLegalName = false,
    String? phone,
    bool clearPhone = false,
    String? email,
    bool clearEmail = false,
    String? address,
    bool clearAddress = false,
    String? taxNumber,
    bool clearTaxNumber = false,
    String? commercialRegister,
    bool clearCommercialRegister = false,
    String? currency,
    String? timezone,
    bool? isActive,
    DateTime? updatedAt,
    bool? isLifetime,
    // Suspension & Limits
    bool? isSuspended,
    String? suspensionReason,
    bool clearSuspensionReason = false,
    int? maxUsers,
    String? creditLimitMode,
    String? payrollDayBasis,
    int? payrollFixedDays,
    double? overtimeMultiplier,
    double? absenceDayFactor,
    double? unpaidLeaveFactor,
    int? maxBranches,
  }) {
    return Company(
      id: id,
      name: name ?? this.name,
      legalName: clearLegalName ? null : (legalName ?? this.legalName),
      phone: clearPhone ? null : (phone ?? this.phone),
      email: clearEmail ? null : (email ?? this.email),
      address: clearAddress ? null : (address ?? this.address),
      taxNumber: clearTaxNumber ? null : (taxNumber ?? this.taxNumber),
      commercialRegister: clearCommercialRegister
          ? null
          : (commercialRegister ?? this.commercialRegister),
      currency: currency ?? this.currency,
      timezone: timezone ?? this.timezone,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      subscriptionStatus: subscriptionStatus,
      trialEndsAt: trialEndsAt,
      subscriptionStartedAt: subscriptionStartedAt,
      planId: planId,
      billingCycle: billingCycle,
      subscribedUntil: subscribedUntil,
      isLifetime: isLifetime ?? this.isLifetime,
      isSuspended: isSuspended ?? this.isSuspended,
      suspensionReason:
          clearSuspensionReason ? null : (suspensionReason ?? this.suspensionReason),
      maxUsers: maxUsers ?? this.maxUsers,
      creditLimitMode: creditLimitMode ?? this.creditLimitMode,
      payrollDayBasis: payrollDayBasis ?? this.payrollDayBasis,
      payrollFixedDays: payrollFixedDays ?? this.payrollFixedDays,
      overtimeMultiplier: overtimeMultiplier ?? this.overtimeMultiplier,
      absenceDayFactor: absenceDayFactor ?? this.absenceDayFactor,
      unpaidLeaveFactor: unpaidLeaveFactor ?? this.unpaidLeaveFactor,
      maxBranches: maxBranches ?? this.maxBranches,
    );
  }

  @override
  List<Object?> get props => <Object?>[
        id,
        name,
        legalName,
        phone,
        email,
        address,
        taxNumber,
        commercialRegister,
        currency,
        timezone,
        isActive,
        createdAt,
        updatedAt,
        subscriptionStatus,
        trialEndsAt,
        subscriptionStartedAt,
        planId,
        billingCycle,
        subscribedUntil,
        isLifetime,
        isSuspended,
        suspensionReason,
        maxUsers,
        creditLimitMode,
        payrollDayBasis,
        payrollFixedDays,
        overtimeMultiplier,
        absenceDayFactor,
        unpaidLeaveFactor,
        maxBranches,
      ];

  @override
  String toString() =>
      'Company(id: $id, name: $name, isActive: $isActive, '
      'subscriptionStatus: $subscriptionStatus, planId: $planId, '
      'isSuspended: $isSuspended, maxUsers: $maxUsers, maxBranches: $maxBranches)';
}
