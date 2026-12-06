// lib/features/admin/presentation/providers/admin_audit_log_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';

import '../../data/models/admin_audit_log_entry.dart';
import '../../data/repositories/admin_audit_log_repository.dart';

/// Repository for the audit log tab.
final Provider<AdminAuditLogRepository> adminAuditLogRepositoryProvider =
    Provider<AdminAuditLogRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  if (client == null) {
    throw StateError('Supabase client is not initialised.');
  }
  return AdminAuditLogRepository(client);
});

/// The newest administrative actions.
final adminAuditLogsProvider =
    FutureProvider.autoDispose<List<AdminAuditLogEntry>>(
  (ref) => ref.watch(adminAuditLogRepositoryProvider).fetchLogs(),
);
