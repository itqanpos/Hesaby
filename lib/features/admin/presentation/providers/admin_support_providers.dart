// lib/features/admin/presentation/providers/admin_support_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';

import '../../data/models/support_ticket.dart';
import '../../data/repositories/admin_support_repository.dart';

/// Repository for the support tickets tab.
final Provider<AdminSupportRepository> adminSupportRepositoryProvider =
    Provider<AdminSupportRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  if (client == null) {
    throw StateError('Supabase client is not initialised.');
  }
  return AdminSupportRepository(client);
});

/// Every support ticket, newest first.
final adminTicketsProvider =
    FutureProvider.autoDispose<List<AdminSupportTicket>>(
  (ref) => ref.watch(adminSupportRepositoryProvider).fetchTickets(),
);
