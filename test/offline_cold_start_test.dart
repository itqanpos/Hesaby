// test/offline_cold_start_test.dart
//
// فتح التطبيق من غير نت.
//
// محمد طلب: التطبيق يتفتح من بارد والنت مقطوع ويوصل للرئيسية بجلسة محفوظة
// وبيانات من الكاش — من غير ما يقف على تحقق شبكة أو يرجع لتسجيل الدخول.
//
// اللي كان بيوقف الفتح: بروفايل المستخدم (الراوتر بيمنع كل الشاشات لحد ما
// يتحمّل)، وقايمة الشركات (من غيرها الرئيسية بتقول «تعذّر تحميل بيانات
// الشركات»). الاتنين بقى ليهم نسخة على الجهاز.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hesabi/core/cache/json_local_cache.dart';
import 'package:hesabi/core/cache/local_cache_provider.dart';
import 'package:hesabi/features/auth/domain/entities/auth_session.dart';
import 'package:hesabi/features/auth/presentation/providers/auth_provider.dart';
import 'package:hesabi/features/companies/data/company_context_cache.dart';
import 'package:hesabi/features/companies/domain/entities/branch.dart';
import 'package:hesabi/features/companies/domain/entities/company_member.dart';
import 'package:hesabi/features/companies/domain/entities/company.dart';
import 'package:hesabi/features/companies/domain/repositories/company_repository.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_provider.dart';
import 'package:hesabi/features/companies/presentation/providers/company_context_state.dart';
import 'package:hesabi/features/settings/data/profile_cache.dart';
import 'package:hesabi/features/settings/domain/entities/user_profile.dart';
import 'package:hesabi/features/settings/domain/repositories/user_profile_repository.dart';
import 'package:hesabi/features/settings/presentation/providers/user_profile_providers.dart';

const String _userId = 'u-1';

Company _company({String id = 'c-1'}) => Company(
      id: id,
      name: 'شركة النور',
      legalName: 'شركة النور للتجارة',
      phone: '01000000000',
      email: 'info@nour.example',
      address: 'المنصورة',
      taxNumber: '123-456',
      commercialRegister: '789',
      currency: 'EGP',
      timezone: 'Africa/Cairo',
      isActive: true,
      createdAt: DateTime(2026, 5, 1, 10),
      updatedAt: DateTime(2026, 12, 20, 18),
      subscriptionStatus: 'active',
      trialEndsAt: DateTime(2026, 6, 1),
      subscriptionStartedAt: DateTime(2026, 6, 1),
      planId: 'pro',
      billingCycle: 'monthly',
      subscribedUntil: DateTime(2027, 6, 1),
      isLifetime: false,
      isSuspended: false,
      suspensionReason: null,
      maxUsers: 12,
      maxBranches: 3,
      creditLimitMode: 'block',
      payrollDayBasis: 'actual',
      payrollFixedDays: 26,
      overtimeMultiplier: 1.75,
      absenceDayFactor: 0.5,
      unpaidLeaveFactor: 0.25,
    );

Branch _branch({String id = 'b-1'}) => Branch(
      id: id,
      companyId: 'c-1',
      name: 'فرع المنصورة',
      code: 'MNS',
      address: 'شارع الجمهورية',
      phone: '01111111111',
      isActive: true,
      createdAt: DateTime(2026, 5, 1),
      updatedAt: DateTime(2026, 12, 20),
    );

CompanyMember _member() => CompanyMember(
      id: 'm-1',
      companyId: 'c-1',
      userId: _userId,
      role: 'owner',
      isActive: true,
      deniedPermissions: const <String>['reports.delete'],
      displayName: 'محمد',
      email: 'm@example.com',
      phone: '01000000000',
      restWeekday: 5,
      createdAt: DateTime(2026, 5, 1),
      updatedAt: DateTime(2026, 12, 1),
    );

UserProfile _profile() => UserProfile(
      userId: _userId,
      fullName: 'محمد',
      phone: '01000000000',
      createdAt: DateTime(2026, 1, 1),
      updatedAt: DateTime(2026, 12, 1),
      isPlatformAdmin: true,
    );

Future<JsonLocalCache> _cache() async {
  SharedPreferences.setMockInitialValues(<String, Object>{});
  return JsonLocalCache(await SharedPreferences.getInstance());
}

class _FakeAuth extends AuthNotifier {
  @override
  AuthState build() => const AuthState.authenticated(
        AuthSession(userId: _userId, email: 'm@example.com'),
      );
}

/// مستودع بيرمي خطأ شبكة — زي النت المقطوع بالظبط.
class _OfflineCompanyRepository implements CompanyRepository {
  @override
  Future<List<Company>> getMyCompanies() async =>
      throw const CompanyException(type: CompanyFailureType.network);

