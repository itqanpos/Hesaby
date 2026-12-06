// lib/features/admin/presentation/providers/admin_notifications_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';

import '../../data/models/admin_notification.dart';
import '../../data/repositories/admin_notifications_repository.dart';

/// Repository for the notifications page.
final Provider<AdminNotificationsRepository>
    adminNotificationsRepositoryProvider =
    Provider<AdminNotificationsRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  if (client == null) {
    throw StateError('Supabase client is not initialised.');
  }
  return AdminNotificationsRepository(client);
});

/// The newest platform notifications.
final adminNotificationsProvider =
    FutureProvider.autoDispose<List<AdminNotification>>(
  (ref) => ref.watch(adminNotificationsRepositoryProvider).fetchNotifications(),
);
