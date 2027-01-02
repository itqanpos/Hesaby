// lib/features/companies/data/company_context_cache.dart
//
// الشركات والفروع على الجهاز.
//
// الإقلاع أوفلاين كان بيوقف هنا: `getMyCompanies` بيرجع خطأ شبكة، فسياق
// الشركة بيفضل `error` والرئيسية بتقول «تعذّر تحميل بيانات الشركات» — يعني
// التطبيق فتح بس ما فيهوش شركة، وكل شاشة بتقول «مفيش شركة مختارة».
//
// الشركة المختارة محفوظة في التفضيلات من زمان؛ الناقص كان قايمة الشركات
// والفروع نفسها. بنحفظها بعد كل قراءة ناجحة، وبنقراها لما الشبكة تقطع.
//
// **مفتاح قايمة الشركات هو `userId`**: القايمة بتاعة المستخدم وصلاحياته، مش
// بتاعة الشركة. الفروع مفتاحها `companyId` لأنها بتاعة الشركة.

import '../../../core/cache/json_local_cache.dart';
import '../domain/entities/branch.dart';
import '../domain/entities/company.dart';
import '../domain/entities/company_member.dart';

/// بادئة قايمة شركات المستخدم في [JsonLocalCache].
const String companiesCachePrefix = 'companies';

/// بادئة فروع شركة واحدة.
const String branchesCachePrefix = 'branches';

/// بادئة عضوية المستخدم في شركة واحدة (الدور والصلاحيات).
const String memberCachePrefix = 'member';

Future<void> saveCachedCompanies(
  JsonLocalCache cache, {
  required String userId,
  required List<Company> companies,
}) =>
    cache.saveList(
      prefix: companiesCachePrefix,
      companyId: userId,
      items: companies.map(encodeCompany).toList(growable: false),
    );

List<Company>? loadCachedCompanies(
  JsonLocalCache cache, {
  required String userId,
}) {
  final List<Map<String, dynamic>>? rows = cache.loadList(
    prefix: companiesCachePrefix,
    companyId: userId,
  );
  if (rows == null || rows.isEmpty) return null;
  return rows.map(decodeCompany).where((Company c) => c.id.isNotEmpty).toList(
        growable: false,
      );
}

Future<void> saveCachedBranches(
  JsonLocalCache cache, {
  required String companyId,
  required List<Branch> branches,
}) =>
    cache.saveList(
      prefix: branchesCachePrefix,
      companyId: companyId,
      items: branches.map(encodeBranch).toList(growable: false),
    );

List<Branch>? loadCachedBranches(
  JsonLocalCache cache, {
  required String companyId,
}) {
  final List<Map<String, dynamic>>? rows = cache.loadList(
    prefix: branchesCachePrefix,
    companyId: companyId,
  );
  if (rows == null) return null;
  return rows
      .map(decodeBranch)
      .where((Branch b) => b.id.isNotEmpty && b.companyId == companyId)
      .toList(growable: false);
}

Map<String, Object?> encodeCompany(Company company) => <String, Object?>{
      'id': company.id,
      'name': company.name,
      'legal_name': company.legalName,
      'phone': company.phone,
      'email': company.email,
      'address': company.address,
      'tax_number': company.taxNumber,
      'commercial_register': company.commercialRegister,
      'currency': company.currency,
      'timezone': company.timezone,
      'is_active': company.isActive,
      'created_at': company.createdAt.toIso8601String(),
      'updated_at': company.updatedAt.toIso8601String(),
      'subscription_status': company.subscriptionStatus,
      'trial_ends_at': company.trialEndsAt?.toIso8601String(),
      'subscription_started_at':
          company.subscriptionStartedAt?.toIso8601String(),
      'plan_id': company.planId,
      'billing_cycle': company.billingCycle,
      'subscribed_until': company.subscribedUntil?.toIso8601String(),
      'is_lifetime': company.isLifetime,
      'is_suspended': company.isSuspended,
      'suspension_reason': company.suspensionReason,
      'max_users': company.maxUsers,
      'max_branches': company.maxBranches,
      'credit_limit_mode': company.creditLimitMode,
      'payroll_day_basis': company.payrollDayBasis,
      'payroll_fixed_days': company.payrollFixedDays,
      'overtime_multiplier': company.overtimeMultiplier,
      'absence_day_factor': company.absenceDayFactor,
      'unpaid_leave_factor': company.unpaidLeaveFactor,
    };

