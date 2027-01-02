// lib/features/companies/presentation/providers/company_context_provider.dart

import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/cache/json_local_cache.dart';
import '../../../../core/cache/local_cache_provider.dart';
import '../../../../core/network/supabase_client_provider.dart';
import '../../../../core/storage/preferences_storage.dart';
import '../../../../core/utils/logger.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/company_context_cache.dart';
import '../../data/datasources/company_remote_datasource.dart';
import '../../data/repositories/company_repository_impl.dart';
import '../../domain/entities/branch.dart';
import '../../domain/entities/company.dart';
import '../../domain/repositories/company_repository.dart';
import 'company_context_state.dart';

/// Data source bound to the active Supabase client.
final Provider<CompanyRemoteDataSource> companyRemoteDataSourceProvider =
    Provider<CompanyRemoteDataSource>((ref) {
      final SupabaseClient? client = ref.watch(supabaseClientProvider);
      return CompanyRemoteDataSource(client);
    });

/// The application's companies/branches repository.
final Provider<CompanyRepository> companyRepositoryProvider =
    Provider<CompanyRepository>(
      (ref) => CompanyRepositoryImpl(ref.watch(companyRemoteDataSourceProvider)),
    );

/// Provides every branch (active and inactive) of the currently selected company.
final FutureProvider<List<Branch>> companyAllBranchesProvider =
    FutureProvider<List<Branch>>((ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState s) => s.currentCompany?.id,
    ),
  );
  if (companyId == null) {
    return const <Branch>[];
  }
  return ref
      .read(companyRepositoryProvider)
      .getAllCompanyBranches(companyId);
});

/// Owns the company/branch selection context.
class CompanyContextNotifier extends Notifier<CompanyContextState> {
  bool _isDisposed = false;

  static const String _currentCompanyIdKey =
      'hesabi.company_context.current_company_id';

  static const String _currentBranchIdKey =
      'hesabi.company_context.current_branch_id';

  @override
  CompanyContextState build() {
    _isDisposed = false;

    ref.onDispose(() {
      _isDisposed = true;
    });

    ref.listen<AuthState>(authProvider, _onAuthStateChanged);

    final AuthState auth = ref.read(authProvider);
    if (auth.isAuthenticated) {
      scheduleMicrotask(_loadFromScratch);
    }

    return const CompanyContextState();
  }

  // ---------------------------------------------------------------------------
  // Safe Preferences helpers
  // ---------------------------------------------------------------------------

  Future<String?> _safeRead(String key) async {
    try {
      final prefs = await _preferences();
      return await prefs.readString(key: key);
    } on Object catch (e) {
      debugPrint('⚠️ Preferences read failed for $key: $e');
      return null;
    }
  }

  Future<void> _safeWrite(String key, String value) async {
    try {
      final prefs = await _preferences();
      await prefs.writeString(key: key, value: value);
    } on Object catch (e) {
      debugPrint('⚠️ Preferences write failed for $key: $e');
    }
  }

  Future<void> _safeRemove(String key) async {
    try {
      final prefs = await _preferences();
      await prefs.remove(key: key);
    } on Object catch (e) {
      debugPrint('⚠️ Preferences remove failed for $key: $e');
    }
  }

  Future<PreferencesStorage> _preferences() =>
      ref.read(preferencesStorageProvider.future);

  // ---------------------------------------------------------------------------
  // Public API — selection
  // ---------------------------------------------------------------------------

  Future<void> selectCompany(Company company) async {
    final bool isAuthorized = state.companies.any(
      (Company candidate) => candidate.id == company.id,
    );
    if (!isAuthorized) {
      return;
    }

    await _safeWrite(_currentCompanyIdKey, company.id);
    await _safeRemove(_currentBranchIdKey);

    if (_isDisposed) {
      return;
    }

    state = state.copyWith(
      currentCompany: company,
      branches: const <Branch>[],
      clearCurrentBranch: true,
      isLoadingBranches: true,
      clearBranchesFailure: true,
    );

    await _loadBranchesFor(company);
  }

