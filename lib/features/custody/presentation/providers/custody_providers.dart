// lib/features/custody/presentation/providers/custody_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show Supabase, SupabaseClient;

import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../data/custody_repository.dart';
import '../../domain/entities/custody_dashboard.dart';
import '../../domain/entities/custody_ledger_entry.dart';

/// Supabase-backed repository (nullable client, matches project pattern).
final Provider<CustodyRepository> custodyRepositoryProvider =
    Provider<CustodyRepository>((ref) {
  SupabaseClient? client;
  try {
    client = Supabase.instance.client;
  } on Object {
    client = null;
  }
  return CustodyRepository(client);
});

// ═══════════════════════ إدارة (Admin) ═══════════════════════

/// كل المندوبين النشطين مع أرصدة العهدة (يُفلتر في الواجهة إلى repType='custody').
class CustodyRepsNotifier extends AsyncNotifier<List<CustodyRepSummary>> {
  @override
  Future<List<CustodyRepSummary>> build() async {
    final String? companyId = ref.watch(
      companyContextProvider.select(
        (CompanyContextState s) => s.currentCompany?.id,
      ),
    );
    if (companyId == null) return const <CustodyRepSummary>[];
    return ref.read(custodyRepositoryProvider).listReps(companyId);
  }

  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }

  Future<void> grantCustody(String repId) async {
    final String companyId = _requireCompanyId();
    await ref
        .read(custodyRepositoryProvider)
        .grantCustody(companyId: companyId, repId: repId);
    ref.invalidateSelf();
  }

  Future<void> transferCash({
    required String repId,
    required String direction,
    required double amount,
    String? notes,
  }) async {
    final String companyId = _requireCompanyId();
    await ref.read(custodyRepositoryProvider).transferCash(
          companyId: companyId,
          repId: repId,
          direction: direction,
          amount: amount,
          notes: notes,
        );
    ref.invalidateSelf();
  }

  String _requireCompanyId() {
    final CompanyContextState ctx = ref.read(companyContextProvider);
    final String? id = ctx.currentCompany?.id;
    if (id == null) {
      throw const CustodyException(message: 'لم يتم اختيار شركة.');
    }
    return id;
  }
}

final AsyncNotifierProvider<CustodyRepsNotifier, List<CustodyRepSummary>>
    custodyRepsProvider =
    AsyncNotifierProvider<CustodyRepsNotifier, List<CustodyRepSummary>>(
  CustodyRepsNotifier.new,
);

/// سجل الحركات النقدية لمندوب معيّن (يستخدمه المدير).
final AutoDisposeFutureProviderFamily<List<CustodyLedgerEntry>, String>
    custodyRepLedgerProvider = FutureProvider.autoDispose
        .family<List<CustodyLedgerEntry>, String>((ref, String repId) async {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState s) => s.currentCompany?.id,
    ),
  );
  if (companyId == null) return const <CustodyLedgerEntry>[];
  return ref
      .read(custodyRepositoryProvider)
      .getRepLedger(companyId: companyId, repId: repId);
});

// ═══════════════════════ المندوب (Self) ═══════════════════════

/// لوحة العهدة الخاصة بالمندوب الحالي.
/// `null` = المستخدم ليس مندوباً نشطاً في الشركة (ليس خطأ).
final AutoDisposeFutureProvider<CustodyDashboard?>
    ownCustodyDashboardProvider =
    FutureProvider.autoDispose<CustodyDashboard?>((ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState s) => s.currentCompany?.id,
    ),
  );
  if (companyId == null) return null;
  return ref.read(custodyRepositoryProvider).getOwnDashboard(companyId);
});

/// سجل حركات المندوب الحالي.
final AutoDisposeFutureProvider<List<CustodyLedgerEntry>>
    ownCustodyLedgerProvider =
    FutureProvider.autoDispose<List<CustodyLedgerEntry>>((ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState s) => s.currentCompany?.id,
    ),
  );
  if (companyId == null) return const <CustodyLedgerEntry>[];
  return ref.read(custodyRepositoryProvider).getOwnLedger(companyId: companyId);
});
