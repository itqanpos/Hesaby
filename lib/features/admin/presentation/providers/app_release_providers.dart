// lib/features/admin/presentation/providers/app_release_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';

import '../../data/repositories/admin_releases_repository.dart';

/// Repository for the `app_releases` table (null when Supabase is not
/// configured, which the admin screens already treat as "nothing to show").
///
/// The app no longer compares its own build number with the newest release: a
/// published release reaches users as an `app_update` notification, so the
/// installed build is never read on the client.
final Provider<AdminReleasesRepository?> adminReleasesRepositoryProvider =
    Provider<AdminReleasesRepository?>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return client == null ? null : AdminReleasesRepository(client);
});