  Future<void> selectBranch(Branch branch) async {
    final Company? currentCompany = state.currentCompany;
    if (currentCompany == null || currentCompany.id != branch.companyId) {
      return;
    }

    final bool isAuthorized = state.branches.any(
      (Branch candidate) => candidate.id == branch.id,
    );
    if (!isAuthorized) {
      return;
    }

    await _safeWrite(_currentBranchIdKey, branch.id);

    if (_isDisposed) {
      return;
    }

    state = state.copyWith(currentBranch: branch);
  }

  Future<void> refresh() => _loadFromScratch();

  Future<void> refreshBranches() async {
    final Company? current = state.currentCompany;
    if (current == null) {
      return;
    }
    if (_isDisposed) {
      return;
    }
    state = state.copyWith(
      isLoadingBranches: true,
      clearBranchesFailure: true,
    );
    await _loadBranchesFor(current);
  }

  // ---------------------------------------------------------------------------
  // Public API — companies
  // ---------------------------------------------------------------------------

  Future<Company> updateCurrentCompany({
    required String name,
    required String currency,
    required String timezone,
    String? legalName,
    String? phone,
    String? email,
    String? address,
    String? taxNumber,
    String? commercialRegister,
  }) async {
    final Company? current = state.currentCompany;
    if (current == null) {
      throw const CompanyException(
        type: CompanyFailureType.unknown,
        cause: 'No company is currently selected.',
      );
    }

    final Company updated =
        await ref.read(companyRepositoryProvider).updateCompany(
              companyId: current.id,
              name: name,
              currency: currency,
              timezone: timezone,
              legalName: legalName,
              phone: phone,
              email: email,
              address: address,
              taxNumber: taxNumber,
              commercialRegister: commercialRegister,
            );

    if (_isDisposed) {
      return updated;
    }

    final List<Company> updatedCompanies = state.companies
        .map(
          (Company candidate) =>
              candidate.id == updated.id ? updated : candidate,
        )
        .toList(growable: false);

    state = state.copyWith(
      companies: updatedCompanies,
      currentCompany: updated,
    );

    return updated;
  }

  /// بيغيّر وضع حد الائتمان (تحذير/منع) ويحدّث الشركة في الذاكرة.
  Future<Company> setCreditLimitMode(String mode) async {
    final Company? current = state.currentCompany;
    if (current == null) {
      throw const CompanyException(
        type: CompanyFailureType.noCompanies,
        cause: 'No company is currently selected.',
      );
    }

    final Company updated =
        await ref.read(companyRepositoryProvider).updateCreditLimitMode(
              companyId: current.id,
              mode: mode,
            );

    if (_isDisposed) {
      return updated;
    }

    state = state.copyWith(
      companies: state.companies
          .map((Company c) => c.id == updated.id ? updated : c)
          .toList(growable: false),
      currentCompany: updated,
    );

    return updated;
  }

  /// بيحفظ إعدادات حساب الراتب على الشركة ويحدّثها في الذاكرة.
  Future<Company> setPayrollSettings({
    required String dayBasis,
    required int fixedDays,
    required double overtimeMultiplier,
    required double absenceDayFactor,
    required double unpaidLeaveFactor,
  }) async {
    final Company? current = state.currentCompany;
    if (current == null) {
      throw const CompanyException(
        type: CompanyFailureType.noCompanies,
        cause: 'No company is currently selected.',
      );
    }

    final Company updated =
        await ref.read(companyRepositoryProvider).updatePayrollSettings(
              companyId: current.id,
              dayBasis: dayBasis,
              fixedDays: fixedDays,
              overtimeMultiplier: overtimeMultiplier,
              absenceDayFactor: absenceDayFactor,
              unpaidLeaveFactor: unpaidLeaveFactor,
            );

    if (_isDisposed) {
      return updated;
    }

    state = state.copyWith(
      companies: state.companies
          .map((Company c) => c.id == updated.id ? updated : c)
          .toList(growable: false),
      currentCompany: updated,
    );

    return updated;
  }