  @override
  Future<List<Branch>> getCompanyBranches(String companyId) async =>
      throw const CompanyException(type: CompanyFailureType.network);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _OfflineProfileRepository implements UserProfileRepository {
  @override
  Future<UserProfile> getMyProfile() async =>
      throw const UserProfileException(type: UserProfileFailureType.network);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

void main() {
  group('النسخة المحفوظة بترجّع نفس البيانات', () {
    test('الشركة: كل الحقول', () {
      final Company original = _company();
      expect(decodeCompany(encodeCompany(original)), original);
    });

    test('الفرع: كل الحقول', () {
      final Branch original = _branch();
      expect(decodeBranch(encodeBranch(original)), original);
    });

    test('البروفايل: كل الحقول', () {
      final UserProfile original = _profile();
      expect(decodeUserProfile(encodeUserProfile(original)), original);
    });

    test('العضوية: كل الحقول، ومستخدم تاني مايشوفهاش', () async {
      final JsonLocalCache cache = await _cache();
      final CompanyMember member = _member();

      await saveCachedMember(cache, companyId: 'c-1', member: member);

      final CompanyMember? back =
          loadCachedMember(cache, companyId: 'c-1', userId: _userId);
      expect(back, member);
      // الجهاز ممكن يتنقل بين حسابات: عضوية مستخدم تاني ما تصلحش.
      expect(
        loadCachedMember(cache, companyId: 'c-1', userId: 'u-2'),
        isNull,
      );
    });

    test('قايمة شركات وفروع بتتحفظ وتترجع زي ما هي', () async {
      final JsonLocalCache cache = await _cache();

      await saveCachedCompanies(
        cache,
        userId: _userId,
        companies: <Company>[_company()],
      );
      await saveCachedBranches(
        cache,
        companyId: 'c-1',
        branches: <Branch>[_branch()],
      );

      expect(
        loadCachedCompanies(cache, userId: _userId),
        <Company>[_company()],
      );
      expect(
        loadCachedBranches(cache, companyId: 'c-1'),
        <Branch>[_branch()],
      );
      // مستخدم تاني على نفس الجهاز ما يشوفش شركات غيره.
      expect(loadCachedCompanies(cache, userId: 'u-2'), isNull);
    });
  });

  group('الإقلاع أوفلاين', () {
    test('البروفايل بيرجع من الكاش لما الشبكة تقطع', () async {
      final JsonLocalCache cache = await _cache();
      await saveCachedProfile(cache, _profile());

      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          authProvider.overrideWith(_FakeAuth.new),
          jsonLocalCacheProvider.overrideWith((Ref ref) async => cache),
          userProfileRepositoryProvider
              .overrideWithValue(_OfflineProfileRepository()),
        ],
      );
      addTearDown(container.dispose);

      final UserProfile? profile =
          await container.read(userProfileProvider.future);

      expect(profile, _profile());
    });

    test('من غير نسخة محفوظة الخطأ بيطلع زي الأول', () async {
      final JsonLocalCache cache = await _cache();

      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          authProvider.overrideWith(_FakeAuth.new),
          jsonLocalCacheProvider.overrideWith((Ref ref) async => cache),
          userProfileRepositoryProvider
              .overrideWithValue(_OfflineProfileRepository()),
        ],
      );
      addTearDown(container.dispose);

      await expectLater(
        container.read(userProfileProvider.future),
        throwsA(isA<UserProfileException>()),
      );
    });

    test('سياق الشركة بيفتح بالشركة والفروع المحفوظة', () async {
      final JsonLocalCache cache = await _cache();
      await saveCachedCompanies(
        cache,
        userId: _userId,
        companies: <Company>[_company()],
      );
      await saveCachedBranches(
        cache,
        companyId: 'c-1',
        branches: <Branch>[_branch()],
      );

      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          authProvider.overrideWith(_FakeAuth.new),
          jsonLocalCacheProvider.overrideWith((Ref ref) async => cache),
          companyRepositoryProvider
              .overrideWithValue(_OfflineCompanyRepository()),
        ],
      );
      addTearDown(container.dispose);

      // الشركة المختارة محفوظة في التفضيلات من آخر تشغيل.
      SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'hesabi.company_context.current_company_id',
        'c-1',
      );

      container.read(companyContextProvider);
      await Future<void>.delayed(const Duration(milliseconds: 200));

      final CompanyContextState state = container.read(companyContextProvider);

      expect(state.status, CompanyContextStatus.ready);
      expect(state.companiesFailure, isNull);
      expect(state.currentCompany?.id, 'c-1');
      expect(state.branches.map((Branch b) => b.id), <String>['b-1']);
      expect(state.currentBranch?.id, 'b-1');
    });
  });
}
