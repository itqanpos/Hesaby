// lib/features/admin/presentation/providers/admin_reports_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';

import '../../data/models/admin_report_rows.dart';
import '../../data/repositories/admin_reports_repository.dart';

/// Repository for the platform reports.
final Provider<AdminReportsRepository> adminReportsRepositoryProvider =
    Provider<AdminReportsRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  if (client == null) {
    throw StateError('Supabase client is not initialised.');
  }
  return AdminReportsRepository(client);
});

final companiesReportProvider =
    FutureProvider.autoDispose<List<AdminCompanyReportRow>>(
  (ref) => ref.watch(adminReportsRepositoryProvider).fetchCompanyReport(),
);

final revenueReportProvider =
    FutureProvider.autoDispose<List<AdminRevenueReportRow>>(
  (ref) => ref.watch(adminReportsRepositoryProvider).fetchRevenueReport(),
);

final usersReportProvider =
    FutureProvider.autoDispose<List<AdminUserReportRow>>(
  (ref) => ref.watch(adminReportsRepositoryProvider).fetchUserReport(),
);