  // ---------------------------------------------------------------------------
  // Public API — branches
  // ---------------------------------------------------------------------------

  Future<Branch> createBranch({
    required String name,
    String? code,
    String? address,
    String? phone,
  }) async {
    final Company? current = state.currentCompany;
    if (current == null) {
      throw const CompanyException(
        type: CompanyFailureType.unknown,
        cause: 'No company is currently selected.',
      );
    }

    final Branch created = await ref
        .read(companyRepositoryProvider)
        .createBranch(
          companyId: current.id,
          name: name,
          code: code,
          address: address,
          phone: phone,
        );

    if (_isDisposed) {
      return created;
    }

    ref.invalidate(companyAllBranchesProvider);
    await refreshBranches();

    return created;
  }

  Future<Branch> updateBranch({
    required String branchId,
    required String name,
    String? code,
    String? address,
    String? phone,
  }) async {
    final Branch updated = await ref
        .read(companyRepositoryProvider)
        .updateBranch(
          branchId: branchId,
          name: name,
          code: code,
          address: address,
          phone: phone,
        );

    if (_isDisposed) {
      return updated;
    }

    final Branch? current = state.currentBranch;
    if (current != null && current.id == updated.id) {
      state = state.copyWith(currentBranch: updated);
    }

    ref.invalidate(companyAllBranchesProvider);
    await refreshBranches();

    return updated;
  }

  Future<Branch> setBranchActive({
    required String branchId,
    required bool isActive,
  }) async {
    final Branch updated = await ref
        .read(companyRepositoryProvider)
        .setBranchActive(
          branchId: branchId,
          isActive: isActive,
        );

    if (_isDisposed) {
      return updated;
    }

    if (!isActive) {
      final Branch? current = state.currentBranch;
      if (current != null && current.id == updated.id) {
        state = state.copyWith(clearCurrentBranch: true);
      }
    }

    ref.invalidate(companyAllBranchesProvider);
    await refreshBranches();

    return updated;
  }

  // ---------------------------------------------------------------------------
  // Internal flows
  // ---------------------------------------------------------------------------

  void _onAuthStateChanged(AuthState? previous, AuthState next) {
    final bool wasAuthenticated = previous?.isAuthenticated ?? false;
    final bool isAuthenticated = next.isAuthenticated;

    if (isAuthenticated && !wasAuthenticated) {
      unawaited(_loadFromScratch());
      return;
    }

    if (!isAuthenticated && wasAuthenticated) {
      unawaited(_resetContext());
    }
  }

