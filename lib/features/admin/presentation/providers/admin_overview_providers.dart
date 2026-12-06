// lib/features/admin/presentation/providers/admin_overview_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/supabase_client_provider.dart';

import '../../data/repositories/admin_overview_repository.dart';

/// Repository for the platform summaries shown on the admin dashboard.
final Provider<AdminOverviewRepository> adminOverviewRepositoryProvider =
    Provider<AdminOverviewRepository>((ref) {
  return AdminOverviewRepository(
    requireSupabaseClient(ref.read(supabaseClientProvider)),
  );
});
