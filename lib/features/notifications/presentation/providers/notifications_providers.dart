// lib/features/notifications/presentation/providers/notifications_providers.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../../../core/network/supabase_client_provider.dart';
import '../../../../core/push/platform/app_badge.dart';
import '../../../../core/utils/logger.dart';
import '../../../companies/presentation/providers/company_context_provider.dart';
import '../../../companies/presentation/providers/company_context_state.dart';
import '../../data/models/company_notification.dart';
import '../../data/repositories/notifications_repository.dart';

final Provider<NotificationsRepository> notificationsRepositoryProvider =
    Provider<NotificationsRepository>((ref) {
  final SupabaseClient? client = ref.watch(supabaseClientProvider);
  return NotificationsRepository(client);
});

/// The notification inbox of the current company.
///
/// Building it refreshes the standing alerts first (low stock, unpaid
/// invoices, subscription about to end) and then reads the list, so opening
/// the page always shows the current state of the company rather than whatever
/// was last generated.
class NotificationsNotifier extends AsyncNotifier<List<CompanyNotification>> {
  @override
  Future<List<CompanyNotification>> build() async {
    final String? companyId = ref.watch(
      companyContextProvider.select(
        (CompanyContextState state) => state.currentCompany?.id,
      ),
    );
    if (companyId == null) return const <CompanyNotification>[];

    final NotificationsRepository repository =
        ref.read(notificationsRepositoryProvider);
    await repository.generateAlerts(companyId);
    return repository.list(companyId: companyId);
  }

  /// Re-runs the whole load: alerts, then the list.
  Future<void> refresh() async {
    ref.invalidateSelf();
    await future;
  }

  /// Marks one notification read for the signed-in user, locally first so the
  /// row reacts immediately.
  Future<void> markRead(String notificationId) async {
    final List<CompanyNotification> current =
        state.valueOrNull ?? const <CompanyNotification>[];
    state = AsyncData<List<CompanyNotification>>(<CompanyNotification>[
      for (final CompanyNotification notification in current)
        if (notification.id == notificationId)
          notification.copyWith(isRead: true)
        else
          notification,
    ]);

    try {
      await ref.read(notificationsRepositoryProvider).markRead(notificationId);
    } on Object catch (error) {
      AppLogger.warning('Mark notification read failed: $error');
    } finally {
      ref.invalidate(unreadNotificationsCountProvider);
    }
  }

  /// Hides one notification and drops it from the list straight away.
  Future<void> dismiss(String notificationId) async {
    await ref.read(notificationsRepositoryProvider).dismiss(notificationId);
    final List<CompanyNotification> current =
        state.valueOrNull ?? const <CompanyNotification>[];
    state = AsyncData<List<CompanyNotification>>(<CompanyNotification>[
      for (final CompanyNotification notification in current)
        if (notification.id != notificationId) notification,
    ]);
    ref.invalidate(unreadNotificationsCountProvider);
  }

  /// Hides every notification of the company and empties the list.
  Future<int> dismissAll() async {
    final int removed =
        await ref.read(notificationsRepositoryProvider).dismissAll();
    state = const AsyncData<List<CompanyNotification>>(
      <CompanyNotification>[],
    );
    ref.invalidate(unreadNotificationsCountProvider);
    return removed;
  }

  /// Marks every notification read and empties the badge.
  Future<int> markAllRead() async {
    final int marked =
        await ref.read(notificationsRepositoryProvider).markAllRead();
    final List<CompanyNotification> current =
        state.valueOrNull ?? const <CompanyNotification>[];
    state = AsyncData<List<CompanyNotification>>(<CompanyNotification>[
      for (final CompanyNotification notification in current)
        notification.copyWith(isRead: true),
    ]);
    ref.invalidate(unreadNotificationsCountProvider);
    return marked;
  }
}

final AsyncNotifierProvider<NotificationsNotifier, List<CompanyNotification>>
    notificationsProvider =
    AsyncNotifierProvider<NotificationsNotifier, List<CompanyNotification>>(
  NotificationsNotifier.new,
);

/// Unread count of the current company, for the app-bar badge.
///
/// A failure (offline, or the migration that creates the RPC has not run yet)
/// yields zero instead of an error, so a broken badge never blocks the page it
/// sits on.
final FutureProvider<int> unreadNotificationsCountProvider =
    FutureProvider<int>((ref) async {
  final String? companyId = ref.watch(
    companyContextProvider.select(
      (CompanyContextState state) => state.currentCompany?.id,
    ),
  );
  if (companyId == null) return 0;

  int unread;
  try {
    unread = await ref
        .read(notificationsRepositoryProvider)
        .unreadCount(companyId: companyId);
  } on Object catch (error) {
    AppLogger.warning('Unread notification count failed: $error');
    return 0;
  }

  // The icon carries the same number as the bell. Every invalidation of this
  // provider (realtime insert, app resumed, inbox opened) refreshes it.
  await setAppBadge(unread);
  return unread;
});