  Future<void> _loadFromScratch() async {
    if (_isDisposed) {
      return;
    }

    state = state.copyWith(
      status: CompanyContextStatus.loadingCompanies,
      companies: const <Company>[],
      clearCurrentCompany: true,
      branches: const <Branch>[],
      clearCurrentBranch: true,
      clearCompaniesFailure: true,
      clearBranchesFailure: true,
      isLoadingBranches: false,
    );

    // ⬇️ انتظار جاهزية الجلسة (لتفادي أخطاء 401 / PGRST301 على الأندرويد)
    try {
      final bool hasSession = ref.read(authProvider).session != null;
      if (!hasSession) {
        await ref
            .read(authRepositoryProvider)
            .authStateChanges
            .firstWhere((session) => session != null)
            .timeout(const Duration(seconds: 5));
      }
    } on Object {
      // تجاهل الخطأ - سنحاول RPC على أي حال
    }

    try {
      // ⬇️ استخدام الدوال الآمنة للقراءة من التخزين المحلي
      // القراءتين من التخزين المحلي بيمشوا مع بعض بدل ما يمشوا ورا بعض.
      final List<String?> saved = await Future.wait(<Future<String?>>[
        _safeRead(_currentCompanyIdKey),
        _safeRead(_currentBranchIdKey),
      ]);
      final String? savedCompanyId = saved[0];
      final String? savedBranchId = saved[1];

      if (_isDisposed) {
        return;
      }

      final CompanyRepository repository = ref.read(
        companyRepositoryProvider,
      );

      // الفروع بتيجي مع الشركات مش بعدها: الشركة المحفوظة معروفة من التخزين
      // المحلي قبل أي شبكة، فطلب الفروع مش محتاج يستنى رد `getMyCompanies`.
      // ده بيوفر رحلة شبكة كاملة على كل إقلاع. فشل الفروع هنا مش فشل: بنسيبها
      // null وبنرجع نطلبها بالطريقة القديمة بعد ما الشركة تتحدد.
      Future<List<Branch>?> preloadBranches() async {
        if (savedCompanyId == null) {
          return null;
        }
        try {
          return await repository
              .getCompanyBranches(savedCompanyId)
              .timeout(const Duration(seconds: 15));
        } on Object {
          return null;
        }
      }

      final List<Company> companies;
      final List<Branch>? preloadedBranches;
      try {
        final List<Object?> results = await Future.wait(<Future<Object?>>[
          repository.getMyCompanies().timeout(const Duration(seconds: 15)),
          preloadBranches(),
        ]);
        companies = results[0]! as List<Company>;
        preloadedBranches = results[1] as List<Branch>?;
      } on TimeoutException {
        if (_isDisposed) return;
        if (await _restoreFromCache(
          savedCompanyId: savedCompanyId,
          savedBranchId: savedBranchId,
        )) {
          return;
        }
        if (_isDisposed) return;
        state = state.copyWith(
          status: CompanyContextStatus.error,
          companiesFailure: CompanyFailureType.network,
        );
        return;
      } on CompanyException catch (error) {
        if (_isDisposed) {
          return;
        }
        // خطأ شبكة أو خطأ مش معروف: الشركات المحفوظة كفاية للإقلاع أوفلاين.
        // رفض مؤكد من السيرفر (مش مصرّح) ما بنغطيهوش بكاش.
        if ((error.type == CompanyFailureType.network ||
                error.type == CompanyFailureType.unknown) &&
            await _restoreFromCache(
              savedCompanyId: savedCompanyId,
              savedBranchId: savedBranchId,
            )) {
          return;
        }
        if (_isDisposed) {
          return;
        }
        state = state.copyWith(
          status: CompanyContextStatus.error,
          companiesFailure: error.type,
        );
        return;
      }

      if (_isDisposed) {
        return;
      }

      // نسخة على الجهاز لفتح التطبيق من غير نت. الحفظ في الخلفية.
      unawaited(_saveToCache(companies, preloadedBranches));

      if (companies.isEmpty) {
        await _safeRemove(_currentCompanyIdKey);
        await _safeRemove(_currentBranchIdKey);
        if (_isDisposed) {
          return;
        }
        state = CompanyContextState(
          status: CompanyContextStatus.ready,
          companies: const <Company>[],
        );
        return;
      }

      final Company? selectedCompany = _resolveCompanySelection(
        companies: companies,
        savedCompanyId: savedCompanyId,
      );

      if (selectedCompany == null) {
        await _safeRemove(_currentCompanyIdKey);
        await _safeRemove(_currentBranchIdKey);
        if (_isDisposed) {
          return;
        }
        state = CompanyContextState(
          status: CompanyContextStatus.ready,
          companies: companies,
        );
        return;
      }

      await _safeWrite(_currentCompanyIdKey, selectedCompany.id);

      if (_isDisposed) {
        return;
      }

      state = CompanyContextState(
        status: CompanyContextStatus.ready,
        companies: companies,
        currentCompany: selectedCompany,
        isLoadingBranches: true,
      );

      await _loadBranchesFor(
        selectedCompany,
        savedBranchId: savedBranchId,
        // الفروع اللي اتطلبتب مع الشركات بتتستخدم بس لو هي فعلاً فروع نفس
        // الشركة اللي اتاختارت. غير كده بنطلبها من جديد.
        preloaded: selectedCompany.id == savedCompanyId
            ? preloadedBranches
            : null,
      );
    } on Object catch (error, stackTrace) {
      debugPrint('🔴 [ANDROID REAL ERROR] type=${error.runtimeType}');
      debugPrint('🔴 [ANDROID REAL ERROR] msg=$error');
      debugPrint('🔴 [STACK] $stackTrace');

      AppLogger.error('Unhandled error in _loadFromScratch', error, stackTrace);
      if (_isDisposed) return;
      state = state.copyWith(
        status: CompanyContextStatus.error,
        companiesFailure: CompanyFailureType.unknown,
      );
    }
  }

