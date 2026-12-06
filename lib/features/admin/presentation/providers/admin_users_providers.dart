// lib/features/admin/presentation/providers/admin_users_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';

import '../../data/repositories/admin_users_repository.dart';
import '../../data/services/admin_user_service.dart';
import '../../domain/entities/admin_user.dart';

/// Repository for the admin user lists.
final Provider<AdminUsersRepository> adminUsersRepositoryProvider =
    Provider<AdminUsersRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  if (client == null) {
    throw StateError('Supabase client is not initialised.');
  }
  return AdminUsersRepository(client);
});

/// Service used by the admin screens to create, promote and remove users.
final Provider<AdminUserService> adminUserServiceProvider =
    Provider<AdminUserService>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  if (client == null) {
    throw StateError('Supabase client is not initialised.');
  }
  return AdminUserService(client);
});

/// Platform users with the companies they belong to.
final adminUsersProvider = FutureProvider.autoDispose<List<AdminUser>>(
  (ref) => ref.watch(adminUsersRepositoryProvider).fetchAdminUsers(),
);

/// Platform team members with the companies they belong to.
final platformTeamProvider = FutureProvider.autoDispose<List<AdminUser>>(
  (ref) => ref.watch(adminUsersRepositoryProvider).fetchPlatformTeam(),
);
