// lib/features/admin/presentation/providers/admin_users_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../data/repositories/admin_users_repository.dart';
import '../../data/services/admin_user_service.dart';
import '../../domain/entities/admin_user.dart';

/// Repository for the admin user lists.
final Provider<AdminUsersRepository> adminUsersRepositoryProvider =
    Provider<AdminUsersRepository>(
  (ref) => AdminUsersRepository(Supabase.instance.client),
);

/// Service used by the admin screens to create, promote and remove users.
final Provider<AdminUserService> adminUserServiceProvider =
    Provider<AdminUserService>(
  (ref) => AdminUserService(Supabase.instance.client),
);

/// Platform users with the companies they belong to.
final FutureProvider<List<AdminUser>> adminUsersProvider =
    FutureProvider.autoDispose<List<AdminUser>>(
  (ref) => ref.watch(adminUsersRepositoryProvider).fetchAdminUsers(),
);

/// Platform team members with the companies they belong to.
final FutureProvider<List<AdminUser>> platformTeamProvider =
    FutureProvider.autoDispose<List<AdminUser>>(
  (ref) => ref.watch(adminUsersRepositoryProvider).fetchPlatformTeam(),
);