  Future<void> _loadBranchesFor(
    Company company, {
    String? savedBranchId,
    List<Branch>? preloaded,
  }) async {
    try {
      List<Branch> branches;
      if (preloaded != null) {
        branches = preloaded;
      } else {
        try {
          branches = await ref
              .read(companyRepositoryProvider)
              .getCompanyBranches(company.id)
              .timeout(const Duration(seconds: 15));
        } on TimeoutException {
          if (_isDisposed) return;
          if (state.currentCompany?.id != company.id) return;
          // فروع محفوظة على الجهاز: الشركة تفضل مختارة بقايمة فروع حقيقية
          // بدل ما الشاشة تفضل من غير فرع خالص.
          final List<Branch>? cached =
              await _cachedBranchesFor(company.id);
          if (cached != null && cached.isNotEmpty) {
            branches = cached;
          } else {
            state = state.copyWith(
              isLoadingBranches: false,
              branchesFailure: CompanyFailureType.network,
            );
            return;
          }
        } on CompanyException catch (error) {
          if (_isDisposed) {
            return;
          }
          if (state.currentCompany?.id != company.id) {
            return;
          }
          final List<Branch>? cached =
              await _cachedBranchesFor(company.id);
          if ((error.type == CompanyFailureType.network ||
                  error.type == CompanyFailureType.unknown) &&
              cached != null &&
              cached.isNotEmpty) {
            branches = cached;
          } else {
            state = state.copyWith(
              isLoadingBranches: false,
              branchesFailure: error.type,
            );
            return;
          }
        }
      }

      if (_isDisposed) {
        return;
      }

      if (state.currentCompany?.id != company.id) {
        return;
      }

      unawaited(_saveBranchesToCache(company.id, branches));

      final Branch? selectedBranch = _resolveBranchSelection(
        branches: branches,
        savedBranchId: savedBranchId,
      );

      if (selectedBranch != null) {
        await _safeWrite(_currentBranchIdKey, selectedBranch.id);
      } else {
        await _safeRemove(_currentBranchIdKey);
      }

      if (_isDisposed) {
        return;
      }

      if (state.currentCompany?.id != company.id) {
        return;
      }

      state = state.copyWith(
        branches: branches,
        currentBranch: selectedBranch,
        clearCurrentBranch: selectedBranch == null,
        isLoadingBranches: false,
        clearBranchesFailure: true,
      );
    } on Object catch (error, stackTrace) {
      debugPrint('🔴 [ANDROID REAL ERROR] type=${error.runtimeType}');
      debugPrint('🔴 [ANDROID REAL ERROR] msg=$error');
      
      AppLogger.error('Unhandled error in _loadBranchesFor', error, stackTrace);
      if (_isDisposed) return;
      if (state.currentCompany?.id != company.id) return;
      state = state.copyWith(
        isLoadingBranches: false,
        branchesFailure: CompanyFailureType.unknown,
      );
    }
  }

  // ---------------------------------------------------------------------------
  // نسخة على الجهاز (فتح التطبيق من غير نت)
  // ---------------------------------------------------------------------------