Company decodeCompany(Map<String, dynamic> row) => Company(
      id: (row['id'] as String?) ?? '',
      name: (row['name'] as String?) ?? '',
      legalName: row['legal_name'] as String?,
      phone: row['phone'] as String?,
      email: row['email'] as String?,
      address: row['address'] as String?,
      taxNumber: row['tax_number'] as String?,
      commercialRegister: row['commercial_register'] as String?,
      currency: (row['currency'] as String?) ?? 'EGP',
      timezone: (row['timezone'] as String?) ?? 'Africa/Cairo',
      isActive: row['is_active'] != false,
      createdAt: _date(row['created_at']),
      updatedAt: _date(row['updated_at']),
      subscriptionStatus: (row['subscription_status'] as String?) ?? 'trial',
      trialEndsAt: _dateOrNull(row['trial_ends_at']),
      subscriptionStartedAt: _dateOrNull(row['subscription_started_at']),
      planId: row['plan_id'] as String?,
      billingCycle: row['billing_cycle'] as String?,
      subscribedUntil: _dateOrNull(row['subscribed_until']),
      isLifetime: row['is_lifetime'] == true,
      isSuspended: row['is_suspended'] == true,
      suspensionReason: row['suspension_reason'] as String?,
      maxUsers: (row['max_users'] as num?)?.toInt() ?? 5,
      maxBranches: (row['max_branches'] as num?)?.toInt() ?? 1,
      creditLimitMode: (row['credit_limit_mode'] as String?) ?? 'warn',
      payrollDayBasis: (row['payroll_day_basis'] as String?) ?? 'fixed_30',
      payrollFixedDays: (row['payroll_fixed_days'] as num?)?.toInt() ?? 30,
      overtimeMultiplier:
          (row['overtime_multiplier'] as num?)?.toDouble() ?? 1.5,
      absenceDayFactor: (row['absence_day_factor'] as num?)?.toDouble() ?? 1,
      unpaidLeaveFactor:
          (row['unpaid_leave_factor'] as num?)?.toDouble() ?? 1,
    );

Map<String, Object?> encodeBranch(Branch branch) => <String, Object?>{
      'id': branch.id,
      'company_id': branch.companyId,
      'name': branch.name,
      'code': branch.code,
      'address': branch.address,
      'phone': branch.phone,
      'is_active': branch.isActive,
      'created_at': branch.createdAt.toIso8601String(),
      'updated_at': branch.updatedAt.toIso8601String(),
    };

Branch decodeBranch(Map<String, dynamic> row) => Branch(
      id: (row['id'] as String?) ?? '',
      companyId: (row['company_id'] as String?) ?? '',
      name: (row['name'] as String?) ?? '',
      code: row['code'] as String?,
      address: row['address'] as String?,
      phone: row['phone'] as String?,
      isActive: row['is_active'] != false,
      createdAt: _date(row['created_at']),
      updatedAt: _date(row['updated_at']),
    );

DateTime _date(Object? value) =>
    _dateOrNull(value) ?? DateTime.fromMillisecondsSinceEpoch(0);

DateTime? _dateOrNull(Object? value) {
  final String? raw = value as String?;
  if (raw == null || raw.isEmpty) return null;
  return DateTime.tryParse(raw);
}

// ---------------------------------------------------------------------------
// عضوية المستخدم — الدور والصلاحيات وصلاحية الوردية
// ---------------------------------------------------------------------------

/// عضوية المستخدم محفوظة على الجهاز.
///
/// ليه: `currentMemberProvider` كانت قراءة شبكة صافية، فأوفلاين بترجع `null`.
/// و`resolveCashShiftId` بتقرا منها `userId` — من غيره البيعة النقدية
/// بتتسجل من غير `shift_id`، والسيرفر يرفضها وقت المزامنة بـ`shift_required`
/// وتفضل عالقة في الطابور.
Future<void> saveCachedMember(
  JsonLocalCache cache, {
  required String companyId,
  required CompanyMember member,
}) =>
    cache.saveList(
      prefix: memberCachePrefix,
      companyId: companyId,
      items: <Map<String, Object?>>[encodeCompanyMember(member)],
    );

CompanyMember? loadCachedMember(
  JsonLocalCache cache, {
  required String companyId,
  required String userId,
}) {
  final List<Map<String, dynamic>>? rows = cache.loadList(
    prefix: memberCachePrefix,
    companyId: companyId,
  );
  if (rows == null || rows.isEmpty) return null;
  final CompanyMember member = decodeCompanyMember(rows.first);
  // عضوية مستخدم تاني ما تصلحش: الجهاز ممكن يتنقل بين حسابات.
  if (member.userId != userId || member.id.isEmpty) return null;
  return member;
}

Map<String, Object?> encodeCompanyMember(CompanyMember member) =>
    <String, Object?>{
      'id': member.id,
      'company_id': member.companyId,
      'user_id': member.userId,
      'role': member.role,
      'is_active': member.isActive,
      'denied_permissions': member.deniedPermissions,
      'display_name': member.displayName,
      'email': member.email,
      'phone': member.phone,
      'rest_weekday': member.restWeekday,
      'created_at': member.createdAt.toIso8601String(),
      'updated_at': member.updatedAt.toIso8601String(),
    };

CompanyMember decodeCompanyMember(Map<String, dynamic> row) => CompanyMember(
      id: (row['id'] as String?) ?? '',
      companyId: (row['company_id'] as String?) ?? '',
      userId: (row['user_id'] as String?) ?? '',
      role: (row['role'] as String?) ?? 'member',
      isActive: row['is_active'] != false,
      deniedPermissions: (row['denied_permissions'] as List?)
              ?.whereType<String>()
              .toList(growable: false) ??
          const <String>[],
      displayName: row['display_name'] as String?,
      email: row['email'] as String?,
      phone: row['phone'] as String?,
      restWeekday: (row['rest_weekday'] as num?)?.toInt(),
      createdAt: _date(row['created_at']),
      updatedAt: _date(row['updated_at']),
    );
