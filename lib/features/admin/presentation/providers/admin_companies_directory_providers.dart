// lib/features/admin/presentation/providers/admin_companies_directory_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';

import '../../data/models/admin_company_directory.dart';
import '../../data/repositories/admin_companies_directory_repository.dart';

/// Repository for the company directory screens (companies tab + dialogs).
final Provider<AdminCompaniesDirectoryRepository>
    adminCompaniesDirectoryRepositoryProvider =
    Provider<AdminCompaniesDirectoryRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  if (client == null) {
    throw StateError('Supabase client is not initialised.');
  }
  return AdminCompaniesDirectoryRepository(client);
});

/// Every company on the platform, newest first.
final adminCompanyDirectoryProvider =
    FutureProvider.autoDispose<List<AdminCompanyDirectoryEntry>>(
  (ref) => ref.watch(adminCompaniesDirectoryRepositoryProvider).fetchCompanies(),
);

/// The newest renewal payment date per company, for the subscription cards.
final adminLatestRenewalsProvider =
    FutureProvider.autoDispose<Map<String, DateTime>>(
  (ref) =>
      ref.watch(adminCompaniesDirectoryRepositoryProvider).fetchLatestRenewals(),
);

/// Plans a company can be renewed onto.
final adminSubscriptionPlansProvider =
    FutureProvider.autoDispose<List<AdminSubscriptionPlan>>(
  (ref) => ref.watch(adminCompaniesDirectoryRepositoryProvider).fetchPlans(),
);

/// Payments recorded for one company.
final adminCompanyPaymentsProvider = FutureProvider.autoDispose
    .family<List<AdminCompanyPayment>, String>(
  (ref, String companyId) => ref
      .watch(adminCompaniesDirectoryRepositoryProvider)
      .fetchPayments(companyId),
);