  String? get _userId => ref.read(authProvider).session?.userId;

  Future<void> _saveToCache(
    List<Company> companies,
    List<Branch>? branches,
  ) async {
    final String? userId = _userId;
    final JsonLocalCache? cache = ref.read(jsonLocalCacheProvider).valueOrNull;
    if (cache == null || userId == null) return;
    await saveCachedCompanies(cache, userId: userId, companies: companies);
    final String? companyId = state.currentCompany?.id;
    if (branches != null && companyId != null) {
      await saveCachedBranches(
        cache,
        companyId: companyId,
        branches: branches,
      );
    }
  }

  Future<void> _saveBranchesToCache(
    String companyId,
    List<Branch> branches,
  ) async {
    final JsonLocalCache? cache = ref.read(jsonLocalCacheProvider).valueOrNull;
    if (cache == null) return;
    await saveCachedBranches(cache, companyId: companyId, branches: branches);
  }

  Future<List<Branch>?> _cachedBranchesFor(String companyId) async {
    final JsonLocalCache? cache = await _cacheForFallback();
    if (cache == null) return null;
    return loadCachedBranches(cache, companyId: companyId);
  }

  /// الكاش في مسار الفشل: بنستناه لو لسه بيحمّل (أول ثانية في حياة التطبيق).
  Future<JsonLocalCache?> _cacheForFallback() async {
    final JsonLocalCache? loaded =
        ref.read(jsonLocalCacheProvider).valueOrNull;
    if (loaded != null) return loaded;
    try {
      return await ref.read(jsonLocalCacheProvider.future);
    } on Object {
      return null;
    }
  }

  /// بيفتح التطبيق بالشركات المحفوظة. `true` يعني الحالة اتظبطت ومش محتاجين
  /// نعرض خطأ.
  Future<bool> _restoreFromCache({
    required String? savedCompanyId,
    required String? savedBranchId,
  }) async {
    final String? userId = _userId;
    final JsonLocalCache? cache = await _cacheForFallback();
    if (cache == null || userId == null) return false;

    final List<Company>? cached = loadCachedCompanies(cache, userId: userId);
    if (cached == null || cached.isEmpty) return false;

    final Company? selected = _resolveCompanySelection(
      companies: cached,
      savedCompanyId: savedCompanyId,
    );

    if (_isDisposed) return true;

    state = CompanyContextState(
      status: CompanyContextStatus.ready,
      companies: cached,
      currentCompany: selected,
      isLoadingBranches: selected != null,
    );

    if (selected == null) return true;

    await _loadBranchesFor(selected, savedBranchId: savedBranchId);
    return true;
  }

  Future<void> _resetContext() async {
    await _safeRemove(_currentCompanyIdKey);
    await _safeRemove(_currentBranchIdKey);

    if (_isDisposed) {
      return;
    }

    state = const CompanyContextState();
  }

  // ---------------------------------------------------------------------------
  // Selection resolution
  // ---------------------------------------------------------------------------

  static Company? _resolveCompanySelection({
    required List<Company> companies,
    required String? savedCompanyId,
  }) {
    if (companies.length == 1) {
      return companies.first;
    }
    if (savedCompanyId == null) {
      return null;
    }
    for (final Company company in companies) {
      if (company.id == savedCompanyId) {
        return company;
      }
    }
    return null;
  }

  static Branch? _resolveBranchSelection({
    required List<Branch> branches,
    required String? savedBranchId,
  }) {
    if (branches.length == 1) {
      return branches.first;
    }
    if (savedBranchId == null) {
      return null;
    }
    for (final Branch branch in branches) {
      if (branch.id == savedBranchId) {
        return branch;
      }
    }
    return null;
  }
}

/// Provides the company/branch selection context.
final NotifierProvider<CompanyContextNotifier, CompanyContextState>
companyContextProvider =
    NotifierProvider<CompanyContextNotifier, CompanyContextState>(
      CompanyContextNotifier.new,
    );
