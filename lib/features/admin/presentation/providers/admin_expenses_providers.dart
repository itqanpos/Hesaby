// lib/features/admin/presentation/providers/admin_expenses_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';

import '../../data/models/operating_expense.dart';
import '../../data/repositories/admin_expenses_repository.dart';

/// Repository for the platform's operating expenses.
final Provider<AdminExpensesRepository> adminExpensesRepositoryProvider =
    Provider<AdminExpensesRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  if (client == null) {
    throw StateError('Supabase client is not initialised.');
  }
  return AdminExpensesRepository(client);
});

/// The platform's operating expenses, newest first.
final adminOperatingExpensesProvider =
    FutureProvider.autoDispose<List<OperatingExpense>>(
  (ref) => ref.watch(adminExpensesRepositoryProvider).fetchExpenses(),
);
